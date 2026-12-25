# Phase 2 data dictionary

[Brief 02](Brief_02_GDP_Projections.pdf) explains the GDP projection method. [The Stata do-file](../02_dofiles/02_gdp_projections.do) creates the two wide datasets and three CSV outputs below. Decimal growth rates are fractions. For example, 0.04 means 4% growth. Phase 1 spending shares use percentage points, so 0.25 in a spending share means 0.25% of GDP.

## Wide GDP projections

[02_gdp_projections.dta](../03_intermediate/02_gdp_projections.dta) holds **151 rows and 168 variables**, keyed by `iso3`. Numeric missing values use the Stata missing value. Blank text means no applicable code. A zero growth rate is a valid observation. All 26 level columns store full US dollars at 2025 prices.

### Identifiers, sources and samples

| Field | Meaning |
|---|---|
| `iso3`, `countryname` | Economy code and name from Phase 1. Merge on the code. |
| `wbregion`, `wbsubregion` | FY2027 World Bank region and, for Sub-Saharan Africa, its subdivision. |
| `income`, `income_code` | November 2026 World Bank income group, as a name and code. LIC, LMIC, UMIC and HIC indicate low, lower-middle, upper-middle and high income. |
| `peer_region` | AFE or AFW for Sub-Saharan Africa, otherwise the original World Bank region code. This and `income_code` define the peer group. |
| `gdpsrc2025` | Source of the agreed 2025 GDP level. |
| `gdp_ssp_status` | Eligibility in column AQ. Only “Country series” is eligible. “Regional totals only” and “No series” do not supply national growth. |
| `sample_requirements_roster`, `sample_requirements_gdp` | Entry on the requirements roster (131), and membership with positive 2025 GDP (130). |
| `sample_water`, `sample_spending` | All three spending bounds available for water or WSS, respectively (132 each). |
| `sample_gap` | Provisional overlap of the requirements roster with positive GDP and WSS estimates (112). |

### Country flags

| Field | Meaning |
|---|---|
| `gdp_original_complete` | 1 for an unbroken national projection from 2025 through 2050 before substitutions (138 economies). |
| `gdp_imputed_ever` | 1 if at least one annual rate was replaced (12). |
| `gdp_imp_years` | Count of replaced annual rates, from 0 to 25. The sum is 198. |
| `gdp_first_fill`, `gdp_last_fill` | First and last years using a group rate. Both are missing when none was used. |
| `gdp_single_peer`, `gdp_sole_peer` | A replacement relies on a single eligible economy. Afghanistan and Syria both have flag 1 and code YEM. The code is blank otherwise. |
| `gdp_unresolved` | 1 for DPR Korea, which lacks a 2025 level and an eligible WEO peer. All its GDP levels and applied growth rates are missing. |

### Annual variables

Replace `YYYY` with a calendar year. Rates and flags begin in 2026. For each year, the original rate is the first choice. Only a missing original with a valid preceding level and peer mean triggers substitution.

| Name pattern | Meaning |
|---|---|
| `gdpYYYY_usd` | Level in 2025 US dollars. `gdp2025_usd` is the baseline. Subsequent levels equal the previous level times one plus the applied rate. |
| `gdp_growth_originalYYYY` | WEO national growth in 2026–2030, then the country-specific SSP2 CAGR for the five-year interval. An unavailable or ineligible original is missing. |
| `gdp_growth_appliedYYYY` | Rate actually used to produce that year’s GDP. Missing if the preceding GDP level is unavailable. |
| `gdp_growth_sourceYYYY` | Text code `WEO`, `SSP2`, `Peer` or `None`. A peer rate uses WEO through 2030 and SSP2 thereafter. |
| `gdp_imputedYYYY` | 1 if a peer rate was used that year. This switches back to 0 when national rates resume, even if the level reflects earlier fills. |

### Period variables

Replace `BBBB` with the period end year **2030, 2035, 2040, 2045 or 2050**. For instance, 2035 covers rates for 2031–2035. The suffix encodes the interval in the wide structure.

| Name pattern | Meaning |
|---|---|
| `gdp_cagrBBBB` | Original national compound annual growth rate eligible for the group mean. A missing value cannot contribute. |
| `gdp_growth_peerBBBB` | Equal-weight mean of eligible national CAGRs. It includes the economy's own CAGR when available, in which case the economy uses its national rate. |
| `gdp_peer_nBBBB` | Number of original CAGRs in the group and interval. Zero contributors means the mean is missing. |
| `gdp_nfillBBBB` | Number of years using the group rate in this interval. For Venezuela, `gdp_nfill2030` is 3. National WEO growth is available for 2026 and 2027. |

## Group statistics

[02_gdp_peer_statistics.dta](../03_intermediate/02_gdp_peer_statistics.dta) and [02_gdp_peer_summary.csv](../04_outputs/02_gdp_peer_summary.csv) each have 22 rows and 43 columns. The keys are `peer_region` and `income_code`. The field `group_size` counts all roster members. Each of the five periods has the eight columns below.

| Name pattern | Meaning |
|---|---|
| `nBBBB` | Number of eligible original national CAGRs. The group can contain additional countries with missing or ineligible rates. |
| `meanBBBB`, `medianBBBB` | Arithmetic mean and median of the eligible growth rates. Only the mean is used to fill gaps. |
| `sdBBBB` | Sample standard deviation of eligible CAGRs. Missing if fewer than two rates are available. Multiply by 100 to express in percentage points. |
| `minBBBB`, `maxBBBB` | Lowest and highest eligible CAGR. |
| `usersBBBB` | Number of economies that receive at least one substitution in that interval. |
| `yearsBBBB` | Total annual rates replaced in that interval across the group. |

A national growth rate can enter a period’s statistics even if the economy has no 2025 level. DPR Korea has eligible SSP2 ratios from 2031 onward. It is the only low-income economy in East Asia and Pacific in this release, so its national rates never fill another economy's GDP.

## Audit and sensitivity files

[02_gdp_imputation_audit.csv](../04_outputs/02_gdp_imputation_audit.csv) covers the 13 originally incomplete paths. It shows flags, benchmark levels, the original and group rates, counts and years filled. A populated group average alone does not imply substitution. Check `gdp_nfillBBBB`.

[02_gdp_sensitivity.csv](../04_outputs/02_gdp_sensitivity.csv) contains 100 recipient and peer combinations. Each row removes one peer from all intervals in which it contributed, holding national growth and baseline GDP fixed.

| Field | Meaning |
|---|---|
| `iso3`, `omitted_iso3`, `omitted_name` | Recipient, omitted economy’s code and name. |
| `usedBBBB` | 1 when the omitted economy contributed to a rate used by the recipient in the interval. |
| `gdp2050_usd`, `gdp2050_omit_usd` | Full and alternative GDP in 2050 in constant 2025 US dollars. |
| `change_fraction` | Alternative GDP divided by full GDP, minus one. Positive means the omission raises projected GDP. The alternative and change are blank for both Yemen exclusions. |

To connect the wide GDP series to spending shares in Stata, use a one-to-one merge.

```stata
use "03_intermediate/02_gdp_projections.dta", clear
merge 1:1 iso3 using "03_intermediate/country_master.dta", ///
    keepusing(te_water_lower te_water_middle te_water_upper ///
              te_wss_lower te_wss_middle te_wss_upper) assert(match) nogen
```

This merge leaves 151 rows. Phase 2 stops at GDP. Projecting annual spending, discounting and estimating gaps are later steps.
