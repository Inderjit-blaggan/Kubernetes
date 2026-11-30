output "client_vpn_endpoint_id" {
  description = "Use with aws ec2 export-client-vpn-client-configuration"
  value       = module.client_vpn.client_vpn_endpoint_id
}

output "client_vpn_dns_name" {
  description = "DNS name clients connect to"
  value       = module.client_vpn.dns_name
}
