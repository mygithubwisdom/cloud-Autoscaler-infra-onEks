# ESO database credential delivery

This configuration is statically validated for the Kubernetes 1.36 render target. Runtime qualification and deployment approval are pending. See [ADR-001](adr/001-external-secrets-database-credentials.md).

## Deployment inputs and order

1. Use the approved ESO chart 2.15.0, release name `eso`, namespace `eso-system`, and `task-4/helm-values/external-secrets.yaml`. The custom bindings and TLS Secret name depend on that release identity. Create `eso-system` and ensure `prod` exists before installing the release and its replacement RBAC.
2. Populate `ESO_READER_ROLE_ARN` from the `eso_reader_role_arn` Terraform output and `AWS_REGION` from the deployment environment. Check both are non-empty before rendering the platform manifests with `envsubst '${ESO_READER_ROLE_ARN} ${AWS_REGION}'`. Use the application Secret ARN as `secrets.applicationDbSecretArn`. Keep the bootstrap identity separate and ensure it has populated the application credential before synchronization.
3. Stage the initial application Helm release using `secrets.eso.enabled=true`, `secrets.enabled=false`, and `deployment.enabled=false`. This creates the CA ConfigMap and other supporting objects, including the ExternalSecret. The Deployment, HPA, Ingress and PDB are suppressed even if their individual feature flags are enabled. The ExternalSecret can remain unready until the Store and source credential are available. Use this mode for the initial release only. Disabling the Deployment on an existing release can remove its workload.
4. Verify the webhook Service, serving certificate and CA bundle before creating `task-api-aws`. Apply the reader identity and narrow TokenRequest binding before synchronizing the application Secret.
5. Switch to `deployment.enabled=true`, retaining `secrets.eso.enabled=true` and `secrets.enabled=false`. Set `autoscaling.enabled`, `ingress.enabled` and `podDisruptionBudget.enabled` according to the approved workload configuration. Enable HPA and Ingress only when their platform prerequisites are ready. Verify fresh PostgreSQL connections. Keep the application ServiceAccount AWS role annotation unset for ESO delivery.

## Credential lifecycle and recovery

The five-minute periodic refresh is provisional. Monitor refresh age and verify the owner-approved staleness bound. `Retain` preserves the target when the provider value disappears. The ExternalSecret owns the target, so deletion of the owner can still garbage-collect it. Check owner references and active consumers before cleanup.

The read-only directory projects `db-password` with mode `0444`. That mode permits reads by other processes that can access the mount. Verify access as UID/GID 65532 and enforce workload and namespace access controls. PostgreSQL retains `verify-full` and the existing CA bundle.

Coordinate the PostgreSQL password change and AWS `AWSCURRENT` promotion, confirm ESO refresh and projection, then replace application Pods. The process reads its password only at startup. A successful readiness ping can reuse an already authenticated connection. Verify fresh database authentication after replacement. On failure, pause the rollout, restore matching PostgreSQL and AWS version state, confirm synchronization and projection, then roll the known-good application revision. Preserve working Secret targets and CRDs while recovering.

## Resource and network qualification

The requests of 200m CPU and 256Mi memory total reuse the earlier offline sizing estimates. The provisional limits total 1000m CPU and 512Mi memory across one replica per component. Verify scheduling headroom, CPU throttling, memory peaks and recovery demand before relying on these settings.

Defer ESO NetworkPolicy authoring until the API endpoint and port as seen by Pods, DNS selectors, API-server source path to the webhook, and VPC CNI policy enforcement are verified. The main controller requires Kubernetes API access, DNS, and regional STS and Secrets Manager HTTPS via the private-worker NAT path or approved endpoints. Standard NetworkPolicy cannot select AWS hostnames. Validate effective node metadata isolation separately from SDK IMDS disablement.
