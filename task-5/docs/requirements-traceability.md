# Task 5 Requirements Traceability

## Sources and status key

The authoritative source is `AWS_DevOps_Platform_PRD.docx`, primarily Section 9
(**Observability reliability and acceptance**) and Section 10 (**Build sequence
cost and definition of done**). The supplied assessment brief also requires
CloudWatch plus Prometheus/Grafana or an equivalent, observable incident
response, a postmortem, and evidence. This record does not replace either
source.

Statuses describe the evidence currently present in the repository, not a
planned outcome:

- **Satisfied:** the requirement has evidence meeting its stated scope.
- **Partially satisfied:** some implementation exists, but required behavior or
  evidence is incomplete.
- **Missing:** no implementation/evidence for the stated requirement was found.
- **Pending runtime verification:** configuration exists, but required runtime
  behavior has not been demonstrated.
- **Deferred by owner:** explicitly delayed; the requirement remains open unless
  the source allows substitution or the owner formally accepts an amendment.

## PRD Section 9 — observability and reliability

| PRD requirement | Current evidence | Status |
|---|---|---|
| Capture AWS infrastructure and application logs in CloudWatch with explicit retention. | Task 1 configures an EKS control-plane log group and SSM session log group with 30-day retention; RDS PostgreSQL/upgrade exports are enabled. Task 2 configures structured JSON logs to stdout. No application-log shipping or application log-group retention was found in Task 5. Existing infrastructure logs do not prove that application logs reach CloudWatch. | **Partially satisfied** for platform logging; **missing** for application logs. |
| Use private Prometheus and Grafana for request rate, error rate, p50/p95 latency, ready replicas, restarts, saturation, and database connection/resource metrics. | Task 2 source contains request metrics, duration histogram, and classified database connection failures. Task 5 Prometheus scrape/rule files describe per-Pod request/error rates and p50/p95. Prometheus has no approved image or live deployment. Grafana is owner-deferred, its image has unresolved findings, and its dashboard is not mounted in the reviewed render. KSM is owner-deferred, so ready replica/restart data is not available in the Prometheus-only rules. Saturation and database connection-pressure dashboards/alerts are not demonstrated. | **Partially satisfied; runtime pending.** Dashboard and KSM portions are **deferred**. |
| Keep Grafana and metrics endpoints private or access-controlled. | Task 4 defines a ClusterIP metrics Service and a NetworkPolicy allowing the metrics port only from Prometheus-labeled Pods in namespace `monitoring`. Grafana has no approved deployment. | **Pending runtime verification.** Static Task 4 configuration exists; enforcement and access are untested. |
| Use Alertmanager or CloudWatch alarm routing to a verified destination. | Task 5 contains five provisional Prometheus alert rules. No Alertmanager or other notification route, verified destination, or received-notification evidence is configured. | **Missing.** |
| Link every alert to a diagnostic runbook. | Alert descriptions contain short diagnostic hints. A complete Task 5 runbook and verified notification links are not present. | **Partially satisfied.** |
| At the proposed steady state (10 requests/second for 10 minutes), achieve at least 99% valid-request success, p95 below 500 ms, and at least two API replicas ready. | The PRD labels these proposed lab targets, not an SLA. No Task 5 load-test result or live measurement evidence exists. | **Pending runtime verification.** |
| Validate suggested alarms: elevated 5xx ratio for five minutes with a minimum traffic threshold; no ready API replicas for one minute; sustained latency breach; repeated restarts; and high RDS connection pressure. | Rules cover API target loss, 5xx ratios/concentration, and p95 with provisional thresholds. No ready-replica, restart, or RDS connection-pressure alert is active; KSM-dependent rules were removed while KSM is deferred. No delivery testing exists. | **Partially satisfied.** |
| Simulate a scoped, reversible application-to-database connectivity fault; observe readiness/errors/alerts; investigate; restore connectivity; verify CRUD/data integrity. Use an automatic restoration deadline; proposed targets are detection within 5 minutes and recovery within 10 minutes. | No Task 5 incident-lab manifests, fault/restoration script, incident report, timed exercise, or recovery evidence exists. | **Missing.** |
| Separately demonstrate a deliberately bad image/deployment being detected and rolled back. | Earlier task deployment/recovery mechanisms exist, but no Task 5 deliberate bad-release exercise and no runtime detection/rollback evidence were found. | **Partially satisfied; demonstration pending.** |
| Produce postmortem with impact, timeline, root cause, detection gaps, recovery, and prevention. | No Task 5 incident report or postmortem exists. | **Missing.** |

## PRD Section 9 — acceptance evidence

