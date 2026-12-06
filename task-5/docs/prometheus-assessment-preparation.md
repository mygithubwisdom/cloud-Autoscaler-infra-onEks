# Prometheus Assessment Preparation

**Status:** Local preparation only. Prometheus deployment is not approved.

## Task 5.2.3 closeout

The accepted 5.2.3 work prepares Prometheus configuration only. It does not
select or qualify an image, deploy Prometheus, or complete the PRD observability
acceptance. Grafana and KSM remain deferred with unresolved image findings; full
monitoring-stack deployment is not approved. The requirement-by-requirement
status is in [requirements traceability](requirements-traceability.md).

Offline validation used Helm 4.3.1, chart 31.0.2, a temporary values file under
`/tmp/task5-monitoring-qualification/task-5.2.3/`, and Kubernetes version
1.36.0. Strict Helm lint and rendering passed. YAML parsing, non-empty rendered
rule ConfigMap checks, a single `global` block, expected rule paths, absence of
KSM targets/rules, and `git diff --check` passed. The render intentionally used
the chart’s v3.16.0 image as a configuration baseline; it fails the image gate.
`promtool` was unavailable, so Prometheus parser and PromQL checks were not run.
No AWS/Kubernetes operation or runtime check was performed.

## Scope decision

Prometheus is the only monitoring component being prepared for the assessment.
Grafana and kube-state-metrics (KSM) are deferred until after the assessment;
their security findings remain unresolved. Full monitoring-stack deployment is
not approved. This document records the Prometheus configuration and chart
qualification blockers. It does not authorize deployment.

## Findings carried forward from Task 5.2.2J

| Finding | Offline configuration impact | Live deployment impact |
|---|---|---|
| The Prometheus 31.0.2 chart renders v3.16.0, while the saved clean scan is for a v3.13.6 AMD64 child image. | No approved image selection can be represented. v3.13.6 has not been established as compatible with the chart runtime contract; the candidate index digest and exact mapping are also unresolved. | Deployment blocked: v3.16.0 has two fixable HIGH findings and fails the project gate. |
| The prior rendered Prometheus config had two `global` keys. | Invalid/ambiguous YAML shape; corrected in the temporary chart validation values by using chart `server.global` only. | Do not deploy until final values and rendered config are revalidated. |
| The prior rendered `rule_files` referenced `/etc/config/...`, but its rule groups were empty; repository `prometheus.yml` pointed to `/etc/prometheus/rules/...`. | Repository paths and chart ConfigMap paths disagreed, and chart render did not contain the Task 5 rules. | Alerting and recording behavior would be absent or fail to load. |
| KSM job selected port name `http-metrics`, while the rendered KSM chart port name was `http` on 8080. | KSM target would be dropped. | KSM is deferred, so the job is removed rather than leaving a dead target. |
| Prometheus chart had optional Alertmanager, KSM, node-exporter and pushgateway dependencies. | Candidate values disabled all four; default non-Prometheus scrape jobs were disabled. The Prometheus self-scrape job remains enabled. | Chart dependency flags and final render must remain as reviewed. No alert notification route is configured. |
| Prometheus used 24h time retention, 768MB size retention and a 1Gi `emptyDir`; persistent volume disabled. | Configuration can render offline; there is no parser or load/capacity proof from that alone. | Data is lost on Pod replacement; disk headroom and retention under load require runtime validation. |
| Config-reloader had no requests or limits. | Render lacks resource bounds. | Must set reviewed requests/limits before deployment and recheck the aggregate capacity target. |

The **offline configuration defects** addressed here are duplicate Prometheus
configuration keys, rule path/wiring inconsistency, and the unusable KSM scrape
target. The **deployment blockers** still include an unqualified secure image,
deployment chart values/RBAC packaging, resource capacity, alert delivery, and
all live Kubernetes behavior.

## Version and image decision

The existing chart artifact is Prometheus Community chart **31.0.2**, appVersion
**v3.16.0**. Its declared Kubernetes constraint is `>=1.19.0-0`, which includes
Kubernetes 1.36. This verifies chart eligibility only.

