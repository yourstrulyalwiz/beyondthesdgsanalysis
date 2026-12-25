# Beyond the SDGs · Review record

Copy this file for each review. Use [the guide](README.md) for reference values and [the conversation](2026-12-24_to_25_conversation.md) to trace decisions. Mark checks **Pass**, **Discrepancy**, **Pending** or **Outside scope**. Leave a reason for any skipped check.

| Review detail | Entry |
|---|---|
| Reviewer and date | |
| Commit or archive reviewed | |
| Phases and questions covered | |
| Tools and versions used | |
| Recommended action before Phase 7 | |

## Evidence

| Check | Expected at release ec49289 | Observed | Status and evidence |
|---|---|---|---|
| Country coverage | 151 unique ISO3 codes, 111 matched, 19 cost-only, 21 spending-only | | |
| Spending and GDP | 132 with spending, 12 with peer growth, DPR Korea without GDP | | |
| Population | UN F01 baseline, six Belarus urban corrections, F14 sensitivity | | |
| Cost report | 131 raw rows, 130 reporting economies, 129 with GDP | | |
| Annualization | 5% real, 6 / 16 / 26 payments, no double annualization | | |
| 2030 Basic, lifecycle, middle spending | Net 196.743717, shortfalls 249.114077, offsets 52.370360 in billions of 2025 USD per year | | |
| Country examples | Kenya contributes to shortfalls, Peru to offsets | | |
| Components | Expansion + existing = urban + rural = capital + operating costs at the same cost basis | | |
| Python release checks | Successful exit and all [reference checks](../06_logs/release_checks.txt) | | |
| Stata rebuild | Six fresh phase logs and matching outputs. Native execution pending at handover | | |

## Finding to investigate

Repeat this table for each issue. Distinguish a calculation discrepancy from an assumption requiring a decision.

| Field | Detail |
|---|---|
| Category and priority | |
| Phase, file, worksheet or variable | |
| ISO3 or group, pathway, horizon, timing, cost basis and spending bound | |
| Command, formula or filters to reproduce | |
| Expected amount and unit | |
| Observed amount, difference and unit | |
| Evidence link and effect on conclusions | |
| Recommended change or decision | |
| Owner, next step and status | |

## Decision log

| Decision | Recommendation and reason | Owner and status |
|---|---|---|
| New-user O&M timing in urban Basic sanitation and hygiene | | |
| Rural maintenance in GH | | |
| Urban sewerage deduction in HN | | |
| Treatment of nine zero recurrent spending estimates | | |
| Peer estimates and the role of China in the sample | | |
| Net gap and positive country shortfalls in reporting | | |

**Review conclusion** · Record whether to proceed, proceed after specified checks, or hold for revisions. List any items that still require confirmation.
