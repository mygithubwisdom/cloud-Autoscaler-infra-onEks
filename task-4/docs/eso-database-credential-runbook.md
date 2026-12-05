# ESO database credential delivery

This configuration is statically validated for the Kubernetes 1.36 render target. Runtime qualification and deployment approval are pending. See [ADR-001](adr/001-external-secrets-database-credentials.md).

## Deployment inputs and order

1. Use the approved ESO chart 2.15.0, release name `eso`, namespace `eso-system`, and `task-4/helm-values/external-secrets.yaml`. The custom bindings and TLS Secret name depend on that release identity. Create `eso-system` and ensure `prod` exists before installing the release and its replacement RBAC.
2. Populate `ESO_READER_ROLE_ARN` from the `eso_reader_role_arn` Terraform output and `AWS_REGION` from the deployment environment. Check both are non-empty before substituting the named inputs in the platform manifests. Use the application Secret ARN as `secrets.applicationDbSecretArn`.
3. Stage the initial application Helm release using `secrets.eso.enabled=true`, `secrets.enabled=false`, and `deployment.enabled=false`. This creates the CA ConfigMap and other supporting objects, including the ExternalSecret. The Deployment, HPA, Ingress and PDB are suppressed even if their individual feature flags are enabled. The ExternalSecret can remain unready until the Store and source credential are available. Use this mode for the initial release only. Disabling the Deployment on an existing release can remove its workload.
4. Run the bootstrap Job using the input contract below. Wait for it to complete successfully. Verify the ESO webhook trust and apply the reader identity and named TokenRequest binding before creating the `task-api-aws` Store. Confirm ExternalSecret readiness and the expected target key without printing the Secret.
5. Switch to `deployment.enabled=true`, retaining `secrets.eso.enabled=true` and `secrets.enabled=false`. Set `autoscaling.enabled`, `ingress.enabled` and `podDisruptionBudget.enabled` according to the approved workload configuration. Enable HPA and Ingress only when their platform prerequisites are ready. Verify fresh PostgreSQL connections. Keep the application ServiceAccount AWS role annotation unset for ESO delivery.

## Bootstrap inputs

Set `RDS_DATABASE` from the Terraform `rds_database_name` output and pass the
same value to Helm as `database.name`. The existing default is `appdb`.
Set `RDS_CA_CONFIGMAP` to the staged Helm release's
`<release>-task-api-rds-ca` ConfigMap in `prod`. For release `task-api`, this
is `task-api-task-api-rds-ca`. The Job uses the existing `global-bundle.pem`
key and the bootstrap code continues to require PostgreSQL `verify-full`.

Provide the approved digest-pinned `BOOTSTRAP_IMAGE`, `AWS_REGION`, `RDS_HOST`
from `rds_endpoint`, `RDS_MASTER_SECRET_ARN` from `rds_master_secret_arn`,
and `APP_DB_SECRET_ARN` from `application_db_secret_arn`. Bind the existing
migration role through `MIGRATION_ROLE_ARN` in the bootstrap ServiceAccount
manifest. Validate the inputs before substitution. For the Job, render only
the named placeholders:

```bash
envsubst '${BOOTSTRAP_IMAGE} ${AWS_REGION} ${RDS_HOST} ${RDS_DATABASE} ${RDS_MASTER_SECRET_ARN} ${APP_DB_SECRET_ARN} ${RDS_CA_CONFIGMAP}' < task-4/bootstrap/job.yaml
```


## Credential lifecycle and recovery

The five-minute periodic refresh is provisional. Monitor refresh age and verify the owner-approved staleness bound. `Retain` preserves the target when the provider value disappears. The ExternalSecret owns the target, so deletion of the owner can still garbage-collect it. Check owner references and active consumers before cleanup.

The read-only directory projects `db-password` with mode `0444`. That mode permits reads by other processes that can access the mount. Verify access as UID/GID 65532 and enforce workload and namespace access controls. PostgreSQL retains `verify-full` and the existing CA bundle.

Coordinate the PostgreSQL password change and AWS `AWSCURRENT` promotion, confirm ESO refresh and projection, then replace application Pods. The process reads its password only at startup. A successful readiness ping can reuse an already authenticated connection. Verify fresh database authentication after replacement. On failure, pause the rollout, restore matching PostgreSQL and AWS version state, confirm synchronization and projection, then roll the known-good application revision. Preserve working Secret targets and CRDs while recovering.

## Resource and network qualification

The requests of 200m CPU and 256Mi memory total reuse the earlier offline sizing estimates. The provisional limits total 1000m CPU and 512Mi memory across one replica per component. Verify scheduling headroom, CPU throttling, memory peaks and recovery demand before relying on these settings.

Defer ESO NetworkPolicy authoring until the API endpoint and port as seen by Pods, DNS selectors, API-server source path to the webhook, and VPC CNI policy enforcement are verified. The main controller requires Kubernetes API access, DNS, and regional STS and Secrets Manager HTTPS via the private-worker NAT path or approved endpoints. Standard NetworkPolicy cannot select AWS hostnames. Validate effective node metadata isolation separately from SDK IMDS disablement.
