# 004 — External Secrets Operator evaluation

**Evaluation date** 30 November 2026

**Milestone** 4.7.4.5A

**Status** Adoption deferred. ESO v2.15.0 remains the preferred candidate for further qualification under milestone 4.7.4.5B. PRD DB-04 remains in force and milestone 4.7.4.5 remains blocked.

## 1. Release support and verified artifacts

ESO and the official `external-secrets` Helm chart are published through the ESO project and its Helm index. As of this evaluation, `v2.15.0` was the latest stable application release. The project supports its current minor and lists the Kubernetes versions it tests. The matrix lists 2.15 against Kubernetes 1.37. ESO 2.13 is the newest line listed against Kubernetes 1.36 and reached end of life on 23 October 2026. The chart's Kubernetes version constraint and an offline render establish template eligibility. Upstream runtime support and behavior on EKS 1.36 require separate evidence. [Official support matrix](https://external-secrets.io/latest/introduction/stability-support/) · [Release v2.15.0](https://github.com/external-secrets/external-secrets/releases/tag/v2.15.0) · [Release v2.13.0](https://github.com/external-secrets/external-secrets/releases/tag/v2.13.0) · [Official Helm index](https://charts.external-secrets.io/index.yaml)

| Chart / application | Chart archive SHA-256 | OCI index digest | Linux amd64 manifest digest |
|---|---|---|---|
| `2.15.0` / `v2.15.0` | `ed94d41cc67e392ea45e370345eb491b0fdc21387f1aaaefcf8e2e6c85089e1d` | `sha256:6888f243e5f8f7592c6d7fae2a5547c9e33531441b47b53807b9093b25a00e31` | `sha256:a5bd805b3679f624c87168f3d55245df5a2b44688b5c8c1d2fdbc3f321ab1924` |
| `2.13.0` / `v2.13.0` | `f693a96f0d929a07e000dd39e68b92a1a1343c5bc440ebab091b03da30bcac3a` | `sha256:f799d87a6a959e597a4ba7a8d2379886292c3fcfbee678f7dc2d3566051bcb96` | `sha256:d16fc7b4159822f1edd92568cdf72a5f0f19c395bd3960e7601c1aa934f2ee07` |

Both chart archives matched the official index. The controller, webhook and certificate controller render the same distinct image per version, `ghcr.io/external-secrets/external-secrets`. Both indexes advertise Linux amd64, arm64, ppc64le and s390x. The amd64 manifests were checked by SHA-256 and their config digests matched the image IDs in the Trivy reports.

## 2. Security gate and offline compatibility

Trivy 0.76.2 scanned the Debian packages and Go binary in each Linux amd64 artifact. The unchanged gate requires zero fixable HIGH or CRITICAL findings.

| Image | Fixable HIGH / CRITICAL | Unfixed HIGH / CRITICAL | Result |
|---|---:|---:|---|
| `v2.15.0` | 0 / 0 | 0 / 0 | Direct gate exited 0 |
| `v2.13.0` | 3 / 0 | 0 / 0 | Direct gate timed out. Conversion of the completed scan report exited 1. |

| v2.13.0 finding | Package | Installed | Fixed version reported |
|---|---|---|---|
| CVE-2026-116587 | `github.com/go-jose/go-jose/v4` | `v4.1.4` | `4.1.6` |
| CVE-2026-78661 | `golang.org/x/net` | `v0.61.0` | `0.62.0` |
| CVE-2026-111943 | Go standard library | `v1.27.2` | `1.27.3` on the 1.27 branch. Trivy also lists `1.26.10` for the 1.26 branch. |

The Trivy database refresh failed because the filesystem ran out of space. Both completed scans used the intact **28 November 2026 01:04 UTC** database snapshot. The initial unfiltered `v2.15.0` scan timed out and a longer retry completed. The `v2.13.0` direct gate reported a timeout rather than a vulnerability verdict. Its completed JSON inventory independently contained the three fixable HIGH findings. Successful compilation of a policy report from that inventory is distinct from the timed-out direct run. Refresh the database and rescan before any adoption decision.

Both chart releases passed strict Helm lint and rendered with `--kube-version 1.36.0`. Both rendered `external-secrets.io/v1` schemas with the evaluated namespaced store, AWS JWT service account reference and ExternalSecret mapping fields. Each scoped render contained 20 CRDs and three non-root, non-privileged Deployments. With one replica each, evaluated requests were 100m CPU and 128 MiB for the controller and 50m CPU and 64 MiB each for the webhook and certificate controller. Total requests were **200m CPU and 256 MiB**. A separate render confirmed all three `v2.15.0` image references could use the exact amd64 digest.

## 3. Architecture comparison and proposed controls

