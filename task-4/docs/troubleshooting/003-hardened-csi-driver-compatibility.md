# 003 — Hardened CSI Driver compatibility

**Investigation date** 28–29 November 2026

**Milestone** 4.7.4.5

**Status** Blocked pending a maintainer-supported driver correction

## 1. Architecture and scope

PRD DB-04 uses AWS Secrets Manager, Secrets Store CSI Driver and the AWS Secrets and Configuration Provider (ASCP) with scoped IRSA on EKS Kubernetes 1.36. The bootstrap Job populates the restricted application secret under a separate identity. The API reads the password through the read-only CSI mount via `DB_PASSWORD_FILE`. Kubernetes Secret synchronization and CSI polling stay disabled. Rotation coordinates the PostgreSQL password change, Secrets Manager version promotion and a rolling API restart. The milestone applies the existing zero-fixable-HIGH/CRITICAL gate to the evaluated images. [Database secret contract](../database-secret-contract.md)

## 2. Upstream images and sidecar remediation

Trivy 0.76.2 evaluated Linux amd64 images on 28 November using the database updated at 01:04 UTC. The project author displayed the saved reports on 29 November. Counts represent package findings.

| Image | Fixable HIGH / CRITICAL | Unfixed HIGH / CRITICAL | Gate |
|---|---:|---:|---|
| Upstream CSI driver `v1.6.2` | 8 / 0 | 31 / 1 | Fail |
| Upstream CRD hook `v1.6.2` | 16 / 0 | 0 / 0 | Fail |
| Original registrar `v2.16.0` and liveness probe `v2.18.0`, each | 36 / 1 | 0 / 0 | Fail |
| Replacement registrar `v2.18.1` and liveness probe `v2.20.1`, each | 0 / 0 | 0 / 0 | Pass |
| ASCP `3.2.0` | 0 / 0 | 0 / 0 | Pass |

