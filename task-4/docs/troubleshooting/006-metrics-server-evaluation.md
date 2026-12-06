# 006 — Metrics Server Compatibility and Security Evaluation

## 1. Investigation metadata

- Investigation date: 1 December 2026
- Documentation date: 2 December 2026
- Branch: `feature/task-4-kubernetes`
- Baseline commit: `604d9f11ae34dd1d572ee45124fdc66a2f70315d`
- Target platform: Amazon EKS
- Kubernetes version: 1.36
- AWS region: us-east-1
- Worker architecture: Linux amd64
- Investigation stages: 4.7.4.6A, 4.7.4.6B and 4.7.4.6B.1
- Documentation stage: 4.7.4.6B.2
- Evaluation status: COMPLETE
- Image security qualification: BLOCKED
- Runtime acceptance: NOT EXECUTED

## 2. Objective

Evaluate a compatible and security-qualified Metrics Server implementation for the EKS deployment platform.

Metrics Server is required to supply resource metrics through the Kubernetes Metrics API for CPU-based Horizontal Pod Autoscaler operation.

The investigation evaluates:

- Kubernetes 1.36 compatibility.
- Linux amd64 image availability.
- Immutable container image identification.
- Vulnerability qualification.
- Terraform lifecycle integration.
- Network connectivity and TLS requirements.
- Resource consumption.
- Runtime acceptance and recovery procedures.

## 3. Application autoscaling dependency

The Task API Helm chart defines an HPA using the autoscaling/v2 API.

The configured application autoscaling parameters are:

| Parameter | Value |
|---|---|
| Minimum replicas | 2 |
| Maximum replicas | 4 |
| Target CPU utilization | 60% |
| Application CPU request | 250m |
| Approximate CPU scaling target | 150m per Pod |

The HPA requires resource metrics to calculate CPU utilization relative to the configured CPU requests.

Metrics Server unavailability does not necessarily cause an immediate application outage. However, it can prevent CPU-based autoscaling from responding correctly to increasing workload demand.

Metrics Server is not a replacement for Prometheus or CloudWatch monitoring.

## 4. Security qualification criteria

The investigation retains the existing project vulnerability gate established in the Task 2 CI/CD workflow.

An image must have:

- Zero fixable HIGH vulnerabilities.
- Zero fixable CRITICAL vulnerabilities.

The qualification must use the exact Linux amd64 image artifact and a current vulnerability database.

No vulnerability exceptions or weakened security thresholds were authorized.

Successful scanner execution is not equivalent to successful security qualification.

## 5. Initial upstream evaluation — 4.7.4.6A

The initial investigation evaluated the upstream Metrics Server v0.9.1 release.

The reported upstream compatibility matrix identifies:

- Metrics Server 0.9.x: Kubernetes 1.34 and later.
- Metrics Server 0.8.x: Kubernetes 1.31 and later.

Compatibility remains subject to the upstream version-skew guidance.

The official Helm chart version evaluated was 3.14.0, which defaults to application version 0.9.0.

The investigation rendered the chart with an immutable v0.9.1 image override.

Reported static validation results:

- Helm strict lint: PASS.
- Kubernetes 1.36 manifest rendering: PASS.
- Linux amd64 image identification: PASS.
- Vulnerability qualification: FAIL.

The packaged Helm chart archive download timed out. Static validation used the exact chart-tag source. Independent verification of the packaged archive checksum was not completed.

### Image identity

Repository:

`registry.k8s.io/metrics-server/metrics-server`

Release:

`v0.9.1`

OCI image index:

`sha256:9b0ba1926e1d3089673f45461c3c1416109dea33b3ba3434048defd380df329b`

Linux amd64 manifest:

`sha256:4dbfba731a021437b4cab5ba2092569edbd898030c27d10c6ec85e03b63789f6`

### Vulnerability results

The scan reported six fixable HIGH vulnerabilities and zero CRITICAL vulnerabilities.

