/*******************************************************************************
 01B  |  Recalculate 2025 USD spending and rebuild the sample indicators
 Input in memory from 01A. Output in memory for 01C.

 The dashboard measures shares in PERCENTAGE POINTS of GDP. For instance,
 0.25 means 0.25 percent. Each 2025 amount equals GDP times that share / 100.
 Retain every percentage and generate its corresponding lev_ variable anew
 in double precision. Each sector has 3 components and 3 bounds.
 Water is the broad sector. WSS is its water supply and sanitation component.
 Do not add these two series together.

 The master workbook takes precedence for all 150 economies with GDP.
 This replaces dashboard carry-forwards for AFG, BHS and LBN. There are no
 country overrides, alternative GDP amounts or imported lev_ values here.
 No price conversion, projection, annualization or discounting is performed.
*******************************************************************************/
version 16.0
isid iso3
local ordered
foreach s in water wss {
    local sector "Water"
    if "`s'" == "wss" local sector "WSS"
    foreach c in te ce re {
        local component "total"
        if "`c'" == "ce" local component "capital"
        if "`c'" == "re" local component "recurrent"
        foreach b in lower middle upper {
            local v `c'_`s'_`b'
            confirm new variable lev_`v'
            generate double lev_`v' = gdp2025_usd * `v' / 100               ///
                if !missing(gdp2025_usd, `v') & gdp2025_usd > 0
            label variable `v' "`sector' `component' spending, `b' (% of GDP)"
            label variable lev_`v' "`sector' `component' spending, `b' (2025 USD)"
            format `v' %12.7f
            format lev_`v' %21.2fc
            local ordered `ordered' `v' lev_`v'
        }
    }
}

* Rebuild the samples from actual inputs. Missing GDP is not a positive number
* for eligibility. Do not require government expenditure for a GDP comparison.
* The overlap is provisional until the costing inputs are checked separately.
generate byte sample_requirements_gdp = sample_requirements_roster == 1   ///
    & !missing(gdp2025_usd) & gdp2025_usd > 0
generate byte sample_water = !missing(lev_te_water_lower, lev_te_water_middle, lev_te_water_upper)
generate byte sample_spending = !missing(lev_te_wss_lower, lev_te_wss_middle, lev_te_wss_upper)
generate byte sample_gap = sample_requirements_gdp == 1 & sample_spending == 1

* Use the existing dashboard source codes. An available estimate can be modeled.
* Region-by-income values are already in the dashboard and are not imputed here.
label define yes_no 0 "No" 1 "Yes", replace
label define source_method 1 "Model" 2 "Region by income" 3 "Income"       ///
    4 "Region" 5 "All economies", replace
label values lldc ldc sids fcv27 fragility27 fcs26 hipc boost soe_is_own    ///
    sample_requirements_roster sample_requirements_gdp sample_water        ///
    sample_spending sample_gap yes_no
label values src_te_water src_ce_water src_re_water src_te_watersan        ///
    src_ce_watersan src_re_watersan source_method

label data "Beyond the SDGs | Water and WSS spending in 2025"
label variable iso3 "Three-letter economy code"
label variable countryname "Country or economy"
label variable wbregion "World Bank region code, FY2027"
label variable wbsubregion "Sub-Saharan Africa subdivision, AFE or AFW"
label variable income "World Bank income group, November 2026"
label variable lending "World Bank lending group, FY2027"
label variable sdgregion "UN SDG reporting region"
label variable lldc "Landlocked developing country"
label variable ldc "Least developed country"
label variable sids "Small island developing state"
label variable fcv27 "Public FCV list, FY2027"
label variable fragility27 "Institutional fragility, FY2027"
label variable fcs26 "Fragile and conflict-affected situations, FY2026"
label variable hipc "Heavily indebted poor country"
label variable hipc_stage "HIPC status"
label variable waterstress "Water stress, SDG 6.4.2 (fraction, 1 = 100%)"
label variable waterstress_cat "FAO water stress class"
label variable waterstress_year "Year of the latest water stress estimate"
label variable waterstress_status "FAO observation status"
label variable gdp2025_usd "Agreed 2025 GDP (current USD)"
label variable gdpsrc2025 "Source of agreed 2025 GDP"
label variable pop2025 "Dashboard population in 2025 (people)"
label variable govexp_pctgdp "General government expenditure, 2013-2024 mean (% of GDP)"
label variable boost "BOOST country indicator"
label variable soe_share "SOE share used for estimation (fraction)"
label variable soe_is_own "Uses the country's own SOE share"
label variable src_te_water "Water total spending method"
label variable src_ce_water "Water capital spending method"
label variable src_re_water "Water recurrent spending method"
label variable src_te_watersan "WSS total spending method"
label variable src_ce_watersan "WSS capital spending method"
label variable src_re_watersan "WSS recurrent spending method"
label variable sample_requirements_roster "On the requirements roster"
label variable sample_requirements_gdp "Requirements roster with positive 2025 GDP"
label variable sample_water "All three 2025 water spending totals available"
label variable sample_spending "All three 2025 WSS spending totals available"
label variable sample_gap "Provisional overlap of requirements with GDP and WSS spending"

format gdp2025_usd %23.2fc
format pop2025 %16.0fc
format waterstress soe_share %10.6f
format govexp_pctgdp %10.4f
format waterstress_year %8.0f

* Final allowlist. Pair each share with its new USD equivalent for inspection.
local ids iso3 countryname wbregion wbsubregion income lending sdgregion
local groups lldc ldc sids fcv27 fragility27 fcs26 hipc hipc_stage
local stress waterstress waterstress_cat waterstress_year waterstress_status
local macrovars gdp2025_usd gdpsrc2025 pop2025 govexp_pctgdp
local samples sample_requirements_roster sample_requirements_gdp sample_water sample_spending sample_gap
local methods boost soe_share soe_is_own src_te_water src_ce_water src_re_water ///
    src_te_watersan src_ce_watersan src_re_watersan
local final `ids' `groups' `stress' `macrovars' `samples' `methods' `ordered'
keep `final'
order `final'
sort iso3
