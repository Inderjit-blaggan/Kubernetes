# AWS Client VPN endpoint with certificate (mutual TLS) authentication.
# Clients reach the VPC's private subnets, including the private EKS API endpoint and worker nodes.

resource "aws_cloudwatch_log_group" "connections" {
  name              = "/aws/client-vpn/${var.name}"
  retention_in_days = var.log_retention_days
  tags              = var.tags
}

resource "aws_security_group" "endpoint" {
  name        = "${var.name}-client-vpn-sg"
  description = "Attached to the Client VPN endpoint ENIs"
  vpc_id      = var.vpc_id

  tags = merge(var.tags, { Name = "${var.name}-client-vpn-sg" })
}

resource "aws_vpc_security_group_egress_rule" "endpoint_all" {
  security_group_id = aws_security_group.endpoint.id
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
  description       = "Allow all outbound from the VPN endpoint"
}

resource "aws_ec2_client_vpn_endpoint" "this" {
  description            = "${var.name} client VPN"
  server_certificate_arn = var.server_certificate_arn
  client_cidr_block      = var.client_cidr_block
  vpc_id                 = var.vpc_id
  security_group_ids     = [aws_security_group.endpoint.id]
  split_tunnel           = true
  transport_protocol     = "udp"

  # Resolve private VPC names (including the private EKS endpoint hostname) through the VPC DNS resolver.
  dns_servers = [cidrhost(var.vpc_cidr, 2)]

  authentication_options {
    type                       = "certificate-authentication"
    root_certificate_chain_arn = var.client_root_certificate_chain_arn
  }

  connection_log_options {
    enabled              = true
    cloudwatch_log_group = aws_cloudwatch_log_group.connections.name
  }

  tags = merge(var.tags, { Name = "${var.name}-client-vpn" })
}

# One association per subnet. Each association is billed per hour, so keep this list short.
resource "aws_ec2_client_vpn_network_association" "this" {
  for_each = toset(var.subnet_ids)

  client_vpn_endpoint_id = aws_ec2_client_vpn_endpoint.this.id
  subnet_id              = each.value
}

# Allow all authenticated clients to reach the VPC CIDR.
resource "aws_ec2_client_vpn_authorization_rule" "vpc" {
  client_vpn_endpoint_id = aws_ec2_client_vpn_endpoint.this.id
  target_network_cidr    = var.vpc_cidr
  authorize_all_groups   = true
  description            = "Allow VPN clients to reach the VPC"
}