The chart render used `quay.io/prometheus/prometheus:v3.16.0`. The saved Trivy
report for that image recorded two fixable HIGH findings (CVE-2026-78661 in
`golang.org/x/net` v0.61.0, fixed in v0.62.0), zero unfixed HIGH and zero
CRITICAL findings. It fails the unchanged zero-fixable-HIGH/CRITICAL gate.

The saved scan for `ghcr.io/prometheus/prometheus:v3.13.6` used the AMD64 child
digest `sha256:52bcbb98f90564414aa77838e40483d745c10c4311a792dc5ad906d47f19fe5b`
and reported zero HIGH/CRITICAL vulnerabilities. This does **not** qualify the
image for chart 31.0.2: the evidence does not establish the exact registry index
digest or fully verify the image’s entrypoint, filesystem, user, mounts and
runtime compatibility with the chart. It is not selected in this preparation.

The chart exposes `server.image.repository`, `server.image.tag` and
`server.image.digest` override fields. An override field alone does not prove
the candidate image’s chart compatibility. No image override is committed or
approved here. Until a compatible exact digest is established and passes the
gate, there is no deployable Prometheus image selection.

## Configuration changes in this stage

- `monitoring/prometheus/prometheus.yml` now has only the Task API Pod scrape
  job. It uses Task 4's `prod` namespace, API Pod label, named `metrics` port
  9090, `/metrics` path and Pod/node relabels. Its rule paths use the chart's
  `/etc/config/` mount paths.
- The KSM scrape job was removed. KSM is deferred, and its previously rendered
  port name did not match the scrape relabel rule.
- `recording-rules.yml` is explicitly API-metrics-only and has no KSM dependency.
- KSM-dependent alerts (available replicas, available-versus-scrapeable
  replicas, restarts, and KSM target health) were removed. Such signals remain
  unavailable until KSM is separately approved and qualified.
- `monitoring/README.md` records the Prometheus-only assessment scope, deferred
  components, outstanding findings, and deployment limits.

The Prometheus chart values are not added to the repository in this stage. The
temporary offline values under `/tmp` used chart `server.global`, populated
`serverFiles.recording_rules.yml` and `serverFiles.alerting_rules.yml` from the
repository rule files, and pointed `serverFiles.prometheus.yml.rule_files` at
those ConfigMap filenames. The chart's optional subcharts were disabled and its
default non-Prometheus scrape jobs disabled. The chart self-scrape remained on.
This is a validation fixture, not a deployment values file.

## Validation and acceptance limits

Offline checks can confirm YAML structure, Helm lint/render output, ConfigMap
rule contents, the absence of a KSM target, the single chart-generated global
block, and retained 24h/size-capped ephemeral settings. They cannot confirm
Prometheus parser acceptance without `promtool`, live API authorization,
Pod discovery, scraping, rule firing, notifications, NetworkPolicy behavior,
storage under load, or application incident detection.

Before any deployment review, require:

1. A documented chart-compatible Prometheus image with verified exact AMD64
   digest and any needed image-index mapping; zero fixable HIGH/CRITICAL scan
   findings; source/provenance evidence reviewed separately.
2. A committed, reviewed chart values/config packaging plan and least-privilege
   Pod discovery Roles/RoleBindings. The chart's `rbac.create: false` render
   does not create these permissions.
3. Final strict Helm lint and Kubernetes 1.36 render showing only intended
   Prometheus resources, valid config with one `global`, non-empty rules, correct
   Task API scrape target, retention/storage arguments, and bounded reloader
   resources.
4. `promtool check config` and rule validation when the tool is available.
5. Owner approval of the image, resource budget, alert thresholds and alert
   notification path.
6. Runtime acceptance for RBAC, targets, rules, resource/disk behavior, alert
   delivery, and incident response. No such runtime work is authorized here.

Grafana's current image has 16 fixable HIGH findings; KSM's current image has 11
fixable HIGH findings. Those deferred findings are not exceptions and have not
been waived. Full monitoring-stack deployment remains unapproved.
