output "cluster_name" {
  description = "EKS cluster name"
  value       = aws_eks_cluster.main.name
}

output "cluster_endpoint" {
  description = "EKS API server endpoint"
  value       = aws_eks_cluster.main.endpoint
}

output "node_role_arn" {
  description = "IAM role ARN attached to EKS worker nodes"
  value       = aws_iam_role.node_group.arn
}