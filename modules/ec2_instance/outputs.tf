# Prints the Public IP of EC2 Instance
output "web_public_ip" {
  value = aws_instance.web_instance.public_ip
}