The driver has fixable APT, PAM, `libzstd1` and `golang.org/x/net` findings. Its unfixed CRITICAL finding is `CVE-2023-45853` in `zlib1g`. The hook findings are in the Go standard library, `x/net` and `x/text` bundled with `kubectl v1.34.11`, outside the supported skew for Kubernetes 1.36. Both original sidecars reported fixable CRITICAL `CVE-2026-33186` in gRPC. The approved replacements are pinned by Linux amd64 digest. [Upstream security gate screenshot](../../assets/troubleshooting/01-csi-upstream-image-security-gate.png) · [Driver Helm values](../../helm-values/secrets-store-csi-driver.yaml) · [Kubernetes version skew policy](https://v1-36.docs.kubernetes.io/releases/version-skew-policy/#kubectl)

## 3. Registry authentication and image identity

The saved HTTP/2 401 response advertises the Bearer token endpoint and pull scope. The anonymous token request also returned 401. The project author manually authenticated to `dhi.io` for image retrieval and later to Docker Hub for Scout attestation access. [Registry authentication screenshot](../../assets/troubleshooting/02-dhi-registry-authentication-challenge.png)

The driver image indexes advertised Linux amd64 and arm64. The amd64 child digests below identify the inspected artifacts. The manifest screenshot shows an excerpt of the saved index output. [Manifest inspection screenshot](../../assets/troubleshooting/03-dhi-image-manifest-inspection.png)

| DHI repository and tag | Index digest | Linux amd64 manifest digest |
|---|---|---|
| `dhi.io/secrets-store-csi-driver:1.6.2-debian13` | `sha256:f10e0f20eb94ac7adcc268ba2997e4b129bff05b78c9eea56fd7d5ee0322efde` | `sha256:c5568479a15a9d72025bda6b508aa8dac922fd739b3305a6da18f12922d83eeb` |
| `dhi.io/secrets-store-csi-driver:1.6.2-alpine3.23` | `sha256:7de69ce57f38e7bbedd212c64110bc90405d59cb9198881d984a638855085d27` | `sha256:ee2d445b54f99acec64e3a5c7f650da51cb4de7bcf7a753900ff3c4cec976089` |
| `dhi.io/secrets-store-csi-driver-crds:1.6.2-debian13` | `sha256:254013f28af80a1ea366c64e1ff4c659d16651ec65bfc6750ee176fcdfee7f4f` | `sha256:95d400fe34f30d9dd8b62d2fc6690d2e6a6bdebd2115f33b573e12465ef3708f` |

## 4. Static filesystem findings

Both hardened driver images default to UID `65532`, start `/usr/bin/secrets-store-csi` and lack `mount` and `umount`. The Alpine filesystem also lacks a BusyBox binary and corresponding applet links. Its Go build metadata identifies `k8s.io/mount-utils v0.37.1`.

The upstream node server creates a `tmpfs` mount before calling the secrets provider and unmounts it during cleanup. The upstream image installs mount tooling, and mount-utils invokes external Linux executables. The Helm chart supplies a privileged container and bidirectional mount propagation. The image still needs the commands on its filesystem. [Upstream Dockerfile](https://github.com/kubernetes-sigs/secrets-store-csi-driver/blob/v1.6.2/docker/Dockerfile) · [Node server](https://github.com/kubernetes-sigs/secrets-store-csi-driver/blob/v1.6.2/pkg/secrets-store/nodeserver.go) · [Mount-utils](https://github.com/kubernetes/mount-utils/blob/v0.37.1/mount_linux.go)

The project author inspected these saved inventories. The Debian screenshot is a visible excerpt of a longer inventory, and the Alpine filter returned only the driver executable. No candidate container was run. [Debian inventory screenshot](../../assets/troubleshooting/04-dhi-debian-filesystem-inventory.png) · [Alpine inspection screenshot](../../assets/troubleshooting/05-dhi-alpine-filesystem-inspection.png)

```bash
cat /tmp/task4-vendor/driver-executables.txt
grep -E '(^|/)(secrets-store-csi|mount|umount|busybox([.][^/]*)?)([[:space:]]|$)' /tmp/task4-vendor/alpine/filesystem.txt
```

## 5. Hardened image scans

Both DHI Debian images passed the Linux amd64 gate with zero fixable or unfixed HIGH/CRITICAL findings. The image reports identified Debian 13.8 packages and no language-specific files. A separate Trivy scan of the extracted `secrets-store-csi` and `kubectl` executables detected both as Go binaries and reported zero HIGH/CRITICAL findings. The Alpine review stopped at the functional check, so no Alpine scan result exists. [DHI security gate screenshot](../../assets/troubleshooting/06-dhi-image-security-gate.png)

## 6. Signed attestations

Scout verified SLSA v1 provenance, CycloneDX 1.6, SPDX and Scout SBOM attestations for the DHI Debian driver and hook against Docker's published DHI signing key. It verified bundled Rekor evidence offline. The signed in-toto subjects match the Linux amd64 manifest digests in section 3. The distinct digests below identify the signed SLSA attestation manifests. The screenshot shows the driver verification excerpt. Both sets of attestations were checked in the saved logs. Standalone image signatures and Alpine attestations were outside that verification. [Signed provenance screenshot](../../assets/troubleshooting/07-dhi-signed-provenance-verification.png)

| SLSA v1 attestation | Attestation manifest digest |
|---|---|
| DHI Debian driver | `sha256:259201485fd7cd27792ef0ae5c21070eaae4f5fdec1f146bc64b59d3385741dd` |
| DHI Debian CRD hook | `sha256:6358e6a25b80159a42a41e0ea8e04c8c46eaa1302534e56f81649d8a031af45c` |

## 7. Vendor escalation and decision

The project author manually submitted Docker Hardened Images catalog issue **#756**. The 29 November capture shows Backlog with `bug` and `needs-triage` labels. It records the issue at capture time. The report requests a maintainer-supported image with mount tooling and documented runtime privileges. [Vendor issue #756](https://github.com/docker-hardened-images/catalog/issues/756) · [Vendor issue screenshot](../../assets/troubleshooting/08-dhi-vendor-bug-report.png)

The upstream driver fails the gate. Both evaluated hardened driver variants were rejected for missing tooling. Direct AWS SDK retrieval was rejected as a DB-04 change. Prefer a maintainer-published driver correction. The DHI CRD hook remains an independent, unapproved candidate. It contains `kubectl v1.36.7` and both CRDs match the pinned upstream chart by SHA-256. Track the upstream hook update separately. [Upstream hook PR #2049](https://github.com/kubernetes-sigs/secrets-store-csi-driver/pull/2049)

## 8. Evidence and remaining acceptance checks

Codex assisted with the original scans, filesystem extraction, manifest verification and attestation checks. The project author subsequently inspected saved results, captured the eight screenshots and submitted the vendor issue. Local evidence includes `/tmp/task4-scans/` for upstream reports, `/tmp/task4-remediation/` for replacement sidecars, and `/tmp/task4-vendor/` for manifests, inventories, gate logs, `go-binaries.scan.json` and Scout logs. The screenshots are excerpts. Raw logs and archives remain local.

These read-only commands display saved diagnostic evidence.

```bash
grep -iE '^(HTTP/|www-authenticate:)' /tmp/task4-vendor/secrets-store-csi-driver.headers
jq '.manifests[] | {digest, platform}' /tmp/task4-vendor/secrets-store-csi-driver.index.json /tmp/task4-vendor/alpine/index.json
cat /tmp/task4-vendor/secrets-store-csi-driver.gate.log /tmp/task4-vendor/secrets-store-csi-driver-crds.gate.log
grep -hE 'cosign verify|Existence of the claims|signatures were verified' /tmp/task4-vendor/*.slsa.scout-verify.txt
```

A corrected Linux amd64 driver needs compatible mount tooling, a documented runtime identity, passing vulnerability results and verified attestations. Deferred EKS 1.36 checks cover kubelet registration, socket and host-path permissions, tmpfs mount and unmount, and a fresh AWS provider `3.2.0` mount with direct IRSA. Check that UID `65532` can read the `0444` password and cannot read the root-owned `0400` parent JSON, without printing either file. A separately approved hook replacement would need CRD apply and the upgrade keep-annotation patch verified. Live compatibility and a maintainer correction are pending.
