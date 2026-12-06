# 007 — DNSSEC Verification and Trust Chain Troubleshooting

## 1. Investigation overview

- **Project:** cloud-Autoscaler-infra-onEks
- **Domain:** wisdomuntamed.top
- **Domain registrar:** Namecheap
- **Authoritative DNS provider:** Cloudflare
- **Scope:** DNS delegation, DNSSEC configuration, DNS transport and independent cryptographic validation.
- **Final status:** Public DNSSEC validation accepted; local DNS validation anomaly remains unresolved and non-blocking.

## 2. Background

Following the successful delegation of the project domain from Namecheap to Cloudflare, DNSSEC verification was performed to establish confidence in the domain's public DNS trust chain before proceeding with AWS ACM certificate provisioning.

DNSSEC is independent of AWS ACM and is not a prerequisite for requesting an ACM certificate. However, incorrect DNSSEC configuration can cause validating resolvers to reject DNS responses, potentially affecting certificate validation and application availability.

## 3. Problem identification

Local DNSSEC validation using `delv` returned a broken trust chain despite the successful publication of the domain's DS and nameserver records.

The reported errors included:

```text
validating ./DNSKEY: got insecure response;
parent indicates it should be secure

insecurity proof failed resolving './DNSKEY/IN'
```

The failure occurred at the DNS root validation level rather than exclusively at the project domain.

This required distinguishing between a domain-specific DNSSEC configuration problem and a broader DNS resolution or transport problem.

## 4. Initial hypotheses

The following potential causes were considered:

- Missing or incorrect DS records at the registrar.
- A mismatch between Cloudflare DNSSEC configuration and the parent-zone DS record.
- Incomplete or malformed DNS responses.
- Local DNS forwarding or transport interference.
- A broader DNSSEC validation environment problem.

These were treated as investigative hypotheses rather than confirmed root causes.

## 5. Diagnostic investigation

### 5.1 Public DS record verification

Command:

```bash
dig DS wisdomuntamed.top @1.1.1.1 +dnssec
```

The response returned `NOERROR` and contained the published DS record and its associated RRSIG.

The DS record contained the following values:

| Field | Value |
|---|---|
| Key tag | 2371 |
| Algorithm | 13 — ECDSAP256SHA256 |
| Digest type | 2 — SHA-256 |
| Digest | 024CC8494B6663C80A129B00E73AB1BC39311F6549714B0A9E7CBF34CA30532C |

The presence of the DS record eliminated the initial hypothesis that the domain's DS record was missing from public DNS.

However, the response did not contain the AD flag. Record retrieval alone was therefore not treated as proof of successful cryptographic validation.

### 5.2 Nameserver verification

Command:

```bash
dig NS wisdomuntamed.top @1.1.1.1 +dnssec
```

The response returned the expected Cloudflare nameservers:

```text
dayana.ns.cloudflare.com.
randall.ns.cloudflare.com.
```

The response also contained an RRSIG associated with the NS record set.

This established that the expected delegation records were publicly retrievable.

### 5.3 Local cryptographic validation

Command:

```bash
delv @1.1.1.1 wisdomuntamed.top NS
```

The validation failed with errors involving the root DNSKEY and subsequent DNSSEC trust-chain components.

Repeated validation produced the same failure.

At this stage, the local validation result did not establish whether the domain's DNSSEC configuration was incorrect.

### 5.4 Root DNSKEY retrieval over UDP

Command:

```bash
dig @1.1.1.1 . DNSKEY +dnssec
```

Observed results:

- Malformed DNS packet warning.
- 209 extra bytes reported.
- Response size of 512 bytes.
- Incomplete DNSKEY presentation despite an answer count of four.
- No truncation flag observed.

This established that the observed UDP response was malformed or incompletely presented.

The exact component responsible for the response anomaly was not identified.

### 5.5 Independent domain and resolver comparison

Command:

```bash
delv @8.8.8.8 cloudflare.com A
```

The validation of an unrelated domain using a different public resolver produced the same root DNSKEY validation failure.

This was significant because it demonstrated that the observed validation problem was not exclusive to wisdomuntamed.top.

A domain-specific DNSSEC configuration error was therefore insufficient to explain the broader failure.

### 5.6 Root DNSKEY retrieval over TCP

Command:

```bash
dig @1.1.1.1 . DNSKEY +dnssec +tcp +time=5 +tries=1
```

Observed results:

- Complete DNS response of 1,139 bytes.
- Three DNSKEY records.
- Associated RRSIG DNSKEY record.
- No malformed packet warning.

The TCP response demonstrated that the complete root DNSKEY record set could be retrieved through the tested TCP query.

| Observation | UDP | TCP |
|---|---|---|
| Response size | 512 bytes | 1,139 bytes |
| Malformed packet warning | Present | Absent |
| DNSKEY presentation | Incomplete | Complete |

This identified a meaningful difference between the observed UDP and TCP responses.

However, it did not independently establish the underlying root cause.

### 5.7 DNSSEC validation over TCP

Command:

```bash
delv @1.1.1.1 wisdomuntamed.top NS +tcp
```

The validation continued to fail at the root DNSKEY level.

Consequently, switching the diagnostic query to TCP was not considered a complete resolution of the local validation problem.

The investigation did not establish whether all internal validation queries followed the requested transport behaviour.

