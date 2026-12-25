/*******************************************************************************
 Beyond the SDGs  |  Spending, GDP, population, requirements and WSS gaps
 Master run file  |  25 December 2026  |  Stata 16 or later

 From the extracted project folder, run     do master.do
 From elsewhere, supply the project folder as a quoted argument after the do-file.
 Example     do "D:/Beyond_SDGs/master.do" "D:/Beyond_SDGs"

 Phase 1 builds and validates the baseline. Phase 2 reads the saved country
 file and the original growth inputs. Phase 3 annualizes GDP and spending.
 Phase 4 merges the country outputs, annual UN population and sample flags.
 Phase 5 replicates the original costs and annualizes two revised scenarios.
 Phase 6 decomposes requirements and compares annual spending and costs.
 Any failed check stops the run in its own phase.
 Check PROJECT.md for the source versions. No external packages required.
*******************************************************************************/
version 16.0
args root
if `"`root'"' == "" local root "."

confirm file "`root'/01_raw/Beyond_SDGs_Country_Groups_2026_12_06.xlsx"
confirm file "`root'/01_raw/dashboard_country.dta"
confirm file "`root'/02_dofiles/01a_merge_inputs.do"
confirm file "`root'/02_dofiles/01b_rebuild_levels.do"
confirm file "`root'/02_dofiles/01c_validate_baseline.do"
confirm file "`root'/02_dofiles/02_gdp_projections.do"
confirm file "`root'/02_dofiles/03_annualize_spending.do"
confirm file "`root'/02_dofiles/04_consolidate_population.do"
confirm file "`root'/01_raw/WUP2025-F01-Degree-of-Urbanization_Pop_by_category.xlsx"
confirm file "`root'/01_raw/WUP2025-F14-National-Definitions_Pop_by_category.xlsx"
confirm file "`root'/Global WASH Cost Estimates, 08Dec2026.xlsx"
confirm file "`root'/02_dofiles/05a_extract_requirements.do"
confirm file "`root'/02_dofiles/05b_replicate_requirements.do"
confirm file "`root'/02_dofiles/05c_annualize_requirements.do"
confirm file "`root'/02_dofiles/05d_merge_validate.do"
confirm file "`root'/02_dofiles/06a_decompose_requirements.do"
confirm file "`root'/02_dofiles/06b_lifecycle_costs.do"
confirm file "`root'/02_dofiles/06c_normalize_indicators.do"
confirm file "`root'/02_dofiles/06d_spending_gaps.do"
confirm file "`root'/02_dofiles/06e_validate_export.do"
capture mkdir "`root'/03_intermediate"
capture mkdir "`root'/04_outputs"
capture mkdir "`root'/06_logs"

* Preserve the user's open dataset. Only this run's named log is closed.
tempname runlog
preserve
log using "`root'/06_logs/stage1.log", name(`runlog') text replace
capture noisily {
    display as text "Stage 1A    Assemble countries, 2025 GDP and spending shares"
    do "`root'/02_dofiles/01a_merge_inputs.do" "`root'"

    display as text "Stage 1B    Recalculate 2025 water and WSS amounts"
    do "`root'/02_dofiles/01b_rebuild_levels.do"

    display as text "Stage 1C    Verify coverage, units, bounds and accounting identities"
    do "`root'/02_dofiles/01c_validate_baseline.do"

    sort iso3
    save "`root'/03_intermediate/country_master.dta", replace
    display as result "Stage 1 complete. Saved 03_intermediate/country_master.dta"
}
local rc = _rc
if `rc' != 0 display as error "Run stopped. See 06_logs/stage1.log for the failed step."
log close `runlog'
if `rc' == 0 {
    log using "`root'/06_logs/stage2.log", name(`runlog') text replace
    capture noisily do "`root'/02_dofiles/02_gdp_projections.do" "`root'"
    local rc = _rc
    if `rc' != 0 display as error "Run stopped. See 06_logs/stage2.log for the failed step."
    log close `runlog'
}
if `rc' == 0 {
    log using "`root'/06_logs/stage3.log", name(`runlog') text replace
    display as text "Stage 3    Equivalent annual GDP and spending for 2030, 2040 and 2050"
    capture noisily do "`root'/02_dofiles/03_annualize_spending.do" "`root'"
    local rc = _rc
    if `rc' != 0 display as error "Run stopped. See 06_logs/stage3.log for the failed step."
    log close `runlog'
}
if `rc' == 0 {
    log using "`root'/06_logs/stage4.log", name(`runlog') text replace
    display as text "Stage 4    Consolidate the country master and UN populations, 2024-2050"
    capture noisily do "`root'/02_dofiles/04_consolidate_population.do" "`root'"
    local rc = _rc
    if `rc' != 0 display as error "Run stopped. See 06_logs/stage4.log for the failed step."
    log close `runlog'
}
if `rc' == 0 {
    log using "`root'/06_logs/stage5.log", name(`runlog') text replace
    capture noisily {
        display as text "Stage 5    Annual requirements for water, sanitation and hygiene"
        do "`root'/02_dofiles/05a_extract_requirements.do" "`root'"
        do "`root'/02_dofiles/05b_replicate_requirements.do" "`root'"
        do "`root'/02_dofiles/05c_annualize_requirements.do" "`root'"
        do "`root'/02_dofiles/05d_merge_validate.do" "`root'"
    }
    local rc = _rc
    if `rc' != 0 display as error "Run stopped. See 06_logs/stage5.log for the failed step."
    log close `runlog'
}
if `rc' == 0 {
    log using "`root'/06_logs/stage6.log", name(`runlog') text replace
    capture noisily {
        display as text "Stage 6    Cost components, denominators and annual WSS spending gaps"
        do "`root'/02_dofiles/06a_decompose_requirements.do" "`root'"
        do "`root'/02_dofiles/06b_lifecycle_costs.do" "`root'"
        do "`root'/02_dofiles/06c_normalize_indicators.do" "`root'"
        do "`root'/02_dofiles/06d_spending_gaps.do" "`root'"
        do "`root'/02_dofiles/06e_validate_export.do" "`root'"
    }
    local rc = _rc
    if `rc' != 0 display as error "Run stopped. See 06_logs/stage6.log for the failed step."
    log close `runlog'
}
restore
if `rc' != 0 exit `rc'
