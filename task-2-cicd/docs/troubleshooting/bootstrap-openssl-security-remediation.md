# PostgreSQL Bootstrap Image — OpenSSL Security Remediation

## 1. Incident overview

| Field | Details |
|---|---|
| Date | 5 December 2026 |
| Project | cloud-Autoscaler-infra-onEks |
| Validation phase | Project-wide validation — Part C.4 |
| Affected workflow | Task 2 — Test, Scan, and Publish |
| Branch | feature/task-4-kubernetes |
| Pull request | #6 |
| Affected file | task-4/bootstrap/Dockerfile |
| Remediation commit | e4c1d93 |
| Status | Resolved and validated in CI |

## 2. Problem identification

During project-wide validation, the Task 2 CI workflow failed at the PostgreSQL bootstrap image security scanning stage.

The Go application tests, Python bootstrap tests, application image build, application image security scan and PostgreSQL bootstrap image build completed successfully.

However, Trivy detected fixable HIGH-severity vulnerabilities in the PostgreSQL bootstrap image, causing the security gate to fail.

Failed workflow:

https://github.com/mygithubwisdom/cloud-Autoscaler-infra-onEks/actions/runs/47486399919

The security gate correctly prevented the workflow from progressing beyond the failed scan.

## 3. Investigation and root cause

I identified from the investigation vulnerable Debian OpenSSL packages within the Python-based PostgreSQL bootstrap container image.

The affected packages were:

- libssl3t64
- openssl
- openssl-provider-legacy

The existing Dockerfile already included a targeted upgrade for libzstd1 but did not explicitly upgrade the affected OpenSSL packages.

The immediate cause of the CI failure was the presence of fixable vulnerabilities in the container image's operating system dependencies, rather than a failure in the Go application or PostgreSQL bootstrap business logic.

The precise reason why the vulnerabilities were detected in this run after an earlier successful workflow was not independently established. Possible contributing factors include vulnerability database updates, base image changes and package repository updates.

## 4. Remediation strategy

A targeted operating system package upgrade was selected instead of a broad dependency upgrade or a change to the security scanning policy.

### Previous Dockerfile configuration

```dockerfile
RUN apt-get update \
    && apt-get install -y --no-install-recommends --only-upgrade libzstd1 \
    && rm -rf /var/lib/apt/lists/*
```

### Updated Dockerfile configuration

```dockerfile
RUN apt-get update \
    && apt-get install -y --no-install-recommends --only-upgrade \
        libzstd1 \
        libssl3t64 \
        openssl \
        openssl-provider-legacy \
    && rm -rf /var/lib/apt/lists/*
```

This approach retained the existing libzstd1 upgrade while extending the targeted package upgrade to the affected OpenSSL components.

The remediation preserved:

- The existing Python base image configuration.
- PostgreSQL bootstrap application logic.
- Python dependency requirements.
- Non-root container execution.
- Existing Trivy security gate configuration.
- Existing infrastructure and Kubernetes architecture.

No vulnerability exceptions or security policy bypasses were introduced.

## 5. Local validation and architecture limitation

The project owner reviewed the Dockerfile changes using:

```bash
git diff -- task-4/bootstrap/Dockerfile
git diff --check -- task-4/bootstrap/Dockerfile
docker version
docker buildx version
```

The Dockerfile diff and whitespace checks passed.

The local environment reported:

| Component | Version or architecture |
|---|---|
| Docker Engine | 29.9.3 |
| Docker Buildx | v0.38.1 |
| Local host architecture | linux/arm64 |
| Target image architecture | linux/amd64 |

An AMD64 container build was attempted using:

```bash
docker buildx build \
  --platform linux/amd64 \
  --pull \
  --no-cache \
  --load \
  -t assessment-db-bootstrap:security-fix \
  task-4/bootstrap
```

The base image downloaded successfully, but the build failed with:

```text
exec /bin/sh: exec format error
```

The failure occurred before the operating system package upgrade could execute.

This indicated that the local ARM64 environment could not execute the AMD64 container binaries with its existing configuration.

The error did not establish a defect in the proposed OpenSSL remediation.

## 6. Alternative validation approach

Two approaches were considered:

| Approach | Trade-off |
|---|---|
| Configure local AMD64 emulation | Additional configuration, troubleshooting and validation overhead |
| Use the existing GitHub Actions runner | Target architecture validation through the established CI security workflow |

GitHub Actions was selected to avoid unnecessary changes to the local development environment and to validate the remediation through the existing CI pipeline.

Local AMD64 emulation was not configured.

The Dockerfile modification was committed and pushed using the focused commit:

```text
e4c1d93 fix(bootstrap): upgrade OpenSSL packages to remediate HIGH vulnerabilities
```

## 7. CI validation and recovery

The subsequent Task 2 workflow completed successfully.

| Field | Result |
|---|---|
| Workflow run ID | 47491176710 |
| Job ID | 145584022328 |
| Workflow duration | 1 minute 31 seconds |
| Job duration | 1 minute 27 seconds |
| Trigger | pull_request |
| Result | Success |

