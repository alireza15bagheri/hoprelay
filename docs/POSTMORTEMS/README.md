# Postmortems

**Purpose:** Blameless incident reviews for HopRelay (repo `hoprelay`), with explicit MTTR tracking and follow-up actions tied to the execution plan or ADR-backed new steps.

**Template:** [`0000-template.md`](0000-template.md)
**Related:** [`../RUNBOOK.md`](../RUNBOOK.md) · [`../EXECUTION_PLAN.md`](../EXECUTION_PLAN.md) · [`../evidence/`](../evidence/README.md)

---

## When to write a postmortem

Create a postmortem for any of:
- Sev-1 or Sev-2 incident (customer-visible outage, data loss/corruption, sustained error-budget burn).
- Any confirmed data loss or duplicate/missing click analytics affecting reported counts.
- Security incident or secret leakage.
- Failed chaos/failure-injection drill that revealed a gap in documented behavior (e.g., 502s during pod kill, lost clicks after acknowledged redirect, Beat duplication).
- Any incident where detection or recovery took longer than the runbook expectation.

## Process (blameless)

1. Open a postmortem document from the template within 2 business days of mitigation; name files `YYYY-MM-DD-<short-slug>.md`.
2. Fill the timeline in **UTC** using logs (Kibana `request_id` queries), alerts, kubectl events, and Git/CI history.
3. Distinguish **trigger**, **root cause(s)**, and **contributing factors**; avoid blaming individuals.
4. Record **MTTR** (and MTTD) with timestamps: detection → mitigation → resolution.
5. Create action items with owner, due date, and either an existing `EXECUTION_PLAN` step ID or a new ADR/step reference. No action item without an owner.
6. Review in team sync; track action items to completion; update runbook/tests/ADRs in the same change as fixes.
7. Add a row to the index below; link evidence without secrets/tokens/raw client IPs.

## Metrics definitions

| Metric | Definition |
|---|---|
| **TTD (time to detect)** | `detected_at − started_at` (or first anomalous log/request time) |
| **TTM (time to mitigate)** | `mitigated_at − detected_at` (service restored / degraded mode acceptable) |
| **MTTR** | `mitigated_at − detected_at` — time from detection to mitigation/recovery. Record both mitigation and full resolution; use mitigation for MTTR unless stated otherwise. |
| **TTF (time to fix)** | `resolved_at − detected_at` (permanent fix deployed) |

## Index

| Date (UTC) | Incident | Severity | Status | MTTR | Document |
|---|---|---|---|---|---|
| — | _No incidents recorded yet (pre-implementation planning baseline)._ | — | — | — | — |

> Update this table whenever a postmortem (including drill-derived incidents from step `7.3`/`7.2`) is added.
