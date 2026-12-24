# Incident Postmortem — `<short title>`

| Field | Value |
|---|---|
| Incident ID | `INC-YYYY-NNN` |
| Date (UTC) | `YYYY-MM-DD` |
| Severity | `Sev-1 / Sev-2 / Sev-3 / Drill` |
| Status | `Draft / In review / Final` |
| Authors | `<names/roles>` |
| Reviewers | `<names/roles>` |
| Services affected | `api / worker / beat / postgres / redis / minio / elasticsearch / kibana / fluent-bit / ingress / ci` |
| Related plan steps / ADRs | `<e.g. 7.2, 7.3; ADR-0011>` |

---

## 1. Summary

_2–4 sentences: what happened, impact, how it was mitigated, current status._

## 2. Impact

- **User impact:** _e.g., redirects failing, 429s, slow responses, exports unavailable; affected endpoint/tenant scope._
- **Data impact:** _lost/duplicated clicks, rollups incorrect, exports missing, session invalidation; quantified where possible._
- **Duration:** `started_at → detected_at → mitigated_at → resolved_at` (UTC).
- **SLO/acceptance impact:** _e.g., NFR-3 latency, NFR-4 durability, handoff §18 criterion._

## 3. Detection

- How detected: _Kibana saved search/alert, smoke script, CI, user report, chaos drill._
- Time to detect (TTD): _minutes/seconds._
- Why earlier detection didn't happen / what monitoring gap existed.

## 4. Timeline (UTC)

| Time (UTC) | Event |
|---|---|
| `YYYY-MM-DD HH:MM:SS` | Deploy/change/trigger occurred |
| `YYYY-MM-DD HH:MM:SS` | First anomalous signal |
| `YYYY-MM-DD HH:MM:SS` | Detected / acknowledged |
| `YYYY-MM-DD HH:MM:SS` | Mitigation applied |
| `YYYY-MM-DD HH:MM:SS` | Service recovered (verified) |
| `YYYY-MM-DD HH:MM:SS` | Permanent fix deployed / incident closed |

## 5. Root cause & contributing factors

- **Trigger:** _the change/event that initiated failure._
- **Root cause(s):** _technical cause(s), supported by evidence (`request_id`, log links, commit SHA)._
- **Contributing factors:** _e.g., missing timeout, readiness gap, NetworkPolicy miss, capacity pressure, runbook gap, test gap._
- **What went well:** _detection, rollback speed, observability, communication._
- **What went poorly:** _delays, missing signals, manual steps._

## 6. Resolution & recovery

- **Mitigation:** _what restored service (rollback, restart, config change, failover)._
- **Permanent fix:** _PR/commit/ADR/step reference; tests added._
- **Recovery verification:** _commands/smoke evidence; data reconciliation if applicable._

## 7. MTTR & metrics

| Metric | Value | Calculation |
|---|---|---|
| Detected at | `HH:MM:SS` | |
| Mitigated at | `HH:MM:SS` | |
| **MTTR (detected → mitigated)** | `__ min` | `mitigated_at − detected_at` |
| Resolved at | `HH:MM:SS` | |
| Time to fix | `__ min` | `resolved_at − detected_at` |
| TTD | `__ min` | `detected_at − started_at` |

## 8. Evidence links

- Kibana saved search / ES query for `request_id`(s): _query + link_
- Relevant log excerpts (redacted; no secrets/tokens/raw IPs): _paths/snippets_
- Metrics/load-test/drill outputs: `docs/evidence/...`
- Deploy/commit/CI run: _link_
- `kubectl` events / describe output relevant excerpts.

## 9. Action items

| ID | Action | Type (prevent/detect/mitigate/docs/test) | Owner | Due (UTC) | Tracked in (step ID / ADR / issue) | Status |
|---|---|---|---|---|---|---|
| AI-1 | | | | | | Open |
| AI-2 | | | | | | Open |

> Every action item must have an owner and a tracked reference. Update the project `CHANGELOG.md` / `DECISIONS.md` / `EXECUTION_PLAN.md` when fixes land.

## 10. Lessons & runbook updates

- Did the runbook playbook match reality? What was changed in [`../RUNBOOK.md`](../RUNBOOK.md)?
- What new test/assertion/alert closes the gap (must not weaken assertions)?
- Index updated in [`README.md`](README.md)? `[ ] Yes`
