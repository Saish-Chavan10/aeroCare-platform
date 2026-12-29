output "repository_urls" {
  description = "Map of repository name to ECR repository URL"
  value       = { for name, repo in aws_ecr_repository.repos : name => repo.repository_url }
}