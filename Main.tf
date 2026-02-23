module "web" {
  source       = "./modules/ec2_instance"
  aws_az       = var.aws_az
  my_ip_cidr   = var.my_ip_cidr
  subnet_ip    = var.subnet_ip
  docker_image = var.docker_image

  bucket_name = var.bucket_name
}

module "s3" {
  source      = "./modules/s3_bucket"
  bucket_name = var.bucket_name
}