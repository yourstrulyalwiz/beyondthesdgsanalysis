# Beyond the SDGs

The project builds a 2025 water and sanitation spending baseline, projects real GDP through 2050 and estimates equivalent annual spending and requirements for three target years. Each country dataset has one row per economy. All projected amounts use constant 2025 US dollars.

[Brief 02](05_documentation/Brief_02_GDP_Projections.pdf) explains the GDP projections. [Brief 03](05_documentation/Brief_03_Annualized_Spending.pdf) explains the 5% real discount rate and gives a worked example. [Brief 04](05_documentation/Brief_04_Population_Projections.pdf) explains population sources and country coverage. [PROJECT.md](PROJECT.md) documents the full procedure and verification status.

## Phase 5 country master

Start with [05_master_requirements.dta](03_intermediate/05_master_requirements.dta). It preserves all 427 Phase 4 fields for 151 economies and adds the original and revised annual requirements for Basic and safely managed (SM) services. Costs are missing for 20 economies outside the workbook. See [Brief 05](05_documentation/Brief_05_Spending_Requirements.pdf) for the method and [the dictionary](05_documentation/05_requirements_dictionary.csv) for all 1,929 fields.

### Equivalent annual WSS requirements for the 111 matched economies

Billions of constant 2025 US dollars per year, including support costs. Each column is an alternative target period.

| Pathway and timing | 2025–2030 | 2025–2040 | 2025–2050 |
|---|---:|---:|---:|
| Basic, equal O&M | 347.79 | 329.09 | 330.46 |
| Basic, progressive O&M | 346.94 | 325.53 | 322.91 |
| SM, equal O&M | 964.82 | 825.67 | 812.73 |
| SM, progressive O&M | 959.42 | 807.14 | 777.24 |

Use `sample_gap_main == 1` to compare requirements with spending. The baseline field `req_eq_sm_2050_n_wss` gives annual national SM water supply and sanitation (WSS) requirements in dollars. The progressive case (`req_prog_sm_2050_n_wss`) phases in O&M for new users. The original workbook result (`guy_sm_2050_n_wss`) is kept for comparison. WASH also includes hygiene.

The [scenario table](04_outputs/05_scenario_comparison.csv) covers both the 130 reporting economies and the 111 matched economies. The [F14 sensitivity](04_outputs/05_population_sensitivity.csv) uses national urban definitions separately. See the [workbook reconciliation](04_outputs/05_requirements_validation.csv) and [country flags](04_outputs/05_methodological_flags.csv) for checks and exceptions.

## Phase 4 population inputs

Phase 5 reads [04_master_population.dta](03_intermediate/04_master_population.dta). Its 151 economies and 427 fields include every earlier GDP and spending value and annual UN populations for 2024–2050.

- Use `pop2025` for the UN total and `pop_wdi2025` for the original dashboard value in this file. F01 is the baseline. F14 supplies an alternative rural–urban split for sensitivity checks.
- Use `sample_req_main` for the 130 economies in the cost report, `sample_req_main_gdp` for the 129 with GDP and `sample_gap_main` for the 111 matched economies.
- The [population audit](04_outputs/04_population_validation.csv) records all six Belarus corrections. The [sample reconciliation](04_outputs/04_sample_reconciliation.csv) records the change from the 6 December Excel roster. Guinea-Bissau enters and Costa Rica leaves.

## Equivalent annual water supply and sanitation (WSS) spending

Middle estimates in billions of constant 2025 US dollars per year

| Economies | 2025–2030 | 2025–2040 | 2025–2050 |
|---|---:|---:|---:|
| All 132 with spending estimates | 174.38 | 200.69 | 221.33 |
| 112 also on the requirements roster with positive GDP | 151.71 | 175.12 | 193.58 |

The second row is a provisional subset of the first. Each amount is a constant annual payment with the same present value as the projected spending over the indicated period. The [summary CSV](04_outputs/03_annualized_spending_summary.csv) also reports lower and upper estimates, broader water spending and GDP shares. This historical table retains the original Phase 3 selection. Recalculate spending on the 111 matched economies before comparing it with Phase 5 requirements.

## Data and documentation

| Dataset | Coverage | Documentation |
|---|---|---|
| [2025 spending baseline](03_intermediate/country_master.dta) | 151 economies, 132 with spending estimates | [Phase 1 dictionary](05_documentation/country_master_dictionary.xlsx) |
| [Annual GDP projections](03_intermediate/02_gdp_projections.dta) | 150 complete paths, 151 rows, 168 variables | [GDP dictionary](05_documentation/02_gdp_dictionary.md) and [country audit](04_outputs/02_gdp_imputation_audit.csv) |
| [Peer statistics](03_intermediate/02_gdp_peer_statistics.dta) | 22 groups, five periods | [Summary CSV](04_outputs/02_gdp_peer_summary.csv) and [sensitivity results](04_outputs/02_gdp_sensitivity.csv) |
| [Equivalent annual GDP and spending](03_intermediate/03_annualized_spending.dta) | 151 rows, 82 variables, 54 spending estimates per covered economy | [Dictionary](05_documentation/03_annualized_spending_dictionary.csv) and [editable Brief 03](05_documentation/Brief_03_Annualized_Spending.docx) |
| [Population master](03_intermediate/04_master_population.dta) | 151 rows, 427 variables, 20,385 UN population values | [Dictionary](05_documentation/04_master_population_dictionary.csv) and [editable Brief 04](05_documentation/Brief_04_Population_Projections.docx) |
| [Workbook inputs](03_intermediate/05a_requirements_original.dta) | 131 economies, 223 variables | [Workbook reconciliation](04_outputs/05_requirements_validation.csv) |
| [Original and revised requirements](03_intermediate/05b_requirements_revised.dta) | 131 economies, 1,503 variables | [Scenario comparison](04_outputs/05_scenario_comparison.csv) |
| [Phase 5 consolidated master](03_intermediate/05_master_requirements.dta) | 151 economies, 1,929 variables | [Dictionary](05_documentation/05_requirements_dictionary.csv) and [editable Brief 05](05_documentation/Brief_05_Spending_Requirements.docx) |

## Rebuild the results

Set the Stata working directory to the repository root. Open [Beyond_SDGs.stpr](Beyond_SDGs.stpr) to browse the project or run all five phases in Stata 16 or later.

```stata
do master.do
```

The master reads the four inputs under `01_raw` and the 8 December costing workbook in the repository root. It replaces generated datasets, CSV results and local run logs. The packaged outputs were generated and independently [checked in Python](06_logs/release_checks.txt). The Stata scripts have not been run in a native Stata installation.

With the Phase 4 master available, the optional Python commands below rebuild Phase 5 and check all five phases.

```sh
python tools/build_phase5.py
python tests/check_release.py
```
