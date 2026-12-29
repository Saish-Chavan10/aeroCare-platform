module "vpc" {
  source = "./modules/vpc"

  cluster_name   = var.cluster_name
  vpc_cidr       = var.vpc_cidr
  public_subnets = var.public_subnets
}

module "ecr" {
  source = "./modules/ecr"

  repository_names = var.ecr_repositories
  force_delete     = false
  max_image_count  = 5
}

module "eks" {
  source = "./modules/eks"

  cluster_name        = var.cluster_name
  cluster_version     = var.cluster_version
  subnet_ids          = module.vpc.public_subnet_ids
  node_instance_types = var.node_instance_types
  node_desired_size   = var.node_desired_size
  node_min_size       = var.node_min_size
  node_max_size       = var.node_max_size
}