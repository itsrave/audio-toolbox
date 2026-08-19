# alb

Application Load Balancer for the Audio Toolbox service: an internet-facing ALB,
a target group with a `/health` health check, and HTTP/HTTPS listeners.

## Behaviour

- **Target group** — `ip` target type (for Fargate/`awsvpc` tasks) on
  `target_port`, health-checking `health_check_path` (`/health`). Created with
  `create_before_destroy` so listener references never dangle during a replace.
- **Listeners** — an HTTP listener is always created. When `certificate_arn` is
  set, an HTTPS listener is added and (by default) the HTTP listener redirects
  to it; otherwise the HTTP listener forwards straight to the targets.

Pair this with the `networking` module: pass its `vpc_id`, `public_subnet_ids`,
and `alb_security_group_id` in, and hand `target_group_arn` to the ECS service.

## Usage

```hcl
module "alb" {
  source = "../../modules/alb"

  name_prefix        = "audio-toolbox-dev"
  vpc_id             = module.networking.vpc_id
  subnet_ids         = module.networking.public_subnet_ids
  security_group_ids = [module.networking.alb_security_group_id]

  target_port       = 8000
  health_check_path = "/health"

  # certificate_arn = "arn:aws:acm:...:certificate/..."  # enables HTTPS

  tags = {
    Project     = "audio-toolbox"
    Environment = "dev"
  }
}
```

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `name_prefix` | `string` | — | Prefix for the ALB/target group names (1-28 chars). |
| `vpc_id` | `string` | — | VPC the target group lives in. |
| `subnet_ids` | `list(string)` | — | Subnets to attach the ALB to (≥ 2). |
| `security_group_ids` | `list(string)` | — | Security groups for the ALB. |
| `internal` | `bool` | `false` | Internal vs internet-facing. |
| `enable_deletion_protection` | `bool` | `false` | Protect the ALB from deletion. |
| `idle_timeout` | `number` | `60` | Idle connection timeout (seconds). |
| `target_port` | `number` | `8000` | Port the targets listen on. |
| `target_protocol` | `string` | `"HTTP"` | Protocol to the targets. |
| `target_type` | `string` | `"ip"` | `instance`, `ip`, `alb`, or `lambda`. |
| `deregistration_delay` | `number` | `30` | Draining delay (seconds). |
| `health_check_path` | `string` | `"/health"` | Health check path. |
| `health_check_port` | `string` | `"traffic-port"` | Health check port. |
| `health_check_protocol` | `string` | `"HTTP"` | Health check protocol. |
| `health_check_matcher` | `string` | `"200"` | Healthy HTTP status code(s). |
| `health_check_interval` | `number` | `30` | Seconds between checks. |
| `health_check_timeout` | `number` | `5` | Response timeout; must be `< interval`. |
| `health_check_healthy_threshold` | `number` | `3` | Checks to mark healthy. |
| `health_check_unhealthy_threshold` | `number` | `3` | Checks to mark unhealthy. |
| `http_port` | `number` | `80` | HTTP listener port. |
| `https_port` | `number` | `443` | HTTPS listener port. |
| `certificate_arn` | `string` | `null` | ACM cert ARN; enables the HTTPS listener. |
| `ssl_policy` | `string` | `"ELBSecurityPolicy-TLS13-1-2-2021-06"` | HTTPS SSL policy. |
| `enable_http_to_https_redirect` | `bool` | `true` | Redirect HTTP→HTTPS when HTTPS exists. |
| `tags` | `map(string)` | `{}` | Tags applied to every resource. |

## Outputs

| Name | Description |
|------|-------------|
| `alb_arn` | ARN of the load balancer. |
| `alb_arn_suffix` | ARN suffix for CloudWatch metrics. |
| `alb_dns_name` | DNS name / public endpoint. |
| `alb_zone_id` | Hosted zone ID for Route 53 aliases. |
| `target_group_arn` | Target group ARN for the ECS service. |
| `target_group_arn_suffix` | Target group ARN suffix for CloudWatch. |
| `target_group_name` | Target group name. |
| `http_listener_arn` | HTTP listener ARN. |
| `https_listener_arn` | HTTPS listener ARN, or `null` without a certificate. |

## Examples

- [`examples/minimal`](examples/minimal) — HTTP-only ALB wired to the
  `networking` module.
