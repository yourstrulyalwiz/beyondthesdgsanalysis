# Beyond the SDGs

The project rebuilds the 2025 baseline, projects real GDP to 2050 and calculates equivalent annual water and WSS spending. All three country datasets retain **one row per economy**. [Brief 02](05_documentation/Brief_02_GDP_Projections.pdf) covers GDP growth and all 110 region, income and period combinations. [Brief 03](05_documentation/Brief_03_Annualized_Spending.pdf) covers annualization, a worked example and both samples.

## Phase 1. Water and sanitation spending in 2025

The country file holds **151 economies** and **73 variables**. Each row represents one ISO3 code. The 132 economies with spending estimates have both broad water sector and water supply and sanitation (WSS) estimates. WSS falls within the broader sector. Adding the two would double count spending.

The output is [country_master.dta](03_intermediate/country_master.dta). See the [variable dictionary](05_documentation/country_master_dictionary.xlsx) for field names, units, source columns, codes and coverage.

## Run the project

1. Extract the full folder. Keep the two input files in `01_raw`.
2. Open `Beyond_SDGs.stpr` in Stata to browse the project. Set the working directory to the folder containing `master.do`.
3. Run `do master.do` in Stata 16 or later. The scripts use built-in commands.
4. Check `06_logs/stage1.log`, `06_logs/stage2.log` and `06_logs/stage3.log`. After saving your work, use `use "03_intermediate/03_annualized_spending.dta", clear` to open the Phase 3 results.

You can also run the master from another working directory. Supply the folder containing the master as the argument, for example `do "D:/Beyond_SDGs/master.do" "D:/Beyond_SDGs"`.

### Order of execution

| Order | Script | Role |
|---|---|---|
| Start | [master.do](master.do) | Checks paths, runs all three phases, maintains separate logs and restores the previously open dataset. |
| 1A | [01a_merge_inputs.do](02_dofiles/01a_merge_inputs.do) | Selects the 18 spending shares and supporting fields. Reads the master classifications and GDP. Checks each ISO3 and joins the two sources one to one. |
| 1B | [01b_rebuild_levels.do](02_dofiles/01b_rebuild_levels.do) | Rebuilds all 18 dollar amounts, derives sample membership and labels the retained variables. |
| 1C | [01c_validate_baseline.do](02_dofiles/01c_validate_baseline.do) | Tests coverage, source codes, missing values, zeros, conversion to dollars, bounds and the identity between total and component spending. |
| 2 | [02_gdp_projections.do](02_dofiles/02_gdp_projections.do) | Constructs original CAGRs and peer averages, fills missing annual growth, chains real GDP and writes the wide files, audit and sensitivity results. |
| 3 | [03_annualize_spending.do](02_dofiles/03_annualize_spending.do) | Matches the baseline shares to annual GDP, calculates equivalent annual GDP and spending, checks against annual cash flows and exports sample totals. |

Run the master for a complete rebuild. Scripts 1A–1C share data in memory. The master saves the baseline after those checks pass. Phase 2 reads that file and the original workbook. Phase 3 reads the saved country files from Phases 1 and 2. Each phase checks its own results before writing its analytical files. The scripts replace the generated data, CSV files and logs on rerun. The raw inputs and written documentation remain unchanged.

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
| `sample_gap` | 112 | Both the requirements-with-GDP and WSS conditions hold. This is a provisional overlap pending review of the cost estimates. |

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

The two original repository-root files remain available. The Phase 1 dashboard copy under `01_raw` matches the original dashboard byte for byte. The costing workbook at the root provides a reference for the discount convention. None of the three scripts reads GDP or costs from that workbook.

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

WSS is part of water. The 112 joint economies belong to the 132-economy sample. Keep these overlapping totals separate. `sample_gap` identifies a provisional set for later comparison with requirements. Phase 3 calculates spending only. Future gap estimates will require annualizing the requirements over the same periods on matched coverage, then subtracting equivalent annual spending.

### Release checks

The 151 rows include 150 with complete GDP and 132 with spending. Six economies in the spending sample and five in the joint sample use at least one substituted growth rate. Afghanistan and Syria keep their single-peer flags. DPR Korea retains missing GDP. Spending is missing for all 19 economies without dashboard records, including DPR Korea.

Python and pandas produced the packaged data from the two verified country files. The independent [release test](tests/check_release.py) reconstructed annual spending and used the closed-form annuity factor. All 7,128 populated spending amounts agreed within one cent. The checks verified 450 GDP amounts, 234 true spending zeros, 1,026 missing spending entries, both sets of sample totals, ordered bounds and the capital-plus-recurrent identity. The [test record](06_logs/release_checks.txt) documents this run. Native Stata execution remains unverified.