| Acceptance evidence | Current evidence | Status |
|---|---|---|
| Clean-account reproduction: commands, permissions, versions, successful apply/deployment. | Earlier-task runbooks and infrastructure documentation exist. Task 5 has no deployed monitoring stack or complete clean-account Task 5 run. | **Pending runtime verification.** |
| Pull-request quality gates and deliberate failing check/scan evidence. | Existing project CI workflows and earlier-task evidence exist. No Task 5-specific monitoring CI validation or failing-check evidence was identified. | **Partially satisfied.** |
| Approved release automation: immutable image, healthy deployment, CI/release links. | Earlier tasks contain a supervised deployment workflow. Task 5 does not deploy or record a monitoring release; no runtime health evidence is present. | **Partially satisfied; Task 5 runtime pending.** |
| HTTPS, `/health`, CRUD, and private RDS/network evidence. | Implementations and earlier-task documentation exist, but this Task 5 review contains no fresh runtime evidence for these acceptance checks. | **Pending runtime verification.** |
| Scaling and rollout evidence with readiness and successful rolling release. | HPA and deployment configurations exist in Task 4. No Task 5 load/scale/rollout result is recorded here. | **Pending runtime verification.** |
| Bad-release recovery to a known previous digest. | Recovery mechanisms are documented in earlier tasks; the separate deliberate failure demonstration and result are absent. | **Partially satisfied; runtime demonstration pending.** |
| Security isolation: denied unauthorized access, permitted flows, no exposed secret evidence. | Scoped designs/configuration exist across earlier tasks. No Task 5 live denial/permitted-flow test or observability evidence review is recorded here. | **Pending runtime verification.** |
| Incident observability: timestamped metrics, logs, alert delivery, investigation notes, postmortem. | Metrics and alert configuration files exist, but Prometheus is not running, application CloudWatch delivery and alert routing are absent, and no incident evidence exists. | **Missing / pending implementation and runtime.** |
| Backup restore to a separate RDS instance with restored synthetic data and measured recovery/lost-data window. | RDS backup configuration exists in Task 1. No Task 5 restore exercise or measured result was found. | **Missing.** |
| Cleanup evidence: deleted billable resources and documented retained items. | Earlier teardown/recovery documentation exists; no Task 5 deployment, cleanup run, or post-monitoring resource inventory exists. | **Pending runtime verification.** |

## PRD Section 10 — completion and cost

Section 10 says the definition of done is that all compulsory assessment
acceptance tests pass and the repository includes evidence for architecture,
CI, demo, cost, security, incident response, and cleanup. Task 5 has not met
that definition: no monitoring runtime, incident demonstration, Task 5 evidence
set, measured cost report, or teardown result is recorded.

The PRD requires a Region-specific estimate covering runtime hours, EKS, nodes,
RDS, NAT, load balancer, storage, logs, metrics, backups, secrets, and data
transfer. Task 5 has no completed estimate. The 400m CPU / 640 MiB monitoring
request envelope remains a proposal; the reviewed Prometheus config-reloader
has no requests/limits, and allocatable capacity has not been measured.

The PRD schedule phases are planning guidance, not proof that a phase has passed.
Do not describe the observability phase as complete based on configuration
files alone.

## Owner-approved deferrals and enhancements

These decisions are separate from the original source requirements:

| Decision or enhancement | Current status |
|---|---|
| Prepare Prometheus only for this assessment; defer Grafana and KSM until afterward. | **Owner-approved deferral.** Their deployment is not a prerequisite for this preparation stage, but dashboard/workload-state acceptance remains open. Their current image findings remain unresolved. |
| Prometheus image qualification. | **Unresolved.** Chart 31.0.2 renders v3.16.0, whose saved scan has two fixable HIGH findings. The v3.13.6 AMD64 child scan is clean, but chart/image compatibility and exact index mapping are not established; it is not selected. |
| Seven-day CloudWatch application-log retention. | **Approved future enhancement; not implemented.** Existing Task 1 EKS/SSM log retention is 30 days and is not application-log delivery. |
| Per-replica error/contribution detection and database authentication/TLS/fresh-connection monitoring. | Per-Pod request/error/latency rules and database failure-class metrics are present as code/configuration. They are not running; no fresh-connection alert or runtime test is evidenced. |
| ESO secret freshness, webhook trust/certificate lifecycle, and ACM certificate lifecycle monitoring. | **Approved future enhancements; not implemented/evidenced in Task 5.** |
| Silent/unhealthy replica incident exercise inspired by “One Node Was Lying.” | **Approved future exercise; not performed.** The source’s 20%/70%/10% meanings remain unreadable/unverified. Do not reinterpret them as thresholds. |
| Sanitized evidence export before teardown. | **Approved future practice; not performed.** No Task 5 evidence directory or teardown evidence exists. |

## Repository evidence references

- Task 2 instrumentation and JSON logging: [`main.go`](../../task-2-cicd/cmd/api/main.go), [`httpapi/metrics.go`](../../task-2-cicd/internal/httpapi/metrics.go), [`httpapi/middleware.go`](../../task-2-cicd/internal/httpapi/middleware.go), and [`database/metrics.go`](../../task-2-cicd/internal/database/metrics.go). These files are present in the working tree; their presence is not runtime evidence.
- Task 1 EKS log group and retention: [`eks.tf`](../../task-1/infra/eks.tf). SSM log group retention: [`ssm.tf`](../../task-1/infra/ssm.tf). RDS log exports: [`rds_database.tf`](../../task-1/infra/rds_database.tf).
- Task 4 metrics Service and NetworkPolicy: [`service.yaml`](../../task-4/charts/task-api/templates/service.yaml) and [`networkpolicy.yaml`](../../task-4/charts/task-api/templates/networkpolicy.yaml).
- Prometheus scrape/rules and limits: [`prometheus.yml`](../monitoring/prometheus/prometheus.yml), [`recording-rules.yml`](../monitoring/prometheus/recording-rules.yml), [`alerting-rules.yml`](../monitoring/prometheus/alerting-rules.yml), and [assessment preparation](prometheus-assessment-preparation.md).

## Improvements and future work — not current implementation

Potential improvements include completing chart-compatible image qualification;
adding narrowly scoped discovery RBAC and reloader resource bounds; implementing
CloudWatch application-log delivery, approved retention, alarm routing and
runbooks; later qualifying Grafana/KSM; and adding incident, backup-restore,
evidence, and teardown exercises. These are proposed work items and must not be
described as implemented or accepted until evidence is added and reviewed.

## Incident-study source limitation

The KCD Nigeria 2026 “One Node Was Lying” source is retained as the authoritative
incident-study material. The exact meanings and signal mapping for
**20% / 70% / 10%** remain unverified. These figures are not established Task 5
acceptance thresholds and must not be assigned meanings or used to set alert
thresholds.
