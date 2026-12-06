# Task 5 Monitoring Configuration

## Status and scope

Prometheus is the only monitoring component being prepared for the assessment.
Grafana and kube-state-metrics (KSM) are deferred; their image security findings
remain unresolved. No monitoring component is deployed or runtime-verified, and
full monitoring-stack deployment is not approved. These files are configuration
artifacts, not an installation.

Offline validation used Prometheus Community chart 31.0.2, whose appVersion and
default image are v3.16.0. The saved scan of v3.16.0 reported two fixable HIGH
findings (CVE-2026-78661) and zero CRITICAL findings, so it fails the unchanged
gate. The scanned v3.13.6 AMD64 child digest had zero HIGH/CRITICAL findings,
but its chart runtime compatibility and exact immutable index/digest mapping
remain unestablished. It is not selected. There is no Prometheus image approved
for deployment. See the [Prometheus preparation record](../docs/prometheus-assessment-preparation.md)
and [requirements traceability](../docs/requirements-traceability.md).

## Application interface and scrape target

Task 2 provides `http_server_requests_total{method,route,status}` and
`http_server_request_duration_seconds{method,route,status}`. The histogram is
in seconds with finite buckets from 0.005 through 10 seconds and `+Inf`.
`database_connection_failures_total{class}` uses bounded classes:
`authentication`, `tls`, `timeout`, and `connection`. The API serves `/metrics`
on a separate metrics listener.

Task 4 deploys the API in namespace `prod`; API Pods use label
`app.kubernetes.io/name=task-api` and expose named container port `metrics` on
TCP 9090. The Prometheus configuration discovers individual Running Pods,
filters by that label and port, scrapes `/metrics` every 30 seconds with a
10-second timeout, and relabels `namespace`, `pod`, and `node`. The target job
is `task-api`. It does not scrape through the load-balanced application
Service.

Task 4’s metrics Service is ClusterIP. Its NetworkPolicy allows the metrics
port only from Pods with `app.kubernetes.io/name=prometheus` in namespace
`monitoring`. This is static chart configuration; runtime NetworkPolicy behavior
has not been tested.

`prometheus/prometheus.yml` has only the Task API scrape job. The KSM job was
removed: KSM is deferred, and the previously rendered KSM chart exposed port
name `http` on 8080 while the former filter expected `http-metrics`.

Pod discovery needs scoped `get`, `list`, and `watch` access to core Pods in
`prod`. The validated chart values used `rbac.create: false`, so the chart does
not create the required Role/RoleBinding. Deployment packaging must add an
approved namespace-scoped policy. These discovery jobs do not need Secret
access. No live authorization or target discovery has been tested.

## Rules and alerts

The recording rules use Task API metrics only. They describe per-Pod request and
5xx rates, per-Pod failure percentage, service failure percentage, each Pod’s
contribution to service errors, separate p50/p95 latency quantiles, and target
up status. These are configured expressions, not observed runtime results.

Five API-metric alert rules remain. Their thresholds are provisional, not
approved SLOs. Alerts for Deployment availability, comparison of ready
replicas with scrapeable targets, container restarts, and KSM target health
were removed because they require KSM. Those signals are unavailable in this
stage. No Alertmanager or other notification route is configured; alert
delivery and runbook response have not been demonstrated.

The chart writes server configuration under `/etc/config`. Its chart template
injects `server.global` and configured scrape jobs into `prometheus.yml`.
Temporary validation values use one chart-generated `global` mapping, non-empty
`serverFiles.recording_rules.yml` and `serverFiles.alerting_rules.yml`, and
`rule_files` paths `/etc/config/recording_rules.yml` and
`/etc/config/alerting_rules.yml`. The earlier candidate render had duplicate
`global` keys, empty rule groups, and mismatched rule paths. The temporary
values file was not added to the repository, so deployment values/config
packaging remain incomplete.

Retention is configured as 24 hours plus a 768 MB TSDB size cap on a 1 GiB
`emptyDir`; persistent storage is disabled. Data is lost on Pod replacement.
Neither disk use under representative load nor actual retention behavior has
been verified.

## Deferred components and boundaries

The saved Grafana v13.3.2-distroless AMD64 scan reported 16 fixable HIGH
findings and zero CRITICAL findings. The OpenFGA finding is in the Grafana core
binary; a slim image alone would not remove it. The slim image also omits the
Prometheus datasource plugin and has not been scanned. The dashboard JSON is
not mounted at its configured provider path in the reviewed render. Grafana
configuration files are present, but this does not establish a working
dashboard.

The saved KSM v2.20.0 AMD64 scan reported 11 fixable HIGH findings and zero
CRITICAL findings. Upstream documents Kubernetes 1.36 compatibility, but this
does not clear the security gate or prove runtime behavior. Neither Grafana nor
KSM deployment is part of this assessment preparation stage.

Config-reloader is enabled in the offline Prometheus chart render, but its
requests and limits are unset. Set reviewed bounds and re-evaluate the proposed
400m CPU / 640 MiB total monitoring request envelope before any deployment.
Capacity against actual worker allocatable resources remains unknown.

## Validation limits

The chart’s Kubernetes constraint (`>=1.19.0-0`) includes 1.36; this is chart
eligibility only. Strict Helm lint, Kubernetes 1.36 rendering, YAML parsing,
rule-reference checks, and rendered configuration assertions were completed
offline using temporary files. `promtool` was unavailable, so Prometheus parser
and PromQL validation did not run. No AWS or Kubernetes operations were
performed. Scraping, authorization, alert delivery, dashboard loading,
resource/storage behavior, and incident detection remain unverified.

For the source requirements and acceptance status, see
[requirements traceability](../docs/requirements-traceability.md). Do not treat
this configuration as deployment approval.
