# Beyond the SDGs

The project builds a 2025 water and sanitation spending baseline, projects real GDP through 2050 and estimates equivalent annual spending. Each country dataset has one row per economy. All projected amounts use constant 2025 US dollars.

[Brief 02](05_documentation/Brief_02_GDP_Projections.pdf) explains the GDP projections. [Brief 03](05_documentation/Brief_03_Annualized_Spending.pdf) explains the 5% real discount rate and gives a worked example. [PROJECT.md](PROJECT.md) documents the full procedure and verification status.

## Equivalent annual water supply and sanitation (WSS) spending

Middle estimates in billions of constant 2025 US dollars per year

| Economies | 2025–2030 | 2025–2040 | 2025–2050 |
|---|---:|---:|---:|
| All 132 with spending estimates | 174.38 | 200.69 | 221.33 |
| 112 also on the requirements roster with positive GDP | 151.71 | 175.12 | 193.58 |

The second row is a provisional subset of the first. Each amount is a constant annual payment with the same present value as the projected spending over the indicated period. The [summary CSV](04_outputs/03_annualized_spending_summary.csv) also reports lower and upper estimates, broader water spending and GDP shares. Requirements and gaps remain for the next stage.

## Data and documentation

| Dataset | Coverage | Documentation |
|---|---|---|
| [2025 spending baseline](03_intermediate/country_master.dta) | 151 economies, 132 with spending estimates | [Phase 1 dictionary](05_documentation/country_master_dictionary.xlsx) |
| [Annual GDP projections](03_intermediate/02_gdp_projections.dta) | 150 complete paths, 151 rows, 168 variables | [GDP dictionary](05_documentation/02_gdp_dictionary.md) and [country audit](04_outputs/02_gdp_imputation_audit.csv) |
| [Peer statistics](03_intermediate/02_gdp_peer_statistics.dta) | 22 groups, five periods | [Summary CSV](04_outputs/02_gdp_peer_summary.csv) and [sensitivity results](04_outputs/02_gdp_sensitivity.csv) |
| [Equivalent annual GDP and spending](03_intermediate/03_annualized_spending.dta) | 151 rows, 82 variables, 54 spending estimates per covered economy | [Dictionary](05_documentation/03_annualized_spending_dictionary.csv) and [editable Brief 03](05_documentation/Brief_03_Annualized_Spending.docx) |

## Rebuild the results

Set the Stata working directory to the repository root. Open [Beyond_SDGs.stpr](Beyond_SDGs.stpr) to browse the project or run all three phases in Stata 16 or later.

```stata
do master.do
```

The master reads only the two files under `01_raw`. It replaces generated datasets, CSV results and local run logs. The packaged outputs were generated and independently [checked in Python](06_logs/release_checks.txt). The Stata scripts have not been run in a native Stata installation.
