# Read the VPC layer outputs from its state
data "terraform_remote_state" "vpc" {
  backend = "s3"
  config = {
    bucket = var.state_bucket
    key    = "accounts/${var.aws_account_id}/${var.environment}/${var.aws_region}/01-vpc/terraform.tfstate"
    region = var.aws_region
  }
}

module "eks_cluster" {
  source = "../../../../../modules/eks-cluster"

  cluster_name           = var.cluster_name
  cluster_version        = var.cluster_version
  environment            = var.environment
  vpc_id                 = data.terraform_remote_state.vpc.outputs.vpc_id
  subnet_ids             = data.terraform_remote_state.vpc.outputs.private_subnet_ids
  endpoint_public_access = var.endpoint_public_access
  public_access_cidrs    = var.public_access_cidrs
  admin_principal_arns   = var.admin_principal_arns
  log_retention_days     = var.log_retention_days
}

module "node_groups" {
  source = "../../../../../modules/eks-node-groups"

  cluster_name    = module.eks_cluster.cluster_name
  cluster_version = module.eks_cluster.cluster_version
  environment     = var.environment
  subnet_ids      = data.terraform_remote_state.vpc.outputs.private_subnet_ids
  node_groups     = var.node_groups
}
