# audio-toolbox Helm chart

Deploys the Audio Toolbox FastAPI service (BPM + key detection) to Kubernetes.

## Resources

| Template | Purpose |
| --- | --- |
| `deployment.yaml` | Runs the container; probes `/health`, loads env from the ConfigMap, mounts the ServiceAccount. Omits `replicas` when the HPA is enabled. |
| `service.yaml` | `ClusterIP` service exposing port `service.port` → container `http` (8000). |
| `ingress.yaml` | Optional `networking.k8s.io/v1` Ingress (`ingress.enabled`). |
| `hpa.yaml` | `autoscaling/v2` HorizontalPodAutoscaler; scales on CPU (default 70%). |
| `pdb.yaml` | `policy/v1` PodDisruptionBudget (`podDisruptionBudget.enabled`); keeps `minAvailable` pods through voluntary disruptions. |
| `configmap.yaml` | Non-secret config (`config` map) surfaced to the pod as env vars via `envFrom`. |
| `serviceaccount.yaml` | Dedicated ServiceAccount (`serviceAccount.create`). |

A `checksum/config` pod annotation rolls the Deployment whenever the ConfigMap
changes.

## Usage

```sh
helm lint helm/audio-toolbox
helm template rel helm/audio-toolbox -f helm/audio-toolbox/values-dev.yaml
helm upgrade --install audio-toolbox helm/audio-toolbox \
  -f helm/audio-toolbox/values-prod.yaml \
  --set image.repository=<account>.dkr.ecr.eu-west-1.amazonaws.com/audio-toolbox-production
```

## Values

`values.yaml` holds safe defaults. Environment overlays override the image tag,
replica count, and resource limits:

| | `values.yaml` | `values-dev.yaml` | `values-staging.yaml` | `values-prod.yaml` |
| --- | --- | --- | --- | --- |
| `image.tag` | `""` (→ appVersion) | `latest` | `staging` | `stable` |
| `replicaCount` | 2 | 1 | 2 | 3 |
| `autoscaling.enabled` | true | false | true (2-4) | true (3-6) |
| `podDisruptionBudget.enabled` | true | false | true | true |
| `ingress.enabled` | false | true (ALB) | true (ALB) | true (ALB) |
| CPU request/limit | 100m / 500m | 50m / 250m | 100m / 500m | 500m / 1 |
| Memory request/limit | 512Mi / 1Gi | 256Mi / 1Gi | 512Mi / 1Gi | 512Mi / 1Gi |

Every memory limit is 1Gi because a single analysis peaks near 660 MiB (see
[`docs/architecture.md`](../../docs/architecture.md)); a lower limit gets the
pod OOM-killed in the middle of a request. The service account name is fixed
to `audio-toolbox` so the `secrets` stack's IRSA trust policy matches it.

`image.repository` defaults to `audio-toolbox`; point it at the ECR repository
for the target environment. Secrets do **not** belong in `config` — use a
Kubernetes Secret. `readOnlyRootFilesystem` defaults to `false` because librosa
(numba) writes a JIT cache at runtime. Replicas spread across zones and nodes by
default (`defaultTopologySpread`; override with `topologySpreadConstraints`); the
PodDisruptionBudget is disabled in single-replica dev so node drains aren't
blocked.