| Vulnerability | Dependency | Installed version |
|---|---|---|
| CVE-2026-56854 | golang.org/x/crypto | v0.54.0 |
| CVE-2026-78661 | golang.org/x/net | v0.57.0 |
| CVE-2026-78669 | golang.org/x/net | v0.57.0 |
| CVE-2026-56851 | golang.org/x/text | v0.40.0 |
| CVE-2026-84304 | google.golang.org/grpc | v1.82.1 |
| CVE-2026-84445 | google.golang.org/grpc | v1.82.1 |

These findings were reported by the Codex-assisted investigation. The original scan JSON is currently unavailable for independent reinspection.

The upstream v0.9.1 candidate was rejected under the existing security gate.

## 6. EKS community add-on evaluation — 4.7.4.6B

A read-only AWS EKS catalog investigation was authorized to determine whether an AWS-packaged Metrics Server build was available.

The catalog query was:

```bash
aws eks describe-addon-versions \
  --region us-east-1 \
  --kubernetes-version 1.36 \
  --addon-name metrics-server \
  --output json
```

The investigation reported 42 compatible builds.

The newest reported entries were:

- v0.9.1-eksbuild.2 — default.
- v0.9.1-eksbuild.1.
- v0.9.0-eksbuild.14.

The preferred candidate was v0.9.1-eksbuild.2.

Reported compatibility:

- Kubernetes 1.36.
- Linux amd64 and arm64.
- EC2 worker nodes.
- EKS platform compatibility wildcard.

### Supported configuration

The exact-build configuration schema was investigated using the EKS DescribeAddonConfiguration API.

The schema reportedly exposes:

- Resource requests and limits.
- Replica count.
- Pod placement.
- Pod disruption budget.
- Host networking.
- Backend port.
- Optional add-on resizer configuration.

Reported defaults include two replicas, backend TCP port 10251, host networking disabled and the optional resizer disabled.

No Pod Identity requirements were reported.

The schema did not expose an image override, kubelet TLS arguments or APIService CA configuration.

### Qualification blocker

The EKS catalog and configuration APIs did not disclose the actual container image repository or immutable manifest digest.

The build-specific AWS attribution archive was inspected, but no authoritative build-to-image mapping was established.

Consequently:

- EKS compatibility: PASS at catalog level.
- Supported configuration review: PASS.
- Immutable image identification: BLOCKED.
- Vulnerability qualification: BLOCKED.
- Runtime acceptance: NOT EXECUTED.

The upstream v0.9.1 vulnerability findings cannot be attributed automatically to the AWS-packaged build.

## 7. Final bounded investigation — 4.7.4.6B.1

Two additional upstream releases were evaluated to determine whether a compatible alternative could satisfy the unchanged security gate.

### Comparative results

| Candidate | Fixable HIGH | Fixable CRITICAL | Gate |
|---|---:|---:|---|
| Upstream v0.9.1 | 6 | 0 | FAIL |
| Upstream v0.9.0 | 22 | 0 | FAIL |
| Upstream v0.8.1 | 49 | 2 | FAIL |
| EKS v0.9.1-eksbuild.2 | Unknown | Unknown | BLOCKED |

### Immutable Linux amd64 image manifests

v0.9.0:

`sha256:25d291fde59974547bac6f07fa9d6cf6f5bedd1f19d60c893311c5e741e0a42f`

v0.8.1:

`sha256:6231fb0a1ffab76c92ab880f51a0d11b290f688373647bcedff85af025dfd8a9`

### Scanner metadata

- Scanner: Trivy 0.76.2.
- Vulnerability database updated: 30 November 2026, approximately 18:59 UTC.
- Database reported current at scan time.
- Target platform: Linux amd64.
- Image source: remote registry.
- Scans executed sequentially.
- Scanner exit status: 0.
- Ignore rules: none applied.
- Unfixed findings: zero reported for all three upstream candidates.

All three upstream candidates failed the established security gate.

Evaluating older Metrics Server releases did not resolve the container image vulnerability qualification failure. Both older candidates contained more fixable HIGH and CRITICAL vulnerabilities in total than v0.9.1. Consequently, none of the three evaluated upstream releases satisfied the project's established vulnerability gate.

