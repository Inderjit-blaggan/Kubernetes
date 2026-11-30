variable "aws_region" {
  description = "AWS region for this layer (from region.tfvars)"
  type        = string
}

variable "environment" {
  description = "Environment name (from account.tfvars)"
  type        = string
}

variable "terraform_role_name" {
  description = "Name of the Terraform execution role (from account.tfvars)"
  type        = string
}


variable "cluster_name" {
  description = "EKS cluster name, used for subnet discovery tags"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
}

variable "availability_zones" {
  description = "Availability zones (from region.tfvars)"
  type        = list(string)
}

variable "public_subnet_cidrs" {
  description = "Public subnet CIDRs, one per AZ"
  type        = list(string)
}

variable "private_subnet_cidrs" {
  description = "Private subnet CIDRs, one per AZ"
  type        = list(string)
}

variable "single_nat_gateway" {
  description = "One shared NAT (true) or one per AZ (false)"
  type        = bool
}

variable "flow_log_retention_days" {
  description = "VPC flow log retention in days"
  type        = number
}

variable "enable_interface_endpoints" {
  description = "Create interface VPC endpoints"
  type        = bool
  default     = true
}

variable "aws_account_id" {
  description = "AWS account ID (from account.tfvars)"
  type        = string
}