## 6. Registrar and DNS provider configuration verification

The DNSSEC configuration displayed in Cloudflare was manually compared with the DS configuration registered in Namecheap and the DS record retrieved from public DNS.

The following fields matched:

- Key tag: 2371.
- Algorithm: 13.
- Digest type: 2.
- SHA-256 digest.

No configuration mismatch was identified.

No DNSSEC key rotation, DS record replacement or nameserver modification was required.

## 7. Independent DNSViz validation

An independent DNSSEC analysis was performed using DNSViz.

The analysis displayed the cryptographic trust chain from the DNS root through the `.top` parent zone to wisdomuntamed.top.

The reviewed DNSViz summary reported:

| Validation category | Result |
|---|---|
| Secure RRsets | 4 |
| Secure DNSKEY/DS/NSEC records | 9 |
| Secure delegations | 2 |

The domain's DNSSEC key relationships and delegation were independently reported as secure.

### 7.1 Upstream responsiveness notice

DNSViz also reported an upstream UDP responsiveness error involving a `.top` nameserver at IPv6 address:

```text
2401:8d00:15::1
```

This notice was retained as part of the investigation.

The error did not invalidate the secure trust-chain results displayed in the reviewed analysis.

No causal relationship between this upstream notice and the local malformed UDP response was established.

### 7.2 Independent validation evidence

![DNSViz complete DNSSEC trust chain](../../assets/07-dnsviz-complete-trust-chain.png)

Analysis reference:

https://dnsviz.net/d/wisdomuntamed.top/dnssec/

## 8. Root cause assessment

The investigation established the following:

- The expected public nameserver delegation was present.
- The registrar, DNS provider and public DS record values matched.
- Local DNSSEC validation failed at the root DNSKEY level.
- An unrelated domain and different resolver exhibited the same validation failure.
- The observed UDP root DNSKEY response was malformed or incomplete.
- The tested TCP root DNSKEY response was complete.
- Local cryptographic validation continued to fail when TCP was requested.
- Independent DNSViz analysis reported a secure public DNSSEC trust chain.

The evidence supports investigating the local DNS resolution, transport or validation environment as the likely area of the remaining problem.

The precise responsible component was not isolated.

Potential explanations include DNS forwarding behaviour, response handling, network interception or local validation environment limitations. None was conclusively established.

The local anomaly must not be represented as a resolved root cause.

## 9. Resolution and acceptance decision

No changes were made to the existing Cloudflare or Namecheap DNSSEC configuration because the configuration comparison and independent validation did not establish a configuration defect.

The public DNSSEC trust chain was accepted for the current project milestone based on the independent DNSViz results and matching DS configuration.

The local DNS validation anomaly remains an open, non-blocking observation.

AWS ACM certificate issuance, certificate validation CNAME publication and HTTPS application availability remain separate activities requiring verification during controlled provisioning.

## 10. Evidence management

The complete DNSViz graph was retained in three locations:

- Original Linux filesystem.
- Persistent external project evidence directory.
- Selected repository evidence directory.

Repository evidence:

```text
task-4/assets/07-dnsviz-complete-trust-chain.png
```

SHA-256 checksum:

```text
0c12ef88e11dc9116e72b8f69d64b8f8c5dee2ae99e1f847a83d50985d244343
```

The project owner independently verified that all three copies produced identical SHA-256 checksums.

DNSKEY records, DS digests and RRSIG signatures are public DNSSEC information and do not expose the corresponding private signing keys.

## 11. Lessons learned

### DNS record retrieval is not cryptographic validation

A successful DNS response containing DNSSEC records does not automatically establish that the complete trust chain has been cryptographically validated.

### Investigate beyond the affected domain

Testing an unrelated domain through another resolver helped establish that the observed failure was not isolated to the project's DNS configuration.

### Compare transport behaviour

Comparing UDP and TCP responses revealed differences in response completeness that would have been missed by repeatedly executing the same validation command.

### Avoid unnecessary configuration changes

Changing correct DNSSEC configuration without evidence of a configuration defect could introduce a genuine availability problem.

### Independent verification improves diagnostic confidence

An independent validation platform provided evidence that was not dependent on the same local DNS validation environment.

### Distinguish acceptance from root cause resolution

The public DNSSEC configuration was accepted, but the underlying local networking or validation anomaly remains unresolved.

## 12. Validation ownership

The project owner executed the diagnostic commands, compared the registrar and DNS provider configuration, obtained independent DNSViz evidence and verified evidence file integrity.

AI assistance was used to interpret diagnostic results, develop investigative hypotheses, assess alternative explanations and organize the troubleshooting documentation.

No unexecuted diagnostic test is represented as a completed verification.

## 13. Final status

| Component | Status |
|---|---|
| Public DNS delegation | PASS |
| DS configuration correspondence | PASS |
| Independent DNSSEC validation | PASS |
| Evidence file integrity | PASS |
| Local DNSSEC validation | UNRESOLVED |
| Exact local root cause | NOT ESTABLISHED |
| AWS ACM certificate issuance | NOT EXECUTED |
| Project continuation | ACCEPTED |

**Conclusion:** Public DNSSEC verification is accepted for the current milestone. The remaining local DNS validation anomaly is documented and does not block continuation of the project-wide offline validation.