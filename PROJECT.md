# Beyond the SDGs

The project combines 2025 spending, annual GDP projections, equivalent annual water and WSS spending, UN population and spending requirements in one [consolidated master](03_intermediate/05_master_requirements.dta). Each country file has one row per ISO3. See [Brief 02](05_documentation/Brief_02_GDP_Projections.pdf) for GDP, [Brief 03](05_documentation/Brief_03_Annualized_Spending.pdf) for spending, [Brief 04](05_documentation/Brief_04_Population_Projections.pdf) for population and reporting samples and [Brief 05](05_documentation/Brief_05_Spending_Requirements.pdf) for equivalent annual requirements.

## Phase 1. Water and sanitation spending in 2025

The country file holds **151 economies** and **73 variables**. Each row represents one ISO3 code. The 132 economies with spending estimates have both broad water sector and water supply and sanitation (WSS) estimates. WSS falls within the broader sector. Adding the two would double count spending.

The output is [country_master.dta](03_intermediate/country_master.dta). See the [variable dictionary](05_documentation/country_master_dictionary.xlsx) for field names, units, source columns, codes and coverage.

## Run the project

1. Extract the full folder. Keep all four files in `01_raw` and the original `Global WASH Cost Estimates, 08Dec2026.xlsx` at the repository root.
2. Open `Beyond_SDGs.stpr` in Stata to browse the project. Set the working directory to the folder containing `master.do`.
3. Run `do master.do` in Stata 16 or later. The scripts use built-in commands.
4. Check `06_logs/stage1.log`, `06_logs/stage2.log`, `06_logs/stage3.log`, `06_logs/stage4.log` and `06_logs/stage5.log`. After saving your work, use `use "03_intermediate/05_master_requirements.dta", clear` to open the Phase 5 master.

You can also run the master from another working directory. Supply the folder containing the master as the argument, for example `do "D:/Beyond_SDGs/master.do" "D:/Beyond_SDGs"`.

### Order of execution

| Order | Script | Role |
|---|---|---|
| Start | [master.do](master.do) | Checks paths, runs all five phases, maintains separate logs and restores the previously open dataset. |
| 1A | [01a_merge_inputs.do](02_dofiles/01a_merge_inputs.do) | Selects the 18 spending shares and supporting fields. Reads the master classifications and GDP. Checks each ISO3 and joins the two sources one to one. |
| 1B | [01b_rebuild_levels.do](02_dofiles/01b_rebuild_levels.do) | Rebuilds all 18 dollar amounts, derives sample membership and labels the retained variables. |
| 1C | [01c_validate_baseline.do](02_dofiles/01c_validate_baseline.do) | Tests coverage, source codes, missing values, zeros, conversion to dollars, bounds and the identity between total and component spending. |
| 2 | [02_gdp_projections.do](02_dofiles/02_gdp_projections.do) | Constructs original CAGRs and peer averages, fills missing annual growth, chains real GDP and writes the wide files, audit and sensitivity results. |
| 3 | [03_annualize_spending.do](02_dofiles/03_annualize_spending.do) | Matches the baseline shares to annual GDP, calculates equivalent annual GDP and spending, checks against annual cash flows and exports sample totals. |
| 4 | [04_consolidate_population.do](02_dofiles/04_consolidate_population.do) | Merges all earlier country fields, the two UN definitions and revised eligibility flags. Checks the December costing workbook. |
| 5A | [05a_extract_requirements.do](02_dofiles/05a_extract_requirements.do) | Checks headers, keys and reporting flags. Saves the source components, rates and inputs. |
| 5B | [05b_replicate_requirements.do](02_dofiles/05b_replicate_requirements.do) | Reconciles all 144 annual components per economy and the six WASH totals with the workbook. |
| 5C | [05c_annualize_requirements.do](02_dofiles/05c_annualize_requirements.do) | Rebuilds costs from service inputs and calculates the F01 estimates and separate F14 sensitivity. |
| 5D | [05d_merge_validate.do](02_dofiles/05d_merge_validate.do) | Merges costs one to one by ISO3, checks accounting identities and earlier fields and exports the audit. |

Run the master for a complete rebuild. Scripts 1A–1C share data in memory. The master saves the baseline after those checks pass. Phase 2 reads that file and the original workbook. Phase 3 reads the saved country files from Phases 1 and 2. Phase 4 reads the three earlier country outputs, UN workbooks and both December rosters. Phase 5 reads the population master and the 8 December workbook. Each phase checks its own results before writing its analytical files. The scripts replace the generated data, CSV files and logs on rerun. The raw inputs and written documentation remain unchanged.