| Area | Current CSI design | Proposed ESO design |
|---|---|---|
| Credential delivery | ASCP and CSI mount from AWS Secrets Manager using scoped IRSA. | Namespaced ESO synchronization writes one Kubernetes Secret key. The API mounts it as a native Secret volume. |
| Identity | `prod:task-api` uses the existing application role. Bootstrap uses its separate migration role. | A dedicated `prod:task-api-secret-reader` identity reads the application secret. The API consumes the projected file. Bootstrap and migration keep their own role. |
| Operational footprint | Privileged driver and provider DaemonSets, node mount tooling and CSI CRD hooks. | Controller, webhook and certificate controller with cluster-level CRD and webhook lifecycle. Controller reconciliation is scoped to `prod`. |
| Credential rotation | Coordinate PostgreSQL password change and Secrets Manager version promotion. Roll the API so new CSI mounts and processes read the new password. | Coordinate the same database and source change, confirm ESO reconciliation and Kubernetes projection, then roll the API. Refresh updates the mounted file, while the existing Go process keeps the credential it loaded at startup. |
| Credential exposure | The password is delivered through the workload mount. | The password also exists in a Kubernetes API Secret. Storage encryption, access controls and stale-copy handling are required. |

Use a namespaced `SecretStore` in `prod`. Configure `auth.jwt.serviceAccountRef` for `task-api-secret-reader`. The proposed trust allows `sts:AssumeRoleWithWebIdentity` through the existing EKS OIDC provider with `sub=system:serviceaccount:prod:task-api-secret-reader` and `aud=sts.amazonaws.com`. Scope `GetSecretValue` and `DescribeSecret` to the exact Terraform-managed application secret ARN. Use explicit mapping and no discovery or writes. Scope TokenRequest authorization to the named account and verify denial for other accounts. Retain the separate bootstrap identity and deny access to the RDS master secret. [ESO AWS access](https://external-secrets.io/latest/provider/aws-access/) · [Existing IRSA trust pattern](../../../task-1/infra/oidc.tf)

The tested scoped render uses a namespaced Role for the main controller's Secret permissions and disables its broad TokenRequest grant. **The certificate controller still has cluster-wide `get/list/watch` on Secrets**, through its ClusterRoleBinding. Its named update and patch permission does not narrow that read access. Treat this as an adoption blocker. A future certificate-management or RBAC design must demonstrate narrower access while retaining webhook TLS and certificate renewal. Restrict store edits, Secret access and workload creation in `prod`. EKS 1.36 default envelope encryption protects stored API data. Authorized readers and workloads can still access plaintext. [EKS default envelope encryption](https://docs.aws.amazon.com/eks/latest/userguide/envelope-encryption.html)

A proposed `ExternalSecret` reads the `password` property from the application secret's `AWSCURRENT` version and projects only `db-password`. Mount the Secret volume read-only at `/mnt/secrets-store`, using mode `0444` and no `subPath`. This preserves `DB_PASSWORD_FILE`, UID 65532 and the Go code. The mode allows reads by identities able to traverse the mount, so confine the mount to the API container. Preserve the RDS CA and PostgreSQL `verify-full`. [ExternalSecret API](https://external-secrets.io/latest/api/externalsecret/) · [Current database secret contract](../database-secret-contract.md)

Use an explicit periodic refresh interval, an ESO-owned target Secret and an approved stale-data policy. A retain policy preserves the last synchronized copy if the source is removed and requires alerting and cleanup. For rotation, stage the replacement password, update PostgreSQL, promote the corresponding Secrets Manager version, and confirm ESO reconciles after promotion and the volume receives the new value before rolling the API. Verify readiness and a fresh database connection. For rollback, restore a matching PostgreSQL password and Secrets Manager version, reconcile, then roll again. New connections using the old password can fail during the change window.

## 4. Proposed implementation and disposition

All entries below require later approval. The four pending CSI files are retained as they stand during this evaluation.

| Path | Future disposition |
|---|---|
| `task-4/charts/task-api/templates/secretproviderclass.yaml` | Retain now. Retire from the active chart only after approved cutover and rollback review. |
| `task-4/docs/database-secret-contract.md` | Retain now. Revise for ESO if approved and preserve the existing CSI evidence. |
| `task-4/helm-values/secrets-store-csi-driver-provider-aws.yaml` | Retain now. Retire from the active sequence only after cutover and an inventory of CSI consumers. |
| `task-4/helm-values/secrets-store-csi-driver.yaml` | Retain now. Retire under the same conditions and preserve the pin and validation record. |
| `task-1/infra/oidc.tf`, `task-1/infra/rds_database.tf`, `task-1/infra/outputs.tf` | Add the dedicated reader role, application-secret policy and role output. Review removal of the API's old CSI access after cutover. |
| `task-4/helm-values/external-secrets.yaml` | Add the approved release, digest, scope, resource requests and certificate-controller RBAC settings. |
| `task-4/platform/eso-serviceaccount.yaml`, `task-4/platform/eso-tokenrequest-rbac.yaml` | Add the reader identity and narrowly scoped TokenRequest permission. |
| `task-4/platform/eso-secretstore.yaml`, `task-4/platform/eso-externalsecret.yaml` | Add the AWS store and password projection as separately ordered resources. |
| `task-4/charts/task-api/values.yaml`, `task-4/charts/task-api/templates/deployment.yaml`, `task-4/charts/task-api/templates/serviceaccount.yaml` | Switch to the native Secret volume and retire CSI-specific wiring after acceptance. Preserve the password-file path, non-root context and RDS CA mount. |

Assign CRD ownership to one platform release and review upgrade and deletion behavior independently from workloads. Establish namespaces and the reader identity, then install ESO and verify its webhook TLS. Complete bootstrap before expecting successful reconciliation. Verify the namespaced store and ExternalSecret are ready before rolling the API. Confirm fresh pods and rotation behavior before retiring any shared CSI component. CSI rollback requires a passing, functioning CSI stack. That prerequisite is currently outstanding.

Deferred runtime acceptance covers EKS 1.36 admission and webhook readiness, certificate renewal, controller resource use, STS and Secrets Manager connectivity, exact role assumption and negative authorization checks, UID 65532 file readability, `verify-full` readiness, and rotation and rollback without printing credentials. Kubernetes runtime compatibility remains unverified.

## 5. Proposed ADR and DB-04 amendment

**ADR title** Evaluate namespaced ESO synchronization for mounted database credentials

**Status** Proposed and unapproved. Adoption deferred.

The original PRD was unavailable locally. This proposal uses the project owner's description of DB-04 and §11. Keep CSI as the current DB-04 design. ESO remains the preferred alternative for a later review because it preserves the password-file interface and removes the privileged CSI mount path. It introduces a Kubernetes API Secret copy, webhook and certificate lifecycle, and a reconciliation step in rotation.

**Proposed DB-04 replacement clause for review only**

> AWS Secrets Manager remains authoritative for the restricted PostgreSQL application credential. External Secrets Operator uses a namespaced SecretStore and a dedicated scoped IRSA role to synchronize only the application password into a Kubernetes Secret in prod. The API reads the password from a read-only native Secret volume at DB_PASSWORD_FILE. Preserve the separate bootstrap identity and PostgreSQL verify-full TLS. Document and verify synchronization, coordinated restart, rotation and rollback without exposing credential material.

**Decision on 30 November:** Defer ESO adoption. The gate-passing version lacks upstream Kubernetes 1.36 test coverage, the 1.36-tested version is end-of-life and fails the gate, and certificate-controller Secret access remains too broad for the proposed isolation. ESO v2.15.0 is the preferred candidate for further qualification under 4.7.4.5B. Adoption still requires a reviewed Kubernetes support decision, a fresh scan, resolved RBAC and approved runtime validation. The PRD amendment remains unapproved.

## 6. Screenshot evidence

The project owner captured these five screenshots from the official support page and the existing evaluation artifacts. The commands show how to display the corresponding local evidence.

### Release metadata and chart compatibility

```bash
jq -r '.[] | select(.tag_name == "v2.15.0" or .tag_name == "v2.13.0") |
  "\(.tag_name)  published=\(.published_at)  prerelease=\(.prerelease)"' /tmp/task4-eso/releases.json
for chart in /tmp/task4-eso/chart.tgz /tmp/task4-eso/chart-2.13.0.tgz; do
  helm show chart "$chart" | grep -E '^(version|appVersion|kubeVersion):'
done
```

**Expected evidence** Stable release metadata and the chart Kubernetes constraints. The saved release JSON and charts do not contain the upstream Kubernetes test matrix. The separate screenshot captures the upstream coverage rows from the [official support matrix](https://external-secrets.io/latest/introduction/stability-support/).

![Stable ESO release dates and chart Kubernetes constraints](../../assets/eso-troubleshooting/01-eso-release-and-chart-compatibility.png)

![Upstream support matrix showing ESO 2.15 tested on Kubernetes 1.37 and ESO 2.13 tested on 1.36](../../assets/eso-troubleshooting/01a-eso-upstream-kubernetes-support.png)

### Vulnerability gate results

```bash
for version in 2.15.0 2.13.0; do
  printf '\nESO v%s saved findings\n' "$version"
  jq -r '[.Results[] | .Vulnerabilities[]? | select(.Severity == "HIGH" or .Severity == "CRITICAL")] |
    "Fixable: \([.[] | select((.FixedVersion // "") != "")] | length)  Unfixed: \([.[] | select((.FixedVersion // "") == "")] | length)",
    (.[] | [.Severity, .VulnerabilityID, .PkgName, .InstalledVersion, .FixedVersion] | @tsv)' "/tmp/task4-eso/$version.scan.json"
done
grep -o 'context deadline exceeded' /tmp/task4-eso/2.13.0.gate.log
```

**Expected evidence** Zero findings for 2.15.0, three fixable HIGH findings for 2.13.0, and the direct-run timeout. The corresponding saved gate reports are `2.15.0.gate.log` and `2.13.0.gate-from-report.txt`.

![Saved ESO scan findings showing zero findings for v2.15.0 and three fixable HIGH findings plus the direct-run timeout for v2.13.0](../../assets/eso-troubleshooting/02-eso-image-security-gate.png)

### Helm validation

```bash
for chart in /tmp/task4-eso/chart.tgz /tmp/task4-eso/chart-2.13.0.tgz; do
  helm lint --strict "$chart" --kube-version 1.36.0 -n external-secrets \
    --set scopedNamespace=prod,scopedRBAC=true,rbac.serviceAccountTokenCreate=false \
    --set processPushSecret=false,processClusterPushSecret=false,processClusterExternalSecret=false,processClusterStore=false,processClusterGenerator=false \
    --set crds.createPushSecret=false,crds.createClusterPushSecret=false,crds.createClusterExternalSecret=false,crds.createClusterSecretStore=false,crds.createClusterGenerator=false \
    --set resources.requests.cpu=100m,resources.requests.memory=128Mi \
    --set webhook.resources.requests.cpu=50m,webhook.resources.requests.memory=64Mi \
    --set certController.resources.requests.cpu=50m,certController.resources.requests.memory=64Mi
done
grep -H -E '^[[:space:]]+image: ghcr.io/external-secrets/' /tmp/task4-eso/*.scoped.yaml
```

**Expected evidence** Strict lint reports zero failures for both local archives, followed by three saved image references per scoped render. The original lint transcript was not saved. This command reproduces lint locally and reads the existing renders.

![Strict Helm lint results for Kubernetes 1.36 and image references from the saved scoped renders](../../assets/eso-troubleshooting/03-eso-helm-kubernetes-136-validation.png)

### Certificate-controller RBAC

```bash
python3 - <<'PY'
from pathlib import Path
import yaml

name = "eso-external-secrets-cert-controller"
for version in ("2.15.0", "2.13.0"):
    path = Path(f"/tmp/task4-eso/{version}.scoped.yaml")
    docs = [item for item in yaml.safe_load_all(path.read_text()) if item]
    role = next(item for item in docs if item["kind"] == "ClusterRole" and item["metadata"]["name"] == name)
    binding = next(item for item in docs if item["kind"] == "ClusterRoleBinding" and item["roleRef"]["name"] == name)
    print(f"ESO {version}: ClusterRole {name}")
    print(yaml.safe_dump({
        "secretRules": [rule for rule in role["rules"] if "secrets" in rule.get("resources", [])],
        "boundSubjects": binding["subjects"],
    }, sort_keys=False).rstrip())
PY
```

**Expected evidence** Both releases show an unrestricted Secret `get/list/watch` rule and a certificate-controller service account bound through a ClusterRoleBinding. A separate named update/patch rule appears alongside it. This command requires Python and PyYAML.

![Rendered certificate-controller ClusterRole and binding showing cluster-wide Secret read permissions](../../assets/eso-troubleshooting/04-eso-cert-controller-cluster-secret-rbac.png)

### Available evidence inventory

| Evidence | Files in `/tmp/task4-eso/` |
|---|---|
| Official release records and chart checksums | `releases.json`, `index.yaml`, `chart.tgz`, `chart-2.13.0.tgz` |
| Image identity | `2.15.0.index.json`, `2.13.0.index.json`, both versions' `*.amd64.json` and `*.amd64.digest` |
| Completed scan inventories | `2.15.0.scan.json`, `2.13.0.scan.json` |
| Gate runs and conversion | `2.15.0.gate.log`, `2.13.0.gate.log`, `2.13.0.gate-from-report.txt` |
| Offline configuration | `2.15.0.scoped.yaml`, `2.13.0.scoped.yaml`, `2.15.0.pinned.yaml`, `defaults.yaml` |

The local artifacts are temporary investigation evidence. A standalone copy of the upstream tester support matrix, original lint transcript and live EKS acceptance evidence are unavailable.