The bounded investigation was concluded without selecting an upstream release.

## 8. Root cause analysis

Two distinct qualification problems were identified.

### Upstream security failure

The evaluated upstream images contained vulnerable software dependencies with available fixes.

The images therefore failed the project's zero-fixable-HIGH/CRITICAL vulnerability gate.

Kubernetes compatibility did not establish image security.

### EKS artifact discoverability blocker

The AWS add-on catalog established version compatibility but did not provide sufficient artifact identity information for independent vulnerability scanning.

Without an authoritative Linux amd64 manifest digest and access to the corresponding artifact, the security qualification could not be completed.

This is an evidence and artifact discoverability blocker, not a confirmed vulnerability failure for the AWS build.

## 9. Network and TLS requirements

Two independent communication paths require verification.

### Kubernetes API aggregation

The EKS control plane must reach the Metrics Server backend on TCP port 10251 for the preferred AWS community add-on configuration.

The APIService must establish trusted TLS communication with the Metrics Server backend.

### Kubelet metrics collection

Metrics Server must reach the worker kubelets on TCP port 10250, subject to the configured kubelet serving port.

Kubelet certificate verification must remain enabled.

The selected node address must match the certificate identity, and the certificate must chain to a trusted CA.

The repository worker security group explicitly permits control-plane ingress on ports 10250 and 9443.

No explicit port 10251 rule was identified during the investigation.

Effective reachability remains unverified because additional security groups, network ACLs and Pod networking can influence the communication path.

No speculative security group modification was made.

## 10. Architectural alternatives

| Alternative | Decision |
|---|---|
| Upstream v0.9.1 | Rejected: security gate failure |
| Upstream v0.9.0 | Rejected: security gate failure |
| Upstream v0.8.1 | Rejected: security gate failure |
| Custom patched image | Deferred: additional maintenance and qualification burden |
| EKS v0.9.1-eksbuild.2 | Preferred candidate, pending controlled qualification |
| Vulnerability exceptions | Rejected |
| Disabling TLS verification | Rejected |

The EKS community add-on is preferred because it aligns with the existing Terraform-managed EKS add-on lifecycle.

This preference does not constitute production approval.

## 11. Controlled deployment-phase qualification

The following procedure requires separate owner authorization.

1. Establish an isolated qualification environment and record existing add-on and APIService ownership.
2. Install the pinned EKS community add-on v0.9.1-eksbuild.2 with the optional resizer disabled.
3. Identify all deployed container images, runtime image IDs and worker architectures.
4. Resolve each applicable runtime image identity to an authoritative Linux amd64 manifest digest.
5. Scan the exact artifacts using a current Trivy vulnerability database.
6. Apply the unchanged zero-fixable-HIGH/CRITICAL security gate.
7. Verify kubelet TLS certificate validation and address matching.
8. Verify APIService serving-certificate trust and control-plane connectivity.
9. Verify resource metrics availability.
10. Proceed to application HPA acceptance only after security and platform qualification pass.

A runtime image ID or image configuration digest alone must not be treated as an authoritative manifest digest.

If artifact identification or scanning remains impossible, the security gate remains BLOCKED.

### Containment and recovery

If security, TLS or connectivity qualification fails:

- Stop progression to application acceptance.
- Capture sanitized diagnostic evidence.
- Remove the test add-on through its owning EKS lifecycle mechanism.
- Verify removal of test-owned workloads and APIService registration.
- Verify that unrelated infrastructure remains intact.
- Document the failure and obtain owner approval before further implementation.

The main application environment must not depend on an unqualified Metrics Server installation.

## 12. Runtime acceptance criteria

