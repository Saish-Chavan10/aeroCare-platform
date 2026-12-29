output "vpc_id" {
  description = "ID of the AeroCare VPC"
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "List of public subnet IDs across AZs"
  value       = [for subnet in aws_subnet.public : subnet.id]
}