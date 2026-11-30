# client-vpn

AWS Client VPN endpoint with mutual TLS (certificate) authentication. Gives laptops a persistent private route to the VPC, including the private EKS API endpoint and worker nodes.

## What it creates

- `aws_ec2_client_vpn_endpoint`: split tunnel, VPC DNS resolver pushed to clients, UDP transport.
- `aws_ec2_client_vpn_network_association`: one per subnet. Each is billed per hour, about $73/month.
- `aws_ec2_client_vpn_authorization_rule`: authorizes all clients to the VPC CIDR.
- A security group for the endpoint ENIs, and a CloudWatch log group for connection logs.

## Inputs you must prepare

1. **Certificates in ACM** (in the same region as the endpoint):
   - A server certificate. Its ARN is `server_certificate_arn`.
   - A CA certificate that signs client certificates. Its ARN is `client_root_certificate_chain_arn`.
   - Client certificate and key files for each user. Keep private keys outside the repo, for example `~/.config/client-vpn/`, with `chmod 600`.
2. **Subnets:** private subnet IDs. Two AZs are recommended for availability.
3. **Client CIDR:** must not overlap the VPC CIDR. `10.250.0.0/22` is used in the dev layer.

## Connecting

```bash
aws ec2 export-client-vpn-client-configuration \
  --client-vpn-endpoint-id <client_vpn_endpoint_id> \
  --output text > client-vpn.ovpn
```

Then add the client certificate and key to the `.ovpn` file (`<cert>` and `<key>` blocks) and connect with the AWS VPN Client or OpenVPN. Do not commit the `.ovpn` file.

## Cost

About $0.10/hour per associated subnet, plus $0.05/hour per connected client. Associations are billed even when no one is connected.
