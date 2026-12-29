variable "cluster_name" {
  description = "Name of the EKS cluster"
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes version for EKS (null uses AWS default supported version)"
  type        = string
  default     = null
}

variable "subnet_ids" {
  description = "Subnet IDs for the EKS control plane and worker nodes"
  type        = list(string)
}

variable "node_instance_types" {
  description = "EC2 instance types for the managed node group"
  type        = list(string)
  default     = ["t3.medium"]
}

variable "node_desired_size" {
  description = "Desired number of worker nodes"
  type        = number
  default     = 2
}

variable "node_min_size" {
  description = "Minimum number of worker nodes"
  type        = number
  default     = 2
}

variable "node_max_size" {
  description = "Maximum number of worker nodes"
  type        = number
  default     = 3
}

variable "bedrock_inference_profile_id" {
  description = "Amazon Bedrock cross-region inference profile ID"
  type        = string
  default     = "apac.amazon.nova-lite-v1:0"
}

variable "bedrock_foundation_model_id" {
  description = "Underlying Amazon Bedrock foundation model ID"
  type        = string
  default     = "amazon.nova-lite-v1:0"
}