# Supervised Task 2 application delivery

Deployment is opt-in via the repository variable `ENABLE_SUPERVISED_DEPLOY=true`.
Pushes to protected `main` run Task 2 automatically, including after a merge.
Use manual dispatch from `main` for a controlled retry. Both paths build, scan
and publish before deployment. PRs run validation only.

Before enabling deployment, create the `production` environment. Select
**Selected branches and tags** and add one **branch** rule for `main` with no
tag rules. Add at least one required reviewer and disable administrator bypass.
Protect workflow changes on `main`. Public repositories on GitHub Free support
required reviewers. GitHub pauses the deployment job for approval. Before
requesting AWS credentials, the job checks the reviewer rule and the exact
branch policy through the GitHub API. Missing settings, unreadable settings
or unexpected rules fail the job. Verify the approval behavior in a supervised
run before enabling endpoint changes. Do not edit environment protection
during a release.

Both delivery roles trust this environment. The workflow switches
roles between steps, but both roles remain assumable by trusted production job
code. Endpoint IAM can restrict the cluster ARN but cannot enforce a /32 or
prevent changes to other settings supported by UpdateClusterConfig.

For commissioning, set Task 2 Terraform `deployment_cluster_arn` and pass its
application role output to Task 1 as `application_deployer_role_arn`. Apply the
reviewed namespace RBAC separately. Production variables are `EKS_CLUSTER`,
`EKS_CLUSTER_ARN`, `EKS_OPERATOR_CIDRS` (approved Terraform list as JSON),
`EKS_ENDPOINT_ROLE_ARN`, `EKS_APPLICATION_ROLE_ARN`, `AWS_REGION`,
`AWS_ACCOUNT_ID`, and the direct, HTTPS `API_BASE_URL`. Retain existing publisher
settings. Review the broad namespaced implications of Helm Secret storage and
workload writes before enabling delivery.

Complete platform commissioning, bootstrap and ESO staging separately using
the [credential runbook](eso-database-credential-runbook.md). This job upgrades
an existing healthy `task-api` release in `prod` using its commissioned Helm
values. Its rollback target must already be an approved workload revision.
Configure the health endpoint to return the running application version without
caching. Keep HPA and Ingress settings aligned with qualified dependencies.

## Operator recovery

Keep an operator with independent AWS and cluster access available while the
release runs. Terraform remains authoritative for permanent endpoint settings.
Freeze other endpoint writers during the release, including Terraform.
GitHub concurrency only serializes jobs in this workflow's release group.

If a runner disappears, inspect the EKS update ID in workflow logs or CloudTrail
and wait for pending updates to finish. Compare the effective endpoint settings
with the approved baseline using DescribeCluster. If the only difference is the
temporary runner entry, restore the approved full CIDR list through the
authorized operator path, keeping private access enabled. Poll the restore
update to Successful and read the endpoint settings back. Resolve unexpected
changes with their owner before overwriting anything. The runner journal is
temporary. EKS applies no TTL to the added CIDR and cleanup depends on a live
runner and usable credentials.

Inspect Helm history, image and workload readiness independently before retrying.
If necessary, restore the recorded qualified revision and repeat external health,
exact version and fresh PostgreSQL connection checks. Helm does not restore
database credentials or schema changes. A job that rolls back still fails.

## Architecture and qualification record

The assessment uses the existing GitHub-hosted Task 2 workflow and a supervised
temporary public IPv4 /32. Private EKS access stays enabled and the workflow
preserves the approved Terraform operator allowlist. This avoids a persistent
runner and additional connectivity infrastructure. The earlier worker SSM,
CodeBuild and dedicated runner investigations did not establish a simpler
approved trust boundary for this delivery path.

The publisher checks the ECR manifest's config digest against the scanned local
image before handing the manifest digest to Helm. The deploy job rejects stale
commits, checks production protection with deployment-only Actions read access,
and serializes release operations. It waits for ESO readiness and uses bounded
Helm readiness and external health/version checks. When rollback is possible,
it attempts and verifies recovery before removing temporary endpoint access.
A missing journal after attempted endpoint access, unavailable cleanup
credentials, or failed restoration reports an explicit error and directs the
operator to verify and restore the approved endpoint configuration.

Offline validation covered digest mismatch, missing approval, stale commit,
unexpected or unrestricted CIDRs, failed and timed-out updates, unreachable
Kubernetes API, unavailable ESO credentials, Helm failures, health and version
mismatches, rollback success and failure, and endpoint restoration errors.
The owner separately verified both Terraform roots with installed providers.
Offline mocks exercise local code and step ordering.

Before enabling production delivery, verify the GitHub approval and branch
rules, OIDC and effective Kubernetes permissions, the scanned-to-published
digest handoff, real runner reachability, and endpoint update and restore timing.
In a supervised qualification run, exercise Helm rollback and rehearse operator
recovery when the runner stops. The IAM endpoint write cannot be constrained to
one CIDR by the documented policy, the runner IP may change, and GitHub
concurrency does not serialize Terraform or console changes. A runner that
terminates unexpectedly may leave the temporary CIDR in place.

## Workflow expression validation

GitHub rejected the workflow before execution because `runner.temp` was used
in job-level `env`, where the `runner` context is unavailable. The earlier YAML
and shell mocks did not validate GitHub's expression scopes. The deployment
step now exports `KUBECONFIG` from `RUNNER_TEMP` at shell execution time.
Endpoint opening and restoration both use `$RUNNER_TEMP/endpoint.json`.

Run `actionlint .github/workflows/task-2-cicd.yaml` on the full workflow before
review. Keep the shell mocks for recovery behavior alongside expression linting.
