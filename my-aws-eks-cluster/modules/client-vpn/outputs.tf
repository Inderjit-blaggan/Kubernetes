output "client_vpn_endpoint_id" {
  description = "Client VPN endpoint ID, used with aws ec2 export-client-vpn-client-configuration"
  value       = aws_ec2_client_vpn_endpoint.this.id
}

output "dns_name" {
  description = "DNS name clients connect to"
  value       = aws_ec2_client_vpn_endpoint.this.dns_name
}

output "security_group_id" {
  description = "Security group attached to the endpoint ENIs"
  value       = aws_security_group.endpoint.id
}
