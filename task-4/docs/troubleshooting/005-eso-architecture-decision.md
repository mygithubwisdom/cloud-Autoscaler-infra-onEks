# ESO architecture decision and implementation readiness

**Date** 1 December 2026

**Scope** Milestone 4.7.4.5B.7, PR #6
**Status** Architecture investigation closed. Implementation and runtime qualification pending.

## Context and selected architecture

The B.1–B.6a investigations evaluated Kubernetes compatibility, admission, certificate RBAC, image security, AWS authentication, and recovery. The owner selected ESO v2.15.0 as the database credential delivery direction and discontinued CSI with ASCP. Historical findings remain in the [CSI troubleshooting record](003-hardened-csi-driver-compatibility.md) and [initial ESO evaluation](004-external-secrets-operator-evaluation.md).

| Configuration | Decision |
|---|---|
| Candidate A entirely in `prod` | The offline render retained fail-closed admission and qualified replacement certificate-controller RBAC. The main controller's Secret permissions in `prod` still covered the webhook TLS Secret and its CA private key. |
| Controller-only ESO | The chart documents this option and the offline render succeeded. Disabling the webhook removes admission-time semantic checks, including privileged Secret template safeguards. |
| Candidate A with namespace separation | Selected. Run ESO in `eso-system`, with application reconciliation and Secret access scoped to `prod`. The tagged chart supports binding a ServiceAccount in the release namespace to a Role in the scoped namespace. The final topology needs its own offline render and effective authorization checks. |

## Security and credential design

- Retain the validating webhook with `failurePolicy: Fail` and the built-in certificate controller. Use project-owned replacement RBAC. Scope certificate Secret access to `get/update` on the exact rendered TLS Secret in `eso-system`. Retain required collection reads and named webhook updates. Review whether named CRD writes can be omitted with conversion inactive. Verify the main controller cannot read the TLS Secret or CA private key.
- Use a namespaced SecretStore in `prod` with explicit `auth.jwt.serviceAccountRef` for `prod:task-api-secret-reader`. Disable the chart's broad TokenRequest grant. Add a Role in `prod` permitting `create` on `serviceaccounts/token` only for the named reader, bound to the main ESO controller in `eso-system`. RBAC cannot constrain the token audience, so enforce the exact EKS OIDC issuer, reader subject and `sts.amazonaws.com` audience in IAM trust.
- Grant `secretsmanager:GetSecretValue` on the exact Terraform-managed application Secret ARN. This direct property mapping needs no discovery, `DescribeSecret`, write permissions, RDS master credential access or role chaining. Verify the effective encryption key before considering a scoped KMS grant. Keep bootstrap and migration under their separate identity.
- Give the main controller no ambient AWS role or static credentials. Configure SDK IMDS fallback disablement, verify network isolation from node metadata, and restrict readers, Store editors and ServiceAccount annotation changes.
- Sync only the `password` property to `db-password`. Use an encrypted native Secret in `prod` with controlled readers and workload creators, audited access, explicit ownership, and approved refresh and stale-copy limits. Mount it read-only at `/mnt/secrets-store/db-password`, and verify file mode and readability as UID/GID `65532`. Keep `DB_PASSWORD_FILE` and PostgreSQL `verify-full`. The API reads the credential at startup, so coordinate PostgreSQL password change, AWS version promotion, ESO sync, file projection and rolling replacement. Prove fresh database authentication independently of readiness.

## Image and compatibility evidence

B.4 scanned the one image shared by the main controller, webhook and certificate controller. The Linux amd64 artifact passed the existing gate with zero fixable HIGH or CRITICAL findings. Residual findings were `CVE-2026-97054` (MEDIUM) and `GO-2026-5932` (UNKNOWN). Pin all three workloads to:

`ghcr.io/external-secrets/external-secrets@sha256:a5bd805b3679f624c87168f3d55245df5a2b44688b5c8c1d2fdbc3f321ab1924`

