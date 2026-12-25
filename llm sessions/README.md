# Reviewing the Beyond the SDGs pipeline

**Review target** · [Phases 1–6, commit `ec49289`](https://github.com/yourstrulyalwiz/beyondthesdgsanalysis/tree/ec49289990029940784a2819dbf7fd0c71f15d24) · 25 December 2026

Can another analyst reproduce the annual water supply and sanitation (WSS) spending gap and explain which economies and costs it covers? Start with one result. Then trace the decisions that affect it.

| If you are reviewing… | Start here | What to return |
|---|---|---|
| Results or policy conclusions | [Brief 06](../05_documentation/Brief_06_Spending_Gaps.pdf) and the [worked example](#check-one-headline-result) | Which measure answers the policy question, and any concern about coverage |
| Methods and assumptions | [Six phases](#trace-the-six-phases), [project conversation](2026-12-24_to_25_conversation.md) and [technical notes](../PROJECT.md) | Specific assumptions to retain, revise or test |
| Code and data | [Run the checks](#run-the-checks) and [release record](../06_logs/release_checks.txt) | Versions, test results and the first discrepancy, if any |

Use a copy of the [review template](review_template.md). The conversation is a partial record of how decisions evolved. For the implemented calculations, follow the do-files and the underlying data at the linked commit.

## Check one headline result

You can complete this check in a spreadsheet. Use the [fixed project ZIP](https://github.com/yourstrulyalwiz/beyondthesdgsanalysis/archive/ec49289990029940784a2819dbf7fd0c71f15d24.zip) or open the linked CSVs. The example uses Basic services over **2025–2030**, equal timing for new-user operating costs, lifecycle requirements and middle spending. All amounts below are annual equivalents in constant 2025 US dollars.

1. Open [06_gap_summary.csv](../04_outputs/06_gap_summary.csv). Filter `group=matched`, `horizon=2030`, `timing=eq`, `pathway=basic`, `basis=lc` and `spending=middle`. Exactly one row should remain.
2. Check the sample. Open [06_country_review.csv](../04_outputs/06_country_review.csv) and filter `sample_gap_main=1`. Keep all 111 economies. Of these, 100 have a positive gap and 11 spend above the benchmark. The other 40 rows in the full file have missing gaps.
3. Sum each of the following country columns over the filtered rows and divide by 1,000,000,000. In Excel, `SUBTOTAL(109,range)` sums visible rows. Compare to the summary at full precision before rounding.

| Country column in USD | Summary column in USD billions | Expected |
|---|---|---:|
| `net_eq_basic_2030_lc_mid` | `net_bn` | 196.743717 |
| `pos_eq_basic_2030_lc_mid` | `short_bn` | 249.114077 |
| `off_eq_basic_2030_lc_mid` | `offset_bn` | 52.370360 |

Check the result two ways. The signed gap equals requirements less spending, or **347.786209 − 151.042492 = 196.743717** billion. It also equals positive country shortfalls less spending above the benchmark, or **249.114077 − 52.370360 = 196.743717** billion. These checks use values rounded to six decimals. The published headline uses the underlying unrounded fields.

### Why the two measures differ

Look up these rows in [06_master_gaps.dta](../03_intermediate/06_master_gaps.dta) by `iso3`. Divide annual dollar fields by one billion. The first two columns of amounts come from `req_eq_basic_2030_n_wss` and `eaa_te_wss_middle_2030`.

| Economy | Required | Spending | Signed gap | Positive shortfall | Offset |
|---|---:|---:|---:|---:|---:|
| Kenya (KEN) | 1.937799 | 0.298111 | 1.639688 | 1.639688 | 0.000000 |
| Peru (PER) | 2.368406 | 2.499497 | −0.131091 | 0.000000 | 0.131091 |

Kenya adds to both measures. Peru reduces the signed gap and adds nothing to positive shortfalls. Use the **net gap** for the combined balance across the sample. Use **positive shortfalls** to describe needs in economies below the benchmark without assuming funds move between countries. Spending above the benchmark can reflect different costs or service levels.

## Trace the six phases

[master.do](../master.do) calls 15 scripts in sequence. The [execution table](../PROJECT.md#order-of-execution) links to each one. Country files use one row per `iso3`. Summary files have multiple rows per scenario.

| Phase | Evidence | Check |
|---|---|---|
| 1 · Baseline | [Raw inputs](../01_raw/) · [Country master](../03_intermediate/country_master.dta) | Start with 151 economies. For the 132 with spending, recompute each water and WSS amount as agreed 2025 GDP × dashboard share ÷ 100. Preserve zeros and missing values separately. WSS is part of the broader water sector. |
| 2 · GDP | [Brief 02](../05_documentation/Brief_02_GDP_Projections.pdf) · [Imputation audit](../04_outputs/02_gdp_imputation_audit.csv) | Check the five growth windows. Use original national observations for peer means. Twelve economies use substitutes. Afghanistan and Syria rely on Yemen alone. DPR Korea has no GDP base. |
| 3 · Spending | [Brief 03](../05_documentation/Brief_03_Annualized_Spending.pdf) · [Spending totals](../04_outputs/03_annualized_spending_summary.csv) | Hold spending shares constant on each GDP path. At 5% real, divide discounted payments by the sum of discount weights for 6, 16 or 26 years. The 112-economy joint sample at this stage is provisional. |
| 4 · Population | [Brief 04](../05_documentation/Brief_04_Population_Projections.pdf) · [Sample bridge](../04_outputs/04_sample_reconciliation.csv) | Check UN F01 as the baseline and F14 as a sensitivity. Trace the six Belarus urban corrections. Follow the reporting flags from 131 costing rows to 130 reporting economies, 129 with GDP and 111 also with spending. |
| 5 · Requirements | [Brief 05](../05_documentation/Brief_05_Spending_Requirements.pdf) · [Scenario comparison](../04_outputs/05_scenario_comparison.csv) | Trace the 8 December workbook’s `S3_Country!AG6:FT136` range to 131 rows × 144 annual components. Preserve originals. Avoid annuitizing annual values a second time. Check equal and progressive O&M separately. |
| 6 · Gaps | [Master dictionary](../05_documentation/06_gaps_dictionary.csv) · [Requirements](../04_outputs/06_requirements_summary.csv) · [Groups](../04_outputs/06_group_gaps.csv) | Match national WSS spending with national WSS requirements. Check 72 scenarios across 111 economies. Verify signed capital and recurrent gaps sum to the signed total. For per capita and GDP comparisons, divide matching totals by their matching denominators. |

**Watch the sample change.** From the provisional 112 to 111, Costa Rica leaves when the costing report flags are applied. Relative to the older Excel roster, Guinea-Bissau also enters through the dashboard. DPR Korea remains in reported costs. The final 151 rows split into 111 matched, 19 cost-only and 21 spending-only economies.

**Watch the cost breakdown.** For a given pathway, extending services plus sustaining existing services equals total requirements. Rural plus urban gives the same total. Capital plus operating costs gives it again. Adding those three views together would count costs three times. The spending source supports national WSS capital and recurrent gaps. It cannot establish rural, urban or individual service gaps.

## Run the checks

Extract the [fixed release](https://github.com/yourstrulyalwiz/beyondthesdgsanalysis/archive/ec49289990029940784a2819dbf7fd0c71f15d24.zip) into a clean folder. Start in the directory containing `master.do`. Keep the four files in [01_raw](../01_raw/) and the [original 8 December workbook](../Global%20WASH%20Cost%20Estimates%2C%2008Dec2026.xlsx) in their supplied locations. The separate revised workbook was used for a one-time reconciliation. The pipeline reads the original.

### Verify the supplied files with Python

Run these commands in a fresh Python environment. The release used Python 3.12.16. Keep assertions enabled.

```sh
python --version
python -m pip install pandas==2.2.3 numpy==2.3.5
python tests/check_release.py
```

The last command checks all six phases without rewriting the outputs. Look for a successful exit and compare with [release_checks.txt](../06_logs/release_checks.txt). The final checks cover 7,992 matched comparisons, 1,620 requirements rows, 72 full-sample rows and 1,008 group and sensitivity rows. If anything fails, save the first error and the input filenames.

### Rebuild in a separate working copy

**Stata 16 or later.** The packaged outputs were generated and checked in Python. A native Stata run remains an outstanding review task. Use a fresh Stata session in a second copy of the project. The rebuild replaces generated data, CSVs and run logs. Open [Beyond_SDGs.stpr](../Beyond_SDGs.stpr) to browse files, then run the following from the project root.

```stata
do master.do
use "03_intermediate/06_master_gaps.dta", clear
isid iso3
assert _N == 151
count if sample_gap_main == 1
assert r(N) == 111
assert missing(net_eq_basic_2030_lc_mid) == (sample_gap_main == 0)
assert abs(req_eq_basic_2030_n_wss - eaa_te_wss_middle_2030 - net_eq_basic_2030_lc_mid) < .01 if sample_gap_main == 1
list iso3 req_eq_basic_2030_n_wss eaa_te_wss_middle_2030 net_eq_basic_2030_lc_mid pos_eq_basic_2030_lc_mid off_eq_basic_2030_lc_mid if inlist(iso3,"KEN","PER"), noobs
```

Inspect `06_logs/stage1.log` through `stage6.log`. If a phase stops, record the first failed command, return code and log. Do not use an older output left in the folder as evidence that a later stage ran. After a successful run, repeat the headline check and run `python tests/check_release.py` against that copy. Compare values and missingness before comparing formatting.

**Optional Python rebuild.** In another copy, the following commands rebuild Phases 4–6 using the supplied earlier phases, then check the entire release. Only the Stata sequence rebuilds all six phases end to end.

```sh
python tools/build_phase4.py
python tools/build_phase5.py
python tools/build_phase6.py
python tests/check_release.py
```

## Questions to resolve before Phase 7

- **Annual timing.** Should the 0.5 factor remain for newly served urban Basic sanitation and urban hygiene? The progressive alternative applies `(t − 0.5) / N` to new-user O&M. Both profiles have the same undiscounted total. Their annual equivalents differ. Hygiene enters WASH only.
- **Sanitation.** Review the rural maintenance allowance in `GH = GC − FX + GG` and the urban sewerage deduction in `HN = HP − HK` on `Coverage & Cost Data`. Both formulas remain unchanged. Safely managed sanitation already includes the Basic component. Check the [flagged coverage cases](../04_outputs/05_methodological_flags.csv) separately.
- **Lifecycle costs.** Check that support enters once. Lifecycle costs equal 1.105 × base capital plus 1.33 × base operations. Phase 5 already includes support. The analysis excludes the cost of capital. Confirm the decomposition against [Phase 6 definitions](../PROJECT.md#requirements).
- **Spending quality.** Inspect the nine matched economies with `zero_re_wss=1` and compare `nonzero_re` with the full sample. Check `no_peer_spend`, `no_peer_gdp` and `no_china` separately. Each exclusion changes membership.
- **Reporting.** Which measure should lead for the intended audience? Record the rationale for presenting net gaps, positive shortfalls or both. Keep the 111-economy scope visible.

Return the [completed review template](review_template.md) to the project lead with a link to the precise evidence. For a public issue, remove local paths and confidential material. A successful calculation check leaves the methodological questions open for judgment.
