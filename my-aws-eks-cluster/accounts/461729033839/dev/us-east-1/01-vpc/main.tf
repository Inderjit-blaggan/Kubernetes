module "vpc" {
  source = "../../../../../modules/vpc"

  environment                = var.environment
  aws_region                 = var.aws_region
  vpc_name                   = "${var.cluster_name}-vpc"
  cidr_block                 = var.vpc_cidr
  availability_zones         = var.availability_zones
  public_subnet_cidrs        = var.public_subnet_cidrs
  private_subnet_cidrs       = var.private_subnet_cidrs
  single_nat_gateway         = var.single_nat_gateway
  flow_log_retention_days    = var.flow_log_retention_days
  enable_interface_endpoints = var.enable_interface_endpoints
  cluster_name               = var.cluster_name
}