The OCI index digest is `sha256:6888f243e5f8f7592c6d7fae2a5547c9e33531441b47b53807b9093b25a00e31`. Kubernetes 1.36 is outside documented upstream support for ESO v2.15.0. Static rendering and source review establish eligibility for further qualification. Runtime compatibility remains unverified. Review the residual findings and database freshness before the authorized runtime gate. [Upstream support policy](https://external-secrets.io/latest/introduction/stability-support/) · [Release v2.15.0](https://github.com/external-secrets/external-secrets/releases/tag/v2.15.0)

## Proposed implementation inventory

| Repository path | Planned change |
|---|---|
| `task-1/infra/eso-iam.tf`, `task-1/infra/outputs.tf` | Dedicated reader trust, exact Secret policy and role ARN output. |
| `task-4/helm-values/external-secrets.yaml` | Digest pins, scoped reconciliation, admission and RBAC settings, and approved resources. |
| `task-4/platform/eso-namespace.yaml`, `task-4/platform/eso-cert-controller-rbac.yaml` | Platform namespace and replacement policy. |
| `task-4/platform/eso-reader-identity.yaml`, `task-4/platform/eso-secret-store.yaml` | Reader, named TokenRequest binding, and regional namespaced Store. |
| `task-4/platform/eso-networkpolicy.yaml` | Necessary network rules after confirming CNI enforcement and actual endpoints. |
| `task-4/charts/task-api/templates/externalsecret.yaml`, `task-4/charts/task-api/values.yaml`, `task-4/charts/task-api/templates/deployment.yaml` | Stage the mapping and select the native volume while preserving the password path, probes and security context. Confirm ESO mode renders no CSI volume or SecretProviderClass. Preserve the protected CSI files. |
| `.github/workflows/task-2-cicd.yaml` | Review deployment inputs and sync ordering. Change only if required to enforce the approved sequence. |
| `task-4/docs/eso-database-credential-runbook.md` | Record validated installation, rotation, recovery and evidence procedures. |

## Deployment sequence and acceptance

1. Approve the final manifests, isolated EKS scope, IAM and native Secret controls, resource and recovery criteria, and Kubernetes 1.36 support risk.
2. Validate Terraform and review the IAM plan. Lint and render against Kubernetes 1.36. Check exact digests, scoped RBAC, TLS key isolation, native mount and CSI independence. Approve resource settings using measured demand and cluster and database headroom.
3. In the approved isolated environment, establish namespaces and identities, install CRDs and ESO with replacement RBAC, and verify trusted admission before creating the Store and ExternalSecret. Use disposable AWS and PostgreSQL fixtures.
4. Confirm synchronization and readable projection before rolling the application. Verify new PostgreSQL connections with `verify-full`, then qualify rotation and rollback. Record redacted evidence and any open gates before cutover review.

| Phase | Tests |
|---|---|
| Platform and identity | PL-01, PL-02, RB-01, ID-01, NET-01 |
| Certificates and admission | TLS-01, ADM-01, ADM-02, TLS-02. Verify actual leaf renewal, serving reload, and CA rollover. |
| AWS and native Secret | AWS-01, AWS-02, REN-01, SEC-01, SYNC-01. Observe token and STS credential renewal across actual expiry boundaries. |
| Application, capacity and recovery | RES-01, DB-01, REC-01A, REC-01C. REC-01B applies only if a previous qualified ESO release exists. RES-02 is advisory. |

**Acceptance status** 20 tests total, 19 mandatory when applicable, 18 applicable mandatory tests for first installation, and one advisory test. REC-01D was retired following the owner's decision to discontinue CSI. All tests are **NOT EXECUTED**. The architecture decision authorizes neither deployment nor a claim of runtime qualification.

## Recovery

Contain a failed first install before application cutover. Restore trusted webhook service or have the release owner restore the Helm-owned TLS placeholder with the existing scoped permissions. Use controlled cleanup after checking consumers and ownership. Preserve CRDs, custom resources and working Secret targets by default.

After qualification, recover to a known-good configuration of the qualified ESO release. Use a previous release only if independently qualified. For application recovery, pause rollout, restore matching PostgreSQL and AWS Secret version state, verify ESO synchronization and file projection, then roll the known-good application revision and verify fresh database connections.

## Assessment alignment and open blockers

The owner reviewed the original assessment and PRD with ChatGPT. The assessment requires secure Secrets Manager integration, scoped IAM, secure credential injection and vulnerability scanning. CSI is not mandated. The owner treats the self-developed PRD as an adaptable implementation guide. Codex relied on that account. Update DB-04 in a separately approved step to reflect the ESO implementation while retaining the security and rotation outcomes. See the [accepted ADR](../adr/001-external-secrets-database-credentials.md).

Submission-critical work remains the final split-namespace render, approval of isolated runtime access and risk, effective RBAC and IAM verification, native Secret and certificate lifecycle tests, capacity sizing, and tested credential recovery. Any mandatory test that cannot be completed within the submission window remains open. Extended telemetry is advisory.

## Repository integrity

The documentation change was made on `feature/task-4-kubernetes` at `c20602a`. Before and after checks verified all four pending CSI files against the existing SHA-256 baseline. The two documentation additions are the only changes introduced by this closure. Prior investigation evidence was preserved.