| Check | Required result | Status |
|---|---|---|
| Exact deployed image identity | Authoritative digest established | NOT EXECUTED |
| Image vulnerability scan | Security gate passes | NOT EXECUTED |
| Metrics Server workloads | Ready and stable | NOT EXECUTED |
| Kubelet TLS | Trusted certificate and address verification | NOT EXECUTED |
| APIService TLS | Trusted serving certificate | NOT EXECUTED |
| APIService availability | Available=True | NOT EXECUTED |
| Node metrics | Available | NOT EXECUTED |
| Pod metrics | Available | NOT EXECUTED |
| kubectl top nodes | Successful | NOT EXECUTED |
| kubectl top pods | Successful | NOT EXECUTED |
| HPA CPU metrics | Numeric utilization values | NOT EXECUTED |
| HPA ScalingActive | True | NOT EXECUTED |
| Controlled scale-out | Within configured maximum of four replicas | NOT EXECUTED |
| Controlled scale-in | Returns to configured minimum of two replicas after stabilization | NOT EXECUTED |
| Application readiness | Maintained during acceptance testing | NOT EXECUTED |

Resource requests and limits must be evaluated against available worker capacity.

The initial upstream evaluation considered provisional requests of 100m CPU and 200Mi memory, with limits of 250m CPU and 300Mi memory. These are not approved final AWS add-on resource settings.

## 13. Observability implications for Task 5

The Metrics Server dependency introduces additional operational monitoring requirements.

Proposed alerts include:

- MetricsAPIUnavailable.
- HPAUnableToCalculateReplicas.
- HPAMetricsMissing.
- HPAAtMaximumReplicas.
- TaskAPIReplicasBelowMinimum.
- KubernetesNodeNotReady.
- ClusterAutoscalerScaleUpFailure.

The exact metric sources, alert expressions and thresholds will be established during Task 5 implementation.

These proposed alert names are project-specific design contracts, not verified upstream metric names.

Monitoring must distinguish loss of autoscaling capability from immediate customer-facing application unavailability.

## 14. Evidence preservation incident — 2 December 2026

During documentation closure, the original temporary investigation artifacts could not be located.

Missing locations included:

- `/tmp/task4-eso/`
- `/tmp/task4-metrics-server/`

The owner independently investigated the Linux environment.

### Diagnostic findings

- System boot time: 1 December 2026, 14:46 WAT.
- The restart occurred after the Metrics Server investigation.
- `/tmp` resides on the Btrfs root filesystem.
- The systemd-tmpfiles configuration includes:

```text
D /tmp 1777 root root -
```

- Searches of `/tmp` and the relevant home directories returned no matching investigation artifacts.

The likely explanation is system-managed temporary directory cleanup associated with the environment restart.

Historical service logs were not inspected to conclusively prove that the removal operation executed.

### Evidence limitation

The original raw scan JSON, EKS catalog responses, configuration responses and historical CSI checksum file are currently unavailable.

The historical investigation findings in this document were reconstructed from the previously supplied Codex-assisted reports.

They must not be represented as newly executed scans or independently recovered raw evidence.

### Corrective action

The owner established persistent evidence directories under:

`/home/munaplay/project-evidence/`

The following directories were created:

- task-4/csi/
- task-4/eso/
- task-4/metrics-server/
- task-5/monitoring/
- task-5/incident-response/

A new CSI checksum baseline was generated:

`task-4/csi/csi-baseline-2026-12-02.sha256`

All four protected CSI files passed verification against this new baseline.

The new baseline establishes integrity from 2 December 2026 onward. It does not retrospectively verify the missing historical baseline.

The repository baseline was also preserved:

`task-4/repository-baseline-2026-12-02.txt`

Recorded timestamp:

`2026-12-02T05:44:26+01:00`

Recorded commit:

`604d9f11ae34dd1d572ee45124fdc66a2f70315d`

## 15. Repository integrity

The owner independently confirmed the expected branch, commit and pending CSI working-tree changes.

Protected files:

- `task-4/charts/task-api/templates/secretproviderclass.yaml`
- `task-4/docs/database-secret-contract.md`
- `task-4/helm-values/secrets-store-csi-driver-provider-aws.yaml`
- `task-4/helm-values/secrets-store-csi-driver.yaml`

The first two files remain modified, and the latter two remain untracked.

No unexpected working-tree entries were reported during baseline verification.