Successful workflow:

https://github.com/mygithubwisdom/cloud-Autoscaler-infra-onEks/actions/runs/47491176710

The project owner independently verified the individual workflow steps using:

```bash
gh run view 47491176710 --job 145584022328
```

The following checks completed successfully:

| Validation check | Result |
|---|---|
| Go application unit tests | PASS |
| PostgreSQL bootstrap unit tests | PASS |
| Application container image build | PASS |
| Application image vulnerability scan | PASS |
| PostgreSQL bootstrap image build | PASS |
| PostgreSQL bootstrap image vulnerability scan | PASS |

The existing security gate was satisfied without introducing vulnerability exclusions or reducing its severity requirements.

AWS OIDC authentication, Amazon ECR authentication and both image publication steps were skipped during the pull request workflow.

Consequently, this run demonstrates successful testing, image construction and security validation, but does not demonstrate image publication or AWS deployment.

## 8. Project-wide CI recovery

The project owner verified the latest workflow results using:

```bash
gh run list --branch feature/task-4-kubernetes --limit 5
```

| Workflow | Run ID | Duration | Result |
|---|---|---|---|
| Task 1 — Terraform validation | 47491176335 | 36 seconds | PASS |
| Task 2 — Test, Scan, and Publish | 47491176710 | 1 minute 31 seconds | PASS |
| Task 3 — Deployment validation | 47491176285 | 34 seconds | PASS |

All three workflows returned successful results following the remediation commit.

## 9. Before-and-after comparison

| Component | Before remediation | After remediation |
|---|---|---|
| Go unit tests | PASS | PASS |
| PostgreSQL bootstrap unit tests | PASS | PASS |
| Application image build | PASS | PASS |
| Application image security scan | PASS | PASS |
| PostgreSQL bootstrap image build | PASS | PASS |
| PostgreSQL bootstrap security scan | FAIL | PASS |
| Overall Task 2 workflow | FAIL | PASS |
| Security gate | Enforced | Enforced |

## 10. Security and operational considerations

The remediation demonstrates the importance of shift-left security within a CI/CD pipeline.

Container images can contain vulnerable operating system dependencies even when application-level tests pass.

A successful historical security scan does not guarantee that future builds will remain compliant because vulnerability intelligence, base images and operating system package repositories evolve.

The existing Trivy security policy was retained throughout the investigation.

The Python base image remains referenced by a mutable tag. Digest pinning and broader image reproducibility improvements are separate considerations and were not introduced during this targeted remediation.

## 11. Evidence

### Successful PostgreSQL bootstrap security scan

![Successful PostgreSQL bootstrap security remediation](../../assets/bootstrap-openssl-security-remediation-pass.png)

### Project-wide CI recovery

![Successful Task 1, Task 2 and Task 3 CI workflows](../../assets/project-wide-ci-validation-pass.png)

### Git synchronization

Following the remediation push, the project owner executed:

```bash
git rev-list --left-right --count HEAD...@{upstream}
```

Observed result:

```text
0    0
```

This confirmed alignment between the local branch and its locally recorded upstream reference.

## 12. Outstanding limitations

- Local AMD64 execution remains unavailable under the existing ARM64 environment configuration.
- Exact installed OpenSSL package versions were not independently recorded.
- The successful CI security scan confirms compliance with the configured gate at scan time, not the absence of every possible vulnerability.
- The precise reason for the vulnerability findings appearing after an earlier successful workflow was not established.
- The actions/setup-python@v5 Node.js 20 deprecation warning remains a separate CI maintenance consideration.
- ECR publication and runtime deployment were not performed or validated during this pull request run.

These limitations do not invalidate the successful CI security remediation.

## 13. Lessons learned

1. Application tests and container security scans validate different aspects of software quality.
2. Operating system dependencies require ongoing security maintenance.
3. Targeted package upgrades can reduce the scope and regression risk of security remediation.
4. Container architecture must match the intended deployment environment.
5. Local environment limitations should be distinguished from application and image configuration defects.
6. Existing CI infrastructure can provide alternative validation when local architecture constraints prevent execution.
7. Security gates should not be weakened merely to obtain a successful pipeline.
8. Troubleshooting evidence should record failed attempts, corrective actions and successful validation.

## 14. Technical ownership and verification

The project owner independently executed the Git diagnostics, reviewed the Dockerfile changes, attempted the local AMD64 build, committed and pushed the remediation, and verified the successful GitHub Actions workflow and individual security scanning steps.

AI assistance was used to interpret diagnostic results, recommend the targeted package upgrade, identify the architecture compatibility limitation and structure this troubleshooting documentation.

The successful CI results were obtained through actual workflow execution rather than AI-generated or simulated test results.

## 15. Final assessment

The PostgreSQL bootstrap image security failure was successfully remediated through targeted operating system package upgrades.

The rebuilt image passed the existing Trivy security gate, and both Go and Python regression tests completed successfully.

All three project CI workflows returned successful results.

My technical validation is complete. Administrative closure requires committing and pushing this troubleshooting record and its associated screenshot evidence.