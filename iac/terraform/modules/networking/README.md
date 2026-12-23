# networking

Reusable VPC networking foundation for the Audio Toolbox service: a VPC with
public and private subnets across two or more availability zones, an internet
gateway, NAT gateways, route tables, and VPC flow logs. Load balancer security
groups are not defined here: the AWS Load Balancer Controller creates and owns
them per Ingress.

Every value is supplied through variables — the module hardcodes nothing except
the semantic default-route destination (`0.0.0.0/0`).

## Layout

- **Public subnets** route to the internet gateway and auto-assign public IPs.
- **Private subnets** route outbound through a NAT gateway (one per zone by
  default, or a single shared gateway when `single_nat_gateway = true`).
- Subnets carry the `kubernetes.io/role/elb` / `internal-elb` tags the AWS Load
  Balancer Controller uses for subnet discovery.

Subnets, route tables, NAT gateways, and EIPs are keyed by availability zone
name via `for_each`, so adding or removing a zone never reshuffles the
addresses of the others.

## Usage

```hcl
module "networking" {
  source = "../../modules/networking"

  name_prefix    = "audio-toolbox-dev"
  vpc_cidr_block = "10.0.0.0/16"

  availability_zones = {
    "eu-west-1a" = {
      public_subnet_cidr  = "10.0.0.0/24"
      private_subnet_cidr = "10.0.10.0/24"
    }
    "eu-west-1b" = {
      public_subnet_cidr  = "10.0.1.0/24"
      private_subnet_cidr = "10.0.11.0/24"
    }
  }

  single_nat_gateway = true

  tags = {
    Project     = "audio-toolbox"
    Environment = "dev"
  }
}
```

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `name_prefix` | `string` | — | Prefix for the Name tag and `name_prefix` of every resource. |
| `vpc_cidr_block` | `string` | — | IPv4 CIDR block for the VPC. |
| `availability_zones` | `map(object({ public_subnet_cidr, private_subnet_cidr }))` | — | Zone name → subnet CIDRs. At least two zones required. |
| `enable_dns_support` | `bool` | `true` | Enable DNS resolution in the VPC. |
| `enable_dns_hostnames` | `bool` | `true` | Assign public DNS hostnames to instances. |
| `single_nat_gateway` | `bool` | `false` | Share one NAT gateway across all private subnets. |
| `enable_flow_logs` | `bool` | `true` | Capture VPC flow logs to CloudWatch Logs. |
| `flow_log_retention_days` | `number` | `90` | Retention for the flow-log group. |
| `flow_log_traffic_type` | `string` | `"ALL"` | Traffic captured: `ACCEPT`, `REJECT`, or `ALL`. |
| `tags` | `map(string)` | `{}` | Tags applied to every resource. |

## Outputs

| Name | Description |
|------|-------------|
| `vpc_id` | ID of the VPC. |
| `vpc_cidr_block` | CIDR block of the VPC. |
| `internet_gateway_id` | ID of the internet gateway. |
| `public_subnet_ids` | Public subnet IDs, ordered by zone name. |
| `private_subnet_ids` | Private subnet IDs, ordered by zone name. |
| `public_subnet_ids_by_zone` | Map of zone name → public subnet ID. |
| `private_subnet_ids_by_zone` | Map of zone name → private subnet ID. |
| `nat_gateway_ids` | NAT gateway IDs, ordered by zone name. |

## Examples

- [`examples/minimal`](examples/minimal) — two zones with a single NAT gateway.
