# Task 5 — Observability and Incident Response

## Current status

Task 5 is **in preparation only**. Prometheus configuration is the only
monitoring component being prepared for the assessment. No Task 5 monitoring
component has been deployed or runtime-verified. Full monitoring-stack
deployment is not approved.

Grafana and kube-state-metrics (KSM) are deferred until after the assessment;
their current image security findings remain unresolved. The chart’s Prometheus
v3.16.0 image fails the project gate, and the scanned v3.13.6 candidate has not
been qualified for the chart. There is no approved Prometheus image selection.
See the [Prometheus preparation record](docs/prometheus-assessment-preparation.md)
and [requirements traceability](docs/requirements-traceability.md).

## Requirements source and scope

The authoritative project baseline is `AWS_DevOps_Platform_PRD.docx`, especially
Section 9, **Observability reliability and acceptance**, and Section 10,
**Build sequence cost and definition of done**. The supplied assessment brief
also requires CloudWatch plus Prometheus/Grafana or an equivalent, actionable
observability for one simulated incident, a postmortem, evidence, cost awareness,
and teardown instructions; observability and incident response carry 15 marks.
The traceability document separates those source requirements from current
evidence and owner-approved enhancements.

This is a skills assessment and portfolio platform, not a production service or
SLA. Do not report a requirement as passed without the corresponding recorded
evidence.

## Task ownership and interfaces

Task 5 owns files under `task-5/`: monitoring configuration, Task 5-specific
infrastructure, incident exercises and reports, scripts, evidence, and this
documentation. Earlier task resources remain owned by their existing tasks.
Required integration changes to Tasks 1–4 must be separately reviewed and must
not be silently made by Task 5.

- **Task 1** provides EKS, network, RDS, ALB, IAM and related outputs. Existing
  CloudWatch configuration includes EKS control-plane and SSM session logs and
  RDS PostgreSQL/upgrade log exports; this does not establish application log
  shipping or Task 5 alerting.
- **Task 2** provides the Go API, health/readiness and metrics endpoints,
  structured JSON stdout logs, and classified database-failure metrics.
- **Task 3** provides EKS connection, deployment, health-check, and supervised
  release recovery procedures.
- **Task 4** provides the API Helm workload, ESO database credential delivery,
  ALB/Ingress, HPA, Cluster Autoscaler, and database bootstrap.

Task 5 consumes these interfaces rather than duplicating ownership. Confirm
current interfaces before relying on them.

## Current monitoring boundary

The Task 5 Prometheus files describe Pod discovery for the Task API in `prod`,
per-Pod request/error/latency recording rules, and provisional alert rules. The
offline chart validation used Prometheus Community chart 31.0.2 with a temporary
values file. It does not create a deployment values file, RBAC, or AWS resources.
The Prometheus image is not qualified, Prometheus is not running, and no alert
notification route is configured. Runtime scrape, rule, storage, and alert
behavior therefore remain unverified.

Grafana datasource and dashboard files are present as configuration artifacts,
but Grafana is deferred. KSM is also deferred; readiness/restart and other
KSM-dependent signals are absent from the Prometheus-only rule set. Neither
component is a prerequisite for the current Prometheus-only preparation stage,
but the PRD dashboard and workload-state acceptance requirements remain
outstanding.

The current technical details and limitations are in
[monitoring/README.md](monitoring/README.md). The source’s exact
**20% / 70% / 10%** incident-study meanings have not been verified from the
original KCD Nigeria 2026 slide deck. Do not infer or present those percentages
as project thresholds or acceptance criteria.

## Approved enhancements and future work

Owner-approved design enhancements include seven-day CloudWatch application-log
retention; disproportionate per-replica failure/contribution detection beyond
basic per-Pod rates; database authentication, TLS, and fresh-connection
monitoring; ESO secret/certificate trust lifecycle monitoring; ACM certificate
lifecycle monitoring; a silent-replica incident exercise; and sanitized
evidence capture before teardown. These remain proposed future work unless the
traceability record identifies specific implementation evidence.

Future architecture may correlate per-Pod Prometheus telemetry with CloudWatch
application/AWS metrics and ALB signals. Aggregate ALB signals can show service
impact while hiding an unhealthy replica. This is a project design direction,
not a claim about the unreadable percentage breakdown in the incident-study
source.

## Cost, security, evidence, and state

- Keep metrics and dashboards private. Use scoped IAM and Kubernetes RBAC; do
  not put credentials, tokens, or secret values in Git, logs, dashboards, or
  evidence.
- Resource requests, limits, and ephemeral storage need capacity validation
  against the actual worker allocatable capacity. Current Prometheus
  config-reloader requests/limits are unset.
- CloudWatch ingestion/retention, alarms, dashboards, NAT traffic, storage, and
  running workloads need an approved estimate. No Task 5 cost estimate is
  evidenced here.
- Store sanitized Task 5 evidence under `task-5/evidence/` when that directory
  is approved and created. Do not claim evidence exists before it is captured.
- The proposed isolated state key is
  `task5-assessment/dev/terraform.tfstate`; this is not approved or initialized.
  Backend ownership, environment, and access require owner confirmation.
- Teardown and retained logs, backups, snapshots, state, and other billable
  resources require a recorded review after the runtime exercise.

## Remaining gates

1. Qualify an exact Prometheus image and digest against chart 31.0.2 and the
   unchanged vulnerability gate; approve the image before deployment.
2. Provide and validate chart values, Pod-discovery RBAC, config/rule packaging,
   config-reloader resource bounds, and the monitoring capacity budget.
3. Implement approved CloudWatch application log delivery/retention and a
   verified alert destination, with actionable runbooks.
4. Plan and safely execute the required incident and bad-release demonstrations;
   record detection, recovery, data checks, timings, and postmortem.
5. Capture sanitized acceptance evidence, measured cost, and teardown results.
6. Revisit Grafana and KSM only after their image findings are resolved and
   owner review permits further qualification.

No AWS/Kubernetes deployment or runtime acceptance is represented by this
documentation.
