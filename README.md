# Beyond the SDGs

This project builds a 2025 baseline for water and water supply and sanitation (WSS) spending, then projects real GDP to 2050 in constant 2025 US dollars. Both phases use wide Stata datasets with one row per economy.

Start with [Brief 02](05_documentation/Brief_02_GDP_Projections.pdf) for the GDP methodology, the 22 region and income groups, and the 13 initially incomplete country paths. See [PROJECT.md](PROJECT.md) for the full procedure and verification status.

| Dataset | Coverage | Documentation |
|---|---|---|
| [2025 spending baseline](03_intermediate/country_master.dta) | 151 economies, 132 with spending estimates | [Phase 1 dictionary](05_documentation/country_master_dictionary.xlsx) |
| [Annual GDP projections](03_intermediate/02_gdp_projections.dta) | 150 complete paths, 151 rows, 168 variables | [GDP dictionary](05_documentation/02_gdp_dictionary.md) and [country audit](04_outputs/02_gdp_imputation_audit.csv) |
| [Peer statistics](03_intermediate/02_gdp_peer_statistics.dta) | 22 groups, five periods | [Summary CSV](04_outputs/02_gdp_peer_summary.csv) and [sensitivity results](04_outputs/02_gdp_sensitivity.csv) |

Set the Stata working directory to the repository root. Open [Beyond_SDGs.stpr](Beyond_SDGs.stpr) to browse the project or run both phases in Stata 16 or later.

```stata
do master.do
```

The master reads only the two files under `01_raw`. It replaces generated datasets, CSV results and local run logs. The packaged outputs have been independently checked in Python. The Stata scripts have not been run in a native Stata installation.