The tracked unstaged diff passed `git diff --check`.

The completed ESO implementation remains outside the scope of this documentation change.

No infrastructure provisioning, add-on installation or Kubernetes runtime qualification was performed during the documented evaluation.

## 16. Evidence inventory

### Historical artifacts currently unavailable

- Upstream v0.9.1 scan JSON.
- Upstream v0.9.0 scan JSON.
- Upstream v0.8.1 scan JSON.
- EKS Kubernetes 1.36 catalog response.
- EKS exact-build configuration response.
- AWS attribution archive.
- Historical CSI checksum baseline.

### Independently confirmed persistent artifacts

- `csi-baseline-2026-12-02.sha256`
- `repository-baseline-2026-12-02.txt`

### Proposed screenshot evidence

- metrics-server-upstream-security-gate-fail.png
- metrics-server-hpa-configuration.png
- metrics-server-eks-addon-compatibility-pass.png
- metrics-server-eks-addon-configuration.png
- metrics-server-backend-network-investigation.png
- metrics-server-alternative-image-security-comparison.png
- temporary-artifacts-system-restart.png
- temporary-artifacts-cleanup-configuration.png
- temporary-artifacts-recovery-search.png
- csi-persistent-checksum-baseline.png
- task4-repository-baseline-dec02.png

Screenshot existence must be verified before inclusion in the final assessment evidence.

## 17. Troubleshooting lessons learned

- Kubernetes compatibility does not establish image security.
- Managed add-on availability does not establish vulnerability qualification.
- Scanner exit status must be distinguished from the security gate verdict.
- Immutable image identity is necessary for reproducible qualification.
- Older releases do not necessarily provide improved security.
- TLS verification must not be disabled to bypass connectivity problems.
- Metrics Server availability and application availability represent different failure domains.
- Investigation evidence must be preserved outside disposable temporary directories.
- Reconstructed reports must be distinguished from original raw evidence.
- A newly generated checksum baseline cannot retrospectively establish historical integrity.
- Bounded investigations prevent unresolved dependencies from consuming the entire project delivery schedule.

## 18. Technical references

Reference destinations used or identified during the investigation:

- [AWS EKS Metrics Server](https://docs.aws.amazon.com/eks/latest/userguide/metrics-server.html)
- [AWS EKS community add-ons](https://docs.aws.amazon.com/eks/latest/userguide/community-addons.html)
- [AWS DescribeAddonVersions API](https://docs.aws.amazon.com/eks/latest/APIReference/API_DescribeAddonVersions.html)
- [AWS DescribeAddonConfiguration API](https://docs.aws.amazon.com/eks/latest/APIReference/API_DescribeAddonConfiguration.html)
- [Metrics Server official repository and compatibility matrix](https://github.com/kubernetes-sigs/metrics-server)
- [Metrics Server official releases](https://github.com/kubernetes-sigs/metrics-server/releases)
- [Kubernetes Horizontal Pod Autoscaling](https://kubernetes.io/docs/tasks/run-application/horizontal-pod-autoscale/)
- [Trivy documentation](https://trivy.dev/latest/docs/)

Related repository files:

- `task-1/infra/addons.tf`
- `task-1/infra/security-groups.tf`
- `task-1/infra/variables.tf`
- `.github/workflows/task-2-cicd.yaml`
- `task-4/charts/task-api/templates/hpa.yaml`
- `task-4/charts/task-api/values.yaml`

## 19. Final evaluation decision

The bounded Metrics Server investigation is complete.

No evaluated upstream image satisfies the existing vulnerability gate.

The EKS community add-on v0.9.1-eksbuild.2 remains the preferred candidate for controlled deployment-phase qualification.

Its immutable image identity and security qualification remain BLOCKED.

Metrics Server implementation is deferred until the required qualification can be completed.

The project may proceed with independent offline validation and Terraform plan review without treating Metrics Server as an approved production component.

No security exception, TLS bypass or production acceptance has been granted.

Runtime acceptance remains NOT EXECUTED.

Documentation closure is subject to owner review, local validation and Git integration.