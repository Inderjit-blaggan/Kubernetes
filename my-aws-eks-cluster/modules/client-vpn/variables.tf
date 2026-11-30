variable "name" {
  description = "Name prefix for the VPN endpoint and its resources (for example the cluster name)"
  type        = string
}

variable "vpc_id" {
  description = "VPC the endpoint attaches to"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR. Authorized for VPN clients, and the VPC DNS resolver is derived from it"
  type        = string
}

variable "subnet_ids" {
  description = "Private subnet IDs to associate with the endpoint. One association per subnet is billed"
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 1
    error_message = "At least one subnet is required."
  }
}

variable "client_cidr_block" {
  description = "CIDR assigned to VPN clients. Must not overlap the VPC CIDR and must be a /12 to /22"
  type        = string

  validation {
    condition     = tonumber(split("/", var.client_cidr_block)[1]) >= 12 && tonumber(split("/", var.client_cidr_block)[1]) <= 22
    error_message = "client_cidr_block must be between /12 and /22."
  }
}

variable "server_certificate_arn" {
  description = "ACM ARN of the server certificate presented by the endpoint"
  type        = string
}

variable "client_root_certificate_chain_arn" {
  description = "ACM ARN of the CA certificate that signs client certificates (mutual TLS)"
  type        = string
}

variable "log_retention_days" {
  description = "Retention for the connection log group"
  type        = number
  default     = 30
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default     = {}
}
