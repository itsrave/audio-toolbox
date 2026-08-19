# ecs

Fargate service for the Audio Toolbox container: an ECS cluster, a task
definition running on the **ARM64 (Graviton)** Fargate runtime, a service behind
the ALB target group, IAM execution/task roles, a CloudWatch log group, and
optional CPU/memory autoscaling.

## Behaviour

- **Compute** — Fargate `awsvpc` tasks; size is set by `cpu`/`memory` (task
  level) and the count by `desired_count`. `cpu_architecture` defaults to
  `ARM64` so tasks run on Graviton.
- **Networking** — tasks run in the private `subnet_ids` with `security_group_ids`
  (the ECS task SG) and no public IP.
- **Load balancing** — the service registers `container_name:container_port`
  with `target_group_arn`.
- **Deployments** — the ECS deployment circuit breaker is enabled with automatic
  rollback.
- **Autoscaling** — when `enable_autoscaling` is true, an Application Auto
  Scaling target tracks CPU (`autoscaling_cpu_target`) and, optionally, memory
  (`autoscaling_memory_target`). `desired_count` is ignored on updates so
  autoscaling owns it after the initial deploy.
- **Roles** — the execution role gets `AmazonECSTaskExecutionRolePolicy` (plus a
  `GetSecretValue`/`GetParameters` inline policy when `secrets` are supplied);
  the task role starts empty and takes `task_role_policy_arns`.

Wire it to the other modules: `container_image` from `ecr.repository_url`,
`subnet_ids`/`security_group_ids` from `networking`, `target_group_arn` from
`alb`.

## Usage

```hcl
module "ecs" {
  source = "../../modules/ecs"

  name_prefix        = "audio-toolbox-dev"
  container_image    = "${module.ecr.repository_url}:latest"
  container_port     = 8000

  subnet_ids         = module.networking.private_subnet_ids
  security_group_ids = [module.networking.ecs_tasks_security_group_id]
  target_group_arn   = module.alb.target_group_arn

  cpu                      = 256
  memory                   = 512
  desired_count            = 1
  autoscaling_min_capacity = 1
  autoscaling_max_capacity = 2

  tags = {
    Project     = "audio-toolbox"
    Environment = "dev"
  }
}
```

## Inputs

| Name | Type | Default | Description |
|------|------|---------|-------------|
| `name_prefix` | `string` | — | Prefix for cluster/service/family/roles. |
| `container_image` | `string` | — | Image with tag or digest. |
| `container_name` | `string` | `null` | Container name (defaults to `name_prefix`). |
| `container_port` | `number` | `8000` | Container/target port. |
| `cpu` | `number` | `256` | Task CPU units. |
| `memory` | `number` | `512` | Task memory (MiB). |
| `cpu_architecture` | `string` | `"ARM64"` | `ARM64` (Graviton) or `X86_64`. |
| `operating_system_family` | `string` | `"LINUX"` | Runtime OS family. |
| `desired_count` | `number` | `2` | Initial task count (ignored after create). |
| `subnet_ids` | `list(string)` | — | Private subnets for the tasks. |
| `security_group_ids` | `list(string)` | — | Security groups for task ENIs. |
| `assign_public_ip` | `bool` | `false` | Give task ENIs a public IP. |
| `target_group_arn` | `string` | — | ALB target group to register with. |
| `health_check_grace_period_seconds` | `number` | `60` | Grace before ALB checks count. |
| `deployment_minimum_healthy_percent` | `number` | `100` | Min healthy % during deploys. |
| `deployment_maximum_percent` | `number` | `200` | Max running % during deploys. |
| `enable_execute_command` | `bool` | `false` | Enable ECS Exec. |
| `enable_container_insights` | `bool` | `false` | Enable Container Insights. |
| `log_retention_days` | `number` | `30` | Log group retention. |
| `environment_variables` | `map(string)` | `{}` | Plain env vars. |
| `secrets` | `map(string)` | `{}` | Env var → secret/parameter ARN. |
| `task_role_policy_arns` | `list(string)` | `[]` | Policies for the task role. |
| `execution_role_policy_arns` | `list(string)` | `[]` | Extra policies for the execution role. |
| `enable_autoscaling` | `bool` | `true` | Create Application Auto Scaling. |
| `autoscaling_min_capacity` | `number` | `1` | Min tasks. |
| `autoscaling_max_capacity` | `number` | `4` | Max tasks. |
| `autoscaling_cpu_target` | `number` | `60` | Target CPU %. |
| `autoscaling_memory_target` | `number` | `null` | Target memory % (null disables). |
| `tags` | `map(string)` | `{}` | Tags applied to every resource. |

## Outputs

| Name | Description |
|------|-------------|
| `cluster_arn` / `cluster_name` | ECS cluster identifiers. |
| `service_name` / `service_id` | ECS service identifiers. |
| `task_definition_arn` / `task_definition_family` | Task definition identifiers. |
| `execution_role_arn` | Task execution role ARN. |
| `task_role_arn` / `task_role_name` | Task role identifiers. |
| `log_group_name` | CloudWatch log group name. |
