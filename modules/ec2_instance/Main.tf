#######################################
# Fetches latest Amazon Linux AMI ID
#######################################
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_vpc" "default" {
  default = true
}

resource "aws_subnet" "default_subnet_custom" {
  vpc_id                  = data.aws_vpc.default.id
  cidr_block              = var.subnet_ip
  availability_zone       = var.aws_az
  map_public_ip_on_launch = true

  tags = {
    Name = "pca-default-subnet"
  }
}

#######################################
# Security Group
#######################################
resource "aws_security_group" "ec2_sg" {
  name        = "pca-ec2_sg"
  description = "Allows HTTP only from my laptop IP"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

#######################################
# Creates First EC2 Instance
#######################################
resource "aws_instance" "web_instance" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = "t2.micro"
  subnet_id     = aws_subnet.default_subnet_custom.id

  vpc_security_group_ids = [aws_security_group.ec2_sg.id]
  user_data = <<-EOF
              #!/bin/bash
              dnf update -y

              dnf install -y docker

              systemctl start docker
              systemctl enable docker

              # Run my container
              docker run -d -p 80:80 ${var.docker_image}
              EOF

  tags = {
    Name = "pca-web_instance"
  }
}

#######################################
# Creates Second EC2 Instance
#######################################

resource "aws_iam_role" "ec2_s3_role" {
  name = "ec2_s3_upload_role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy" "s3_upload_policy" {
  name = "s3_upload_policy"
  role = aws_iam_role.ec2_s3_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = ["s3:ListBucket"]
        Resource = "arn:aws:s3:::${var.bucket_name}"
      },
      {
        Effect = "Allow"
        Action = ["s3:PutObject"]
        Resource = "arn:aws:s3:::${var.bucket_name}/*"
      }
    ]
  })
}

resource "aws_iam_instance_profile" "ec2_profile" {
  name = "ec2_s3_profile"
  role = aws_iam_role.ec2_s3_role.name
}

resource "aws_instance" "s3_instance" {
  ami           = data.aws_ami.amazon_linux.id
  instance_type = "t2.micro"
  subnet_id     = aws_subnet.default_subnet_custom.id

  iam_instance_profile = aws_iam_instance_profile.ec2_profile.name

  vpc_security_group_ids = [aws_security_group.ec2_sg.id]

  root_block_device {
    volume_type = "gp2"
    volume_size = 12
    delete_on_termination = true
  }

  user_data = <<-EOF
                 #!/bin/bash
                 
                 dnf update -y

                 dnf install -y docker awscli
                
                 systemctl start docker
                 systemctl enable docker

                 # Downloads our image
                 docker pull ${var.docker_image}
                
                 # Saves the image in /tmp
                 docker save ${var.docker_image} -o /tmp/nginx_image.tar

                 # Copies the tar file to s3 bucket
                 aws s3 cp /tmp/nginx_image.tar s3://${var.bucket_name}/nginx_image.tar
                EOF

  tags = {
    Name = "pca-s3_instance"
  }
}
