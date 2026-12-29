variable "repository_names" {
  description = "List of ECR repository names to manage"
  type        = list(string)
}

variable "force_delete" {
  description = "Allow deleting repositories even when they contain images"
  type        = bool
  default     = false
}

variable "max_image_count" {
  description = "Number of recent images to retain per repository"
  type        = number
  default     = 5
}