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

variable "aws_account_id" {
  description = "AWS account ID (from account.tfvars)"
  type        = string
}

variable "state_bucket" {
  description = "State bucket name (from account.tfvars), used to read 01-vpc and 02-eks outputs"
  type        = string
}

variable "cluster_name" {
  description = "EKS cluster name. Also used as the VPN name prefix"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR, matching 01-vpc (10.100.0.0/16)"
  type        = string
}

variable "vpn_subnet_count" {
  description = "How many private subnets to associate with the endpoint. 2 gives AZ redundancy; 1 halves association cost"
  type        = number
  default     = 2
}

variable "client_cidr_block" {
  description = "CIDR assigned to VPN clients. Must not overlap the VPC CIDR"
  type        = string
}

variable "server_certificate_arn" {
  description = "ACM ARN of the VPN server certificate"
  type        = string
}

variable "client_root_certificate_chain_arn" {
  description = "ACM ARN of the CA certificate that signs client certificates"
  type        = string
}

variable "log_retention_days" {
  description = "Retention for VPN connection logs"
  type        = number
  default     = 30
}
