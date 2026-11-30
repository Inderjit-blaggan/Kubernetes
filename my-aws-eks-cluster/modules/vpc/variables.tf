variable "environment" {
  description = "Target deployment environment (dev, staging, prod)"
  type        = string
}

variable "aws_region" {
  description = "AWS region, used to build VPC endpoint service names"
  type        = string
}

variable "vpc_name" {
  description = "Name tag for the VPC"
  type        = string
}

variable "cidr_block" {
  description = "Primary IPv4 CIDR block for the VPC"
  type        = string
}

variable "availability_zones" {
  description = "Availability zones to spread subnets across (minimum 2, EKS requirement)"
  type        = list(string)

  validation {
    condition     = length(var.availability_zones) >= 2
    error_message = "EKS requires subnets in at least two availability zones."
  }
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets, one per AZ"
  type        = list(string)

  validation {
    condition     = length(var.public_subnet_cidrs) == length(var.availability_zones)
    error_message = "public_subnet_cidrs must have exactly one entry per availability zone."
  }
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets, one per AZ (worker nodes and pods)"
  type        = list(string)

  validation {
    condition     = length(var.private_subnet_cidrs) >= 2
    error_message = "At least two private subnets are required."
  }

  validation {
    condition     = length(var.private_subnet_cidrs) == length(var.availability_zones)
    error_message = "private_subnet_cidrs must have exactly one entry per availability zone."
  }
}

variable "single_nat_gateway" {
  description = "true: one shared NAT gateway (dev/staging, lower cost). false: one NAT per AZ (prod HA)."
  type        = bool
  default     = true
}

variable "enable_interface_endpoints" {
  description = "Create interface VPC endpoints (ECR, STS, EC2, logs, EKS). Recommended for prod."
  type        = bool
  default     = true
}

variable "interface_endpoint_services" {
  description = "Interface endpoint services to create when enable_interface_endpoints is true"
  type        = list(string)
  default     = ["ecr.api", "ecr.dkr", "sts", "ec2", "logs", "eks", "elasticloadbalancing"]
}

variable "flow_log_retention_days" {
  description = "Retention in days for VPC flow logs"
  type        = number
  default     = 90
}

variable "cluster_name" {
  description = "EKS cluster name used for discovery tags on subnets"
  type        = string
}

variable "tags" {
  description = "Additional tags to apply to all resources"
  type        = map(string)
  default     = {}
}