## Phase 1 input decisions

| Source | What Stage 1 uses |
|---|---|
| [Beyond_SDGs_Country_Groups_2026_12_06.xlsx](01_raw/Beyond_SDGs_Country_Groups_2026_12_06.xlsx) | Workbook revision 12. The Countries sheet supplies the 151 economies, classification fields, requirements roster in column L, agreed 2025 GDP in S and GDP source in T. Rows 8 through 158 cover this release. |
| [dashboard_country.dta](01_raw/dashboard_country.dta) | The [GitHub source revision](https://github.com/yourstrulyalwiz/beyondthesdgsanalysis/blob/aae0781e77a7247e5dbb31e51fbd258b0b56f60c/dashboard_country.dta) supplies the percentage shares, estimation methods, 2025 population and the general government expenditure share. |

- The workbook governs classifications. This resolves the dashboard's conflicting income codes for Ethiopia in favor of the master’s low-income classification.
- The sole GDP series is `gdp2025_usd`. The workbook supplies current US dollars for 150 economies. DPR Korea (PRK) has no baseline GDP. No amount is imputed for it.
- The script reads no legacy analytical dataset. The dashboard’s standalone `exp` becomes `govexp_pctgdp`. It measures average government expenditure as a percentage of GDP over 2013–2024. It does not set eligibility for the spending sample.
- The output excludes the dashboard's GDP fields, original USD amounts, per-capita values, ratios to government expenditure, duplicate classifications, infrastructure estimates and display filters. Forecast inputs and former recovery flags stay in the source workbook.
- The spending shares and source codes retain their original values. Of the 132 WSS totals, 121 carry method code 1 (model) and 11 carry code 2 (region by income). Broad water totals have 131 and 1, respectively. A model code does not establish direct observation.

## Recalculate the dollar amounts

The variable names identify the component (`te` total, `ce` capital, `re` recurrent), sector (`water` or `wss`) and bound (`lower`, `middle` or `upper`). An estimate of 0.25 represents 0.25% of GDP. Each share produces a new double-precision USD amount under the matching `lev_` name.

```stata
generate double lev_te_wss_lower = gdp2025_usd * te_wss_lower / 100
```

The same rule applies to all 18 combinations. Each amount uses the original share and agreed GDP, without rounding. A missing share or GDP leaves a missing amount. A zero share with GDP gives zero dollars. Within each bound, capital plus recurrent spending equals total spending.

### Baseline totals for the 132 economies with spending estimates

| Sector | Lower, US$ billion | Middle, US$ billion | Upper, US$ billion |
|---|---:|---:|---:|
| Water | 275.811 | 279.879 | 294.263 |
| WSS | 155.215 | 159.283 | 170.084 |

These are 2025 sums across the spending sample, rounded for display. They use all 132 economies, including those outside the requirements roster. Only Afghanistan, The Bahamas and Lebanon change by more than one cent relative to the dashboard levels because the master replaces GDP carried forward from 2024.

### Sample indicators

| Field | Economies with value 1 | Definition |
|---|---:|---|
| `sample_requirements_roster` | 131 | The country appears on the workbook’s requirements roster. |
| `sample_requirements_gdp` | 130 | The country appears on that roster and has positive GDP in 2025. |
| `sample_water` | 132 | All three water total spending amounts are available. |
| `sample_spending` | 132 | All three WSS total spending amounts are available. |
| `sample_gap` | 112 | Original overlap of the requirements-with-GDP and WSS samples. Phase 4 retains this historical flag and adds `sample_gap_main` for the revised comparison. |

Guinea-Bissau belongs to the overlap. Greece has spending estimates and falls outside the requirements roster. The 19 economies without dashboard records remain in the file with missing spending values. Their absence from the dashboard does not imply zero spending.

## Phase 1 checks and updates

The packaged Phase 1 dataset was built with Python and pandas from the two inputs. A separate check decoded the saved Stata file and compared every field with the source data or the documented calculation. All 2,376 populated USD values matched within one cent. The check also verified 342 missing dollar values and 78 valid zeros. The Stata scripts and project index have not been run in a native Stata session.

The validation script allows a difference of 0.000000000001 percentage points when comparing bounds and less than one cent for USD checks. This accommodates floating-point differences in recurrent spending for Armenia, Botswana, Jamaica and Mexico. No source values are adjusted.

For an updated release, review the worksheet layout and row range in 01A, then review the coverage checks in 01A and 01C. The controls detect changes in the sample. They do not select countries. Refresh the figures in this guide and the dictionary when the release changes.

## Phase 2. Real GDP in constant 2025 US dollars

Use the [PDF brief](05_documentation/Brief_02_GDP_Projections.pdf), [editable Word brief](05_documentation/Brief_02_GDP_Projections.docx) and [field guide](05_documentation/02_gdp_dictionary.md) for rates, sources and interpretation. For a GDP-only rebuild from an existing Phase 1 file, save your current data and run `do 02_dofiles/02_gdp_projections.do` from the project root. The standalone do-file leaves its wide country dataset in memory. The full master restores the previously open data.

| Output | Unit of observation | Contents |
|---|---|---|
| [02_gdp_projections.dta](03_intermediate/02_gdp_projections.dta) | 151 economies, 168 variables | One row per ISO3. GDP levels for 2025–2050, national and applied annual growth, sources, membership and imputation flags, period averages and peer counts. |
| [02_gdp_peer_statistics.dta](03_intermediate/02_gdp_peer_statistics.dta) and [summary CSV](04_outputs/02_gdp_peer_summary.csv) | 22 groups, 43 variables | One row per WB region and income combination. Each period has a count, mean, median, sample SD, minimum, maximum, recipients and annual rates filled. |
| [Country audit](04_outputs/02_gdp_imputation_audit.csv) | 13 economies | Twelve restored series and one unresolved series. Includes rates, peer counts, benchmark levels and first and last substituted years. |
| [Sensitivity results](04_outputs/02_gdp_sensitivity.csv) | 100 recipient and peer combinations | Each contributing economy omitted once, removing it from every interval where its rates were used. |

### How the rates are applied

1. Read the original national observations from the Countries sheet. Use Phase 1 for the 2025 GDP level and group definitions. Use November 2026 income groups and FY2027 WB regions, splitting Sub-Saharan Africa into AFE and AFW. The peer universe is the 151-economy roster.
2. For 2026–2030, use each available annual IMF WEO rate in AA–AE. For donor selection, the CAGR is the fifth root of the product of the five growth factors minus one. Only complete five-year series enter the group mean.
3. For 2031–2035, 2036–2040, 2041–2045 and 2046–2050, take the fifth root of the ratio of successive SSP2 GDP benchmarks in AL–AP and subtract one. Require AQ to identify a country series. Apply the ratio as a growth factor to the real US dollar path. The PPP levels themselves never enter the dollar totals.
4. Take the unweighted arithmetic mean of the eligible national CAGRs by group and period. Compute every mean from original inputs before filling any gap. A country with a missing WEO block can contribute its original SSP2 growth in a later interval. Missing and previously substituted rates cannot enter a mean.
5. Keep national rates when available. Use a peer rate only when the national rate is missing and the previous GDP level exists. Multiply the previous level by one plus the applied rate without intermediate rounding. The 2025 US dollar base fixes the price basis.

The estimates keep Venezuela's own rates in 2026 and 2027. Afghanistan and Syria use Yemen as their sole peer in all five periods. Both carry the single-peer flag. DPR Korea remains on the roster without a GDP level. Its missing baseline and empty EAP low-income WEO group prevent projection. The procedure never substitutes a wider region or an income-only rate.

### Coverage and verification

| Sample | Roster | Original complete paths | Final complete paths |
|---|---:|---:|---:|
| All economies | 151 | 138 | 150 |
| Requirements roster | 131 | 119 | 130 |
| Water and WSS spending | 132 | 126 | 132 |
| Provisional joint sample | 112 | 107 | 112 |

All 3,622 existing annual GDP levels are preserved within a cent. Replacing 198 annual growth rates restores 278 additional annual levels because later national growth can resume once an earlier missing level is filled. The five restored joint-sample economies account for US$279.70 billion of projected 2050 GDP, or 0.32% of the joint total. Phase 3 uses these annual GDP levels without changing the growth assumptions.

The packaged Phase 2 datasets and tables were computed in Python from the original workbook and Phase 1 data. Their 3,900 populated GDP levels agree with the separate assessment workbook to within US$0.01. All 100 sensitivity outcomes agree. The Stata programs have been reviewed statically. Native Stata execution is unverified. The [release checks](06_logs/release_checks.txt) are independent of Stata's run logs.

To check the saved data, run `python tests/check_release.py` with Python 3.10 or later, NumPy and pandas. The check independently reads the raw workbook cells and dashboard, rebuilds the growth and spending calculations, and compares the Stata and CSV files. It is optional for Stata users. On a future source update, review the row range, eligibility labels and release counts before updating the documentation and checks.

The two original repository-root files remain available. The Phase 1 dashboard copy under `01_raw` matches the original dashboard byte for byte. The costing workbook at the root provides a reference for the discount convention. Phase 4 uses it for population and eligibility checks only. All GDP and spending amounts come from Phases 1–3.

## Phase 3. Equivalent annual spending

[Brief 03 in PDF](05_documentation/Brief_03_Annualized_Spending.pdf) and [editable Word](05_documentation/Brief_03_Annualized_Spending.docx) explain the calculation. To rebuild this phase alone, save your current work, keep the two country datasets in `03_intermediate` and run `do 02_dofiles/03_annualize_spending.do` from the repository root. Standalone execution leaves the wide result in memory.

| File | Contents |
|---|---|
| [03_annualized_spending.dta](03_intermediate/03_annualized_spending.dta) | 151 economies and 82 fields. The file has 25 identifying, sample and source fields, 3 annualized GDP values and 54 annualized spending values. |
| [Variable dictionary](05_documentation/03_annualized_spending_dictionary.csv) | Field order, name, description, unit, horizon, input or formula, codes, nonmissing and missing counts. |
| [Sample summary](04_outputs/03_annualized_spending_summary.csv) | Two rows and 29 fields. Each row gives a sample name and count, then GDP, lower, middle and upper spending totals and middle spending as a percentage of GDP for both sectors in each period. |

### Timing and calculation

Match `country_master.dta` and `02_gdp_projections.dta` by ISO3. Verify that the base GDP and sample flags agree. Hold each of the 18 Phase 1 shares constant. A value of 0.50 represents 0.50% of GDP. For an end year H the first payment is at the end of 2025 and the last at the end of H.

| Period | Annual payments | Annuity factor at 5% real |
|---|---:|---:|
| 2025–2030 | 6 | 5.0756920673 |
| 2025–2040 | 16 | 10.8377695602 |
| 2025–2050 | 26 | 14.3751853010 |

The timing follows `Global WASH Cost Estimates, 08Dec2026.xlsx`, sheet `Distributions`, cell B3 and row 98. The factors agree with `S3_Parameters`, cells B6 through B8. The model computes the full-precision factors in the do-file.

1. Calculate each weight as `1 / (1.05 ^ (year - 2024))`. Sum the weights over the indicated period to obtain its annuity factor.
2. Multiply each Phase 2 GDP level by the corresponding weight, sum the products and divide by the factor. The result, `eaa_gdp_H`, is the constant annual GDP with the same present value as the original path.
3. Multiply `eaa_gdp_H` by the corresponding Phase 1 share divided by 100. This gives the equivalent annual spending amount. For example, `eaa_te_wss_middle_2040` covers the entire 2025–2040 period.
4. Check each estimate by forming the spending series year by year, discounting the payments and dividing their sum by the same factor. The calculation discards these temporary values. Neither dataset contains an NPV-per-year series.

Each spending name follows `eaa_COMPONENT_SECTOR_BOUND_H`. Components are `te` for total, `ce` for capital and `re` for recurrent. Sectors are `water` and `wss`. Bounds are `lower`, `middle` and `upper`. The six `src_` codes identify how the dashboard estimated spending. Its original suffix `watersan` denotes WSS. The data retain the GDP source, sample membership and peer substitution flags. Join to Phase 1 for the original percentages and to Phase 2 for annual GDP paths.

### Reading the totals

All `eaa_` fields in the dataset and CSV are constant 2025 US dollars per year. Divide by one billion for the table below. For each sample and period, `pct_wss_middle_H` equals 100 times the sum of middle WSS amounts divided by the sum of equivalent annual GDP. The broad water share uses the same denominator. Each economy retains its own share, while its weight in aggregate GDP varies with its growth.

| Sample and middle estimate | 2025–2030 | 2025–2040 | 2025–2050 |
|---|---:|---:|---:|
| Water, 132 economies | 307.25 | 353.14 | 388.36 |
| WSS, 132 economies | 174.38 | 200.69 | 221.33 |
| Water, 112 joint economies | 281.25 | 323.81 | 356.54 |
| WSS, 112 joint economies | 151.71 | 175.12 | 193.58 |
| WSS as a share of GDP, 112 joint economies | 0.336% | 0.333% | 0.328% |

WSS is part of water. The 112 joint economies belong to the 132-economy sample. Keep these overlapping totals separate. `sample_gap` reproduces the provisional Phase 3 table. Future gap estimates should use `sample_gap_main` for the 111 matched economies, annualize requirements over the same periods and subtract equivalent annual spending on that same sample.

### Release checks

The 151 rows include 150 with complete GDP and 132 with spending. Six economies in the spending sample and five in the joint sample use at least one substituted growth rate. Afghanistan and Syria keep their single-peer flags. DPR Korea retains missing GDP. Spending is missing for all 19 economies without dashboard records, including DPR Korea.

Python and pandas produced the packaged data from the two verified country files. The independent [release test](tests/check_release.py) reconstructed annual spending and used the closed-form annuity factor. All 7,128 populated spending amounts agreed within one cent. The checks verified 450 GDP amounts, 234 true spending zeros, 1,026 missing spending entries, both sets of sample totals, ordered bounds and the capital-plus-recurrent identity. The [test record](06_logs/release_checks.txt) documents this run. Native Stata execution remains unverified.

## Phase 4. Population and the consolidated country master

The [wide Stata file](03_intermediate/04_master_population.dta) contains 151 unique ISO3 codes and 427 fields. It joins the three preceding country datasets and retains all 286 distinct earlier fields once, including ISO3. There are 135 annual population fields and six new indicators. The [dictionary](05_documentation/04_master_population_dictionary.csv) describes each field. [Brief 04](05_documentation/Brief_04_Population_Projections.pdf) explains the sources, country selection and checks.

### Rebuild and inspect

Run `do master.do` from the repository root. If the three earlier country files already exist, Phase 4 also runs independently.

```stata
do 02_dofiles/04_consolidate_population.do
use "03_intermediate/04_master_population.dta", clear
isid iso3
tabulate sample_req_main sample_spending
count if sample_gap_main == 1
list iso3 pop_wdi2025 pop2025 pop_urb2050 sample_req_main sample_gap_main ///
    if inlist(iso3,"BLR","CRI","GNB","PRK"), noobs
```

The master run writes `06_logs/stage4.log`. The standalone do-file replaces data in memory. The merge checks all shared fields and stops if a source would add a country, fill a missing value in an earlier field or introduce conflicting information. Only generated Phase 4 data and the two audits are replaced by the standalone run.

### Population sources

United Nations, Department of Economic and Social Affairs, Population Division (2025). [World Urbanization Prospects, 2025 Revision, Online Edition](https://population.un.org/wup/downloads). Copyright © 2025 United Nations. [CC BY 3.0 IGO](https://creativecommons.org/licenses/by/3.0/igo/). The original workbooks are preserved. The project selects 151 economies and 27 years, converts thousands to whole people and uses the following fields.

| Source | Area and coverage | Phase 4 field |
|---|---|---|
| [F01](01_raw/WUP2025-F01-Degree-of-Urbanization_Pop_by_category.xlsx) · [UN download](https://population.un.org/wup/assets/Download/Countries%20and%20Aggregates/WUP2025-F01-Degree-of-Urbanization_Pop_by_category.xlsx) | International definition. Total, Rural, Cities and Towns | `popYYYY`, `pop_rurYYYY`, `pop_urbYYYY` |
| [F14](01_raw/WUP2025-F14-National-Definitions_Pop_by_category.xlsx) · [UN download](https://population.un.org/wup/assets/Download/Countries%20and%20Aggregates/WUP2025-F14-National-Definitions_Pop_by_category.xlsx) | National definitions. Rural and Urban for sensitivity analysis. Total used for verification | `pop_rur_natYYYY`, `pop_urb_natYYYY` |
| [Dashboard](01_raw/dashboard_country.dta) · [WDI population](https://data.worldbank.org/indicator/SP.POP.TOTL) | 132 observations in 2025, carried through from Phase 1 | `pop_wdi2025` |

**The name `pop2025` changes meaning at Phase 4.** The original `country_master.dta` still uses that name for dashboard WDI population. In Phase 4 the old values move intact to `pop_wdi2025`. The name `pop2025` now belongs to the annual UN total series. This avoids mixing a 2025 WDI base with UN projections. All earlier spending amounts and the 19 missing WDI values are preserved.

Use the calendar year for `YYYY`, from 2024 to 2050. The UN sheets use column E for the three-letter code and columns CG–DG for the 27 annual levels. Each source value is multiplied by 1,000 and rounded to a whole person. No country needs population imputation. Both area pairs sum to the single total for all 4,077 country-years. Never add the two scenarios. The data include the annual UN observations themselves. Phase 5 uses the 2024 and target-year endpoints for cost calculations. The Phase 4 population audit checks all six workbook benchmarks.

### Eligibility

| Variable | Economies | Interpretation |
|---|---:|---|
| `sample_population` | 151 | Complete UN records for every year under both definitions |
| `sample_req_raw` | 131 | Raw cost workbook roster, checked against the original `sample_requirements_roster` |
| `sample_req_main` | 130 | Both `S3_Country` report flags select this economy |
| `sample_req_main_gdp` | 129 | Reporting sample with positive project GDP |
| `sample_spending` | 132 | WSS estimates in the dashboard, unchanged from Phase 1 |
| `sample_gap_main` | 111 | Reporting sample with positive project GDP and WSS spending |
| `pop_guy_diff` | 1 flagged | Belarus. The indicator is 0 for 130 other raw inputs and missing for the 20 outside the cost roster |

The original `sample_requirements_gdp` (130) drops DPR Korea from the raw input roster. The revised `sample_req_main` (also 130) drops Costa Rica and keeps DPR Korea. Use the appropriate flag even when counts coincide. The original `sample_gap` (112) remains available for reproducing Brief 03.

The [sample reconciliation](04_outputs/04_sample_reconciliation.csv) compares columns L, M and R of the Countries sheet with the original and revised Stata flags. `joint_change` compares the December 6 Excel sample with `sample_gap_main`. Guinea-Bissau enters through the dashboard, Costa Rica leaves under the December 8 reporting rules and the other 110 joint members remain. The revised partition contains 111 matched, 19 cost-only and 21 spending-only economies.

### Benchmark checks and exceptions

In Phase 4 the [8 December workbook](Global%20WASH%20Cost%20Estimates%2C%2008Dec2026.xlsx) supplies roster checks and comparison values only. `Cost Algorithms` column B gives the ISO3 codes for rows 6–136. Check each name against rows 2–132 of both UN tabs before attaching codes, and require identical inclusion flags in `S3_Country` N and AA. `UN Pop 2025` corresponds to F01. The tab named `UN Pop 2024` matches F14 from the 2025 release.

Compare 2024, 2030, 2035, 2040, 2045 and 2050 in both areas. All 1,572 F14 checks and 1,566 of 1,572 F01 checks pass. In `UN Pop 2025` H10–M10 and `Cost Algorithms` R14–W14, the first five Belarus urban cells contain the next benchmark's value and 2050 is empty. The master takes the entire series directly from F01. The six correct values in people are 6,779,290, 6,655,613, 6,518,529, 6,404,049, 6,232,787 and 6,083,446. Neither original workbook is edited.

The [validation CSV](04_outputs/04_population_validation.csv) reports `years_verified`, both benchmark match counts out of 12 and original and official urban pairs. Missing Guy values mean absent input, including 2050 for Belarus. `wdi_minus_un` is the dashboard count less the F01 total. `wdi_diff_pct` expresses the difference as a percentage of F01. `wdi_ge_1pct` identifies absolute differences of at least 1%, affecting 22 dashboard economies and 12 joint members. No eligibility flag depends on that diagnostic.

### Population checks

The [optional Python builder](tools/build_phase4.py) reproduces the packaged Phase 4 dataset, audits and dictionary from the earlier releases and source workbooks. Run `python tools/build_phase4.py` from this checkout if needed. The release used Python 3.12, pandas 2.2.3 and NumPy 2.3.5. Stata runs independently. The CSV dictionary and briefs are release documentation.

Run `python tests/check_release.py` for all five phases or `python tests/check_population.py` for Phase 4. The [independent test](tests/check_population.py) verifies file hashes, source cells, prior values, roster changes and saved outputs. The [test record](06_logs/release_checks.txt) documents the packaged files. A native Stata run remains unverified. When updating a source, review the release hashes, worksheet layout, years, country lists and known exceptions before revising the checks.

## Phase 5. Equivalent annual spending requirements

[Brief 05](05_documentation/Brief_05_Spending_Requirements.pdf) provides both the results and a six-year example. The [editable brief](05_documentation/Brief_05_Spending_Requirements.docx) includes the source and output links. This phase calculates requirements. Spending gaps, GDP shares of requirements and per capita estimates are reserved for Phase 6.

### Rebuild only Phase 5

Run the following from the project root after Phase 4. The standalone scripts replace the dataset in memory. The full `master.do` preserves it and records this stage in `06_logs/stage5.log`.

```stata
do "02_dofiles/05a_extract_requirements.do"
do "02_dofiles/05b_replicate_requirements.do"
do "02_dofiles/05c_annualize_requirements.do"
do "02_dofiles/05d_merge_validate.do"
use "03_intermediate/05_master_requirements.dta", clear
isid iso3
tabulate sample_req_main sample_spending
summarize req_eq_sm_2050_n_wss req_prog_sm_2050_n_wss if sample_gap_main == 1
```

| File | Contents |
|---|---|
| [05a_requirements_original.dta](03_intermediate/05a_requirements_original.dta) | 131 rows and 223 fields. The `src_` cost components are annual millions of 2025 US dollars before support. Original population endpoints are in thousands. The `in_` fields retain the workbook column letters, including blanks. |
| [05b_requirements_revised.dta](03_intermediate/05b_requirements_revised.dta) | 131 rows and 1,503 fields. ISO3, 17 audit fields and 495 annual amounts per scenario in constant 2025 US dollars including support. |
| [05_master_requirements.dta](03_intermediate/05_master_requirements.dta) | 151 rows and 1,929 fields. All 427 fields from Phase 4 remain intact. The 20 economies outside the cost roster retain missing requirements. |
| [05_requirements_dictionary.csv](05_documentation/05_requirements_dictionary.csv) | Names, units, definitions and sources for every field in the master. |
| [05_requirements_validation.csv](04_outputs/05_requirements_validation.csv) | Six comparisons against the original present values and annual WASH amounts in Report Tables 11 and 12. |
| [05_scenario_comparison.csv](04_outputs/05_scenario_comparison.csv) | Annual amounts in billions for the 130 reporting and 111 matched economies. Change is progressive less equal. The percentage uses equal as the denominator. |
| [05_population_sensitivity.csv](04_outputs/05_population_sensitivity.csv) | The same comparisons under F14. Original timing here uses the F14 population split. |
| [05_methodological_flags.csv](04_outputs/05_methodological_flags.csv) | Country identifiers, reporting flags, workbook row, coverage years, blank inputs and anomalies for all 151 economies. |

### Read the country fields

For a requirement, combine a scenario, pathway, target year, area, service and optional component with underscores. For example, `req_eq_sm_2050_n_wss` is the baseline annual cost of national SM water supply and sanitation through 2050. The field `req_prog_sm_2040_u_si_on` isolates the progressive new-user O&M for the urban sanitation increment through 2040.

| Part | Codes |
|---|---|
| Scenario | `guy` reproduces the workbook, `req_eq` uses corrected inputs and equal annual O&M, `req_prog` uses those inputs and progressive O&M |
| Pathway | `basic` or `sm` for safely managed |
| Target | `2030`, `2040` or `2050`. Each starts in 2025. Choose one horizon at a time. |
| Area | `r` rural, `u` urban, `n` national |
| Service | `w` water supply, `s` sanitation, `h` hygiene, `wss` water supply plus sanitation, `wash` WSS plus hygiene, `si` additional SM sanitation chain |
| Component | `cn` new capital, `on` new O&M, `ce` replacement capital, `oe` existing O&M. Omit for the total. |

Use `sample_req_main` for the 130 reporting economies. Costa Rica remains a cost input and DPR Korea remains in the report. Use `sample_req_main_gdp` for the 129 reporting economies with GDP and `sample_gap_main` for the 111 with both GDP and WSS spending. Match WSS spending to WSS requirements. The two pathways are alternatives. SM sanitation already includes Basic sanitation and the additional chain. The `si` amount is a breakdown of the total. Water has separate Basic and SM profiles. Hygiene enters WASH once.

### Interpret the country flags

The 17 new audit fields are missing for the 20 economies outside the cost roster. Use the Phase 4 sample flags for selection.

| Fields | Meaning |
|---|---|
| `guy_row`, `guy_report` | Physical row in `S3_Country` and the common value of reporting flags N and AA. |
| `req_f01_fix` | Equals one for Belarus, whose urban benchmarks differ from F01. |
| `req_yr_w`, `req_yr_b`, `req_yr_sm`, `req_yr_h` | Coverage years in `Coverage & Cost Data` columns Y, BJ, CC and DB for water, Basic sanitation, SM sanitation and hygiene respectively. |
| `req_year_flag` | At least one coverage year differs from 2024 or is missing. |
| `req_cov_rw`, `req_cov_uw`, `req_cov_rs`, `req_cov_us` | SM coverage exceeds at least basic for rural water (AO vs Z), urban water (AV vs AE), rural sanitation (CD vs BK) or urban sanitation (CL vs BQ). |
| `req_cov_flags` | Sum of those four comparisons for the country. |
| `req_bcc_blank` | Number of blank behaviour change cells in FJ, FU, GL, HC, IA, IC, IF and IH. |
| `req_water_low2030`, `req_water_low2040`, `req_water_low2050` | Original national SM water cost is more than a cent below Basic. This affects 2, 4 and 6 reporting economies respectively. |

### Replicate the 8 December 2026 workbook

1. Read `S3_Country` rows 6–136. Match column B to ISO3, compare N and AA and verify the two header rows for AG–FT. Preserve the original series, including the Belarus discrepancy. Use `Coverage & Cost Data` for coverage and costs, `Distributions` for technology shares and lifetimes and `S3_Parameters` for support and discount rates.
2. Read the ten active blocks of `Cost Algorithms`. Each stores 12 present values in thousands. Reconcile all 15,720 inputs to the 18,864 annual component values in `S3_Country`. Divide each present value by the horizon annuity factor and by 1,000 to get annual millions. The S3 amounts are already annualized.
3. Convert annual millions to dollars. Apply support once using 1.105 for investment and replacement and 1.33 for recurrent costs (20% direct and 13% indirect). Reconcile the 130-economy WASH totals for both pathways and all three deadlines with Report Tables 11 and 12 before revising any inputs.

### Correct and annualize

- The revised series use Phase 4 F01, including the six corrected Belarus urban benchmarks. Costs depend on 2024 and the selected target year. Multiply the 2024 population by each service coverage fraction for existing users. Subtract this number from the target-year population and floor the result at zero for new users. Keep coverage rates and technology assumptions fixed across population scenarios.
- Multiply new users by investment per person and divide by the years to target. Existing users incur annual replacement and O&M. For new users, apply the timing factor to the full annual O&M bill. Guy's original calculation charged the full amount for urban Basic sanitation and urban hygiene. In SM sanitation correct the embedded Basic portion once. The incremental chain already uses half.
- With N equal to 6, 16 or 26, discount each end-of-year payment by `w_t = 1.05^(-t)` from `t = 1` through `N`. The equivalent annual amount is `sum(w_t × cost_t) / sum(w_t)`. A flat annual cost retains its value. Baseline new-user O&M uses 0.5 every year.
- The progressive sensitivity adds equal cohorts at midyear. Charge half a year in the entry year and a full year thereafter. The share in year t is `(t − 0.5) / N`, whose discounted weighted averages are 0.476317, 0.435852 and 0.397175. This preserves the undiscounted total. Only new-user O&M changes between the revised scenarios.
- F14 is a separate sensitivity. The 2040 WASH totals with original timing differ from Table 35 by less than US$180 each because Phase 4 rounds populations to whole people. The validation threshold is US$1,000 for this comparison.

### Exceptions and checks

Retain the 12 coverage inversions in nine economies. Seven of those economies are matched. Keep the 31 reporting economies with older or missing coverage years and flag cases where the original SM water cost is below Basic. The 1,042 blank behaviour change cells retain their source status in 05a and contribute zero in arithmetic only.

Two items await clarification from Guy. The rural maintenance calculation in `Coverage & Cost Data` uses `GH = GC − FX + GG` with the full maintenance allowance. The urban sewerage calculation retains `HN = HP − HK` embedded in the urban rate. The project preserves both formulas and records the questions in Brief 05.

With Phase 4 available, `python tools/build_phase5.py` regenerates the three Stata files, the four results CSVs and the dictionary. The [independent check](tests/check_requirements.py) reads workbook formulas and calculates the progressive profile using cohorts. Run `python tests/check_requirements.py` for this phase or `python tests/check_release.py` for all five. The [release record](06_logs/release_checks.txt) covers the Python build. Native Stata execution remains unverified.
