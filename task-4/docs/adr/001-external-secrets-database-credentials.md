# ADR-001 — External Secrets Operator for database credential delivery

**Date** 1 December 2026

**Status** Accepted architectural direction; implementation and runtime qualification pending

## Context

AWS Secrets Manager holds the restricted PostgreSQL application credential. The API consumes a password file and the migration identity remains separate. The owner ruled out CSI with ASCP following unresolved security and compatibility blockers. ESO v2.15.0 passed the image vulnerability gate for Linux amd64. Kubernetes 1.36 remains outside its documented upstream support.

## Decision

Run ESO v2.15.0 in a dedicated `eso-system` namespace. Scope application reconciliation and credential access to `prod`. Retain the fail-closed validating webhook and built-in certificate controller with project-owned replacement RBAC.

Use a namespaced SecretStore and explicit JWT authentication through dedicated `prod:task-api-secret-reader` IRSA. Grant the main controller a named TokenRequest permission for that reader only. Scope `GetSecretValue` to the exact application Secret ARN. ESO receives no RDS master credential access or AWS write permissions. Prevent ambient credential fallback through explicit authentication, absence of an ambient AWS role or static credentials, SDK IMDS disablement and verified metadata isolation.

Sync only the password property and mount it through a read-only native Secret volume at the existing `DB_PASSWORD_FILE` path. Preserve PostgreSQL TLS `verify-full`. Coordinate database password changes, AWS version promotion, synchronization, projection and application rolling restart.

Pin all three ESO workloads to the qualified Linux amd64 image manifest:

`ghcr.io/external-secrets/external-secrets@sha256:a5bd805b3679f624c87168f3d55245df5a2b44688b5c8c1d2fdbc3f321ab1924`

## Alternatives considered

- **ESO entirely in `prod`.** The scoped main controller could read the webhook TLS Secret and CA private key. Namespace separation addresses that exposure, subject to qualification.
- **Controller-only ESO.** Reduces certificate and availability dependencies, while removing fail-closed semantic admission and privileged template checks.
- **ESO with separate platform and application namespaces.** Selected to retain admission and isolate the TLS Secret without introducing another certificate platform.

## Technical rationale

The chart can bind a controller in the release namespace to a Role in the configured application namespace. The final render must confirm split-namespace bindings and deny main controller access to platform TLS material. Webhook validation provides early checks beyond the CRD schema. Exact-ARN IRSA and named TokenRequest limit credential retrieval to the intended reader and store.

## Positive consequences

The design preserves the Go application's password-file interface, scoped IAM, and verified database TLS. ESO synchronizes the selected property and retains native certificate renewal and admission validation.

## Negative consequences and accepted tradeoffs

Native synchronization adds a Kubernetes Secret copy and a staleness boundary. Fail-closed admission depends on webhook availability and trusted certificates. Certificate lifecycle, permissions and recovery require active verification. The architecture review accepts these design tradeoffs for further qualification. Runtime acceptance and the Kubernetes 1.36 support risk remain open.

## Security controls

- Require exact OIDC issuer, reader subject and `sts.amazonaws.com` audience. Restrict Store and reader ServiceAccount edits.
- Limit certificate-controller access to the named TLS Secret and required CA-management resources. Scope application Secret access to `prod`.
- Verify effective encryption at rest, direct and indirect Secret access, audit redaction, expected keys and consumers, ownership, and read-only file access as UID/GID `65532`.
- Keep the zero-fixable-HIGH/CRITICAL image gate. B.4 passed, with residual MEDIUM `CVE-2026-97054` and UNKNOWN `GO-2026-5932`.

## Implementation prerequisites

Approve and statically validate the final split-namespace render, immutable image references, exact IAM and Kubernetes RBAC, resource settings, Secret lifecycle, network boundaries and recovery ownership. Approve isolated runtime access separately.

## Runtime acceptance requirements

Run the [B.7 acceptance plan](../troubleshooting/005-eso-architecture-decision.md#deployment-sequence-and-acceptance). The revised matrix has 20 tests, 19 mandatory when applicable, 18 applicable mandatory tests for first installation, and one advisory test. REC-01D is retired. All tests remain **NOT EXECUTED**. This decision grants no deployment approval and establishes no Kubernetes 1.36 runtime compatibility.

## Recovery strategy

Use first-install containment and controlled cleanup before cutover. Restore trusted admission and the Helm-owned placeholder through the release owner when required. Restore a known-good qualified ESO configuration after qualification. A previous release is eligible only if independently qualified. For database rollback, restore matching PostgreSQL and AWS version state, verify synchronization and projection, and roll the application to prove fresh verified connections.

## Assessment and PRD alignment

The owner reviewed the original assessment and PRD with ChatGPT. Codex relied on the owner's account. The assessment's required outcomes are secure Secrets Manager integration, scoped IAM, secure credential injection and vulnerability scanning. It does not mandate CSI. The self-developed PRD is an adaptable engineering guide. Propose a separately approved DB-04 update to document ESO with scoped IRSA, native read-only password delivery, and coordinated rotation and rollback. This ADR leaves the original PRD unchanged.

## References

- [B.7 architecture report](../troubleshooting/005-eso-architecture-decision.md)
- [Initial ESO evaluation](../troubleshooting/004-external-secrets-operator-evaluation.md)
- [Historical CSI troubleshooting](../troubleshooting/003-hardened-csi-driver-compatibility.md)
- [ESO v2.15.0 release](https://github.com/external-secrets/external-secrets/releases/tag/v2.15.0)
- [ESO upstream support policy](https://external-secrets.io/latest/introduction/stability-support/)
