/*******************************************************************************
 Phase 4   Consolidate population and the three earlier country files
 Stata 16+, built-in commands. Run from the repository root:
     do 02_dofiles/04_consolidate_population.do
 Or supply the root directory as the first argument. Standalone use replaces
 the current data in memory. master.do preserves them and writes stage4.log.

 See Brief 04 and PROJECT.md for UN DESA WUP 2025 files F01 and F14.
 All population levels are people at mid-year. No GDP, spending, cost,
 growth, annuity, per capita or gap amounts are calculated here.
*******************************************************************************/
version 16.0
args root
if `"`root'"' == "" local root "."
local raw "`root'/01_raw"
local mid "`root'/03_intermediate"
local out "`root'/04_outputs"
local F01 "`raw'/WUP2025-F01-Degree-of-Urbanization_Pop_by_category.xlsx"
local F14 "`raw'/WUP2025-F14-National-Definitions_Pop_by_category.xlsx"
local groups "`raw'/Beyond_SDGs_Country_Groups_2026_12_06.xlsx"
local guy "`root'/Global WASH Cost Estimates, 08Dec2026.xlsx"
local years 2024 2030 2035 2040 2045 2050
confirm file "`F01'"
confirm file "`F14'"
confirm file "`groups'"
confirm file "`guy'"
capture mkdir "`out'"
tempfile assembled ids cost report history unpart checkpoints audit roster

* A. Take the union of previous fields. With update, code 4 would fill a
* missing value and 5 signals a conflict. Both must stop this build.
use "`mid'/country_master.dta", clear
isid iso3
assert _N == 151
rename pop2025 pop_wdi2025
label variable pop_wdi2025 "Dashboard population in 2025 (WDI, people)"
foreach file in 02_gdp_projections 03_annualized_spending {
    merge 1:1 iso3 using "`mid'/`file'.dta", update generate(_link)
    assert _link == 3
    drop _link
}
isid iso3
assert _N == 151 & c(k) == 286
assert missing(pop_wdi2025) == !sample_spending
assert pop_wdi2025 > 0 if sample_spending
assert gdp_unresolved == (iso3 == "PRK")
assert sample_gap == sample_spending * sample_requirements_gdp
unab inherited : _all
sort iso3
save "`assembled'", replace
keep iso3
save "`ids'", replace

* B. Direct UN levels, including 2024 for the cost-model cross-check.
* Row 1 has text year labels and row 2 begins the data. Skip all aggregates
* and other non-project economies before converting thousands into people.
local xcols CG CH CI CJ CK CL CM CN CO CP CQ CR CS CT CU CV CW CX CY CZ DA DB DC DD DE DF DG
local map
local y 2024
foreach x of local xcols {
    local map `map' p`y'=`x'
    local ++y
}
local ordered
foreach stub in pop pop_rur pop_urb pop_rur_nat pop_urb_nat checktotal {
    local book "`F01'"
    local tag "F01"
    if inlist("`stub'","pop_rur_nat","pop_urb_nat","checktotal") {
        local book "`F14'"
        local tag "F14"
    }
    local tab "Total"
    if inlist("`stub'","pop_rur","pop_rur_nat") local tab "Rural"
    if "`stub'" == "pop_urb" local tab "Cities and Towns"
    if "`stub'" == "pop_urb_nat" local tab "Urban"

    * Check that a changed source layout cannot silently shift the years.
    import excel code=E `map' using "`book'", sheet("`tab'") cellrange(A1:DG1) allstring clear
    assert strtrim(code) == "ISO3_Code"
    forvalues y = 2024/2050 {
        assert strtrim(p`y') == "`y'"
    }
    import excel iso3=E `map' using "`book'", sheet("`tab'") cellrange(A2:DG328) clear
    replace iso3 = upper(strtrim(iso3))
    drop if missing(iso3)
    isid iso3
    merge 1:1 iso3 using "`ids'", assert(master match) keep(match) nogen
    assert _N == 151
    forvalues y = 2024/2050 {
        capture confirm string variable p`y'
        if !_rc {
            destring p`y', replace
        }
        confirm numeric variable p`y'
        assert p`y' >= 0 & !missing(p`y')
        generate long `stub'`y' = round(1000 * p`y', 1)
        assert !missing(`stub'`y')
        label variable `stub'`y' "UN WUP 2025 `tag' - `tab', `y' (people)"
        format `stub'`y' %16.0fc
        if "`stub'" != "checktotal" local ordered `ordered' `stub'`y'
        drop p`y'
    }
    save "`unpart'", replace
    use "`assembled'", clear
    merge 1:1 iso3 using "`unpart'", assert(match) nogen
    save "`assembled'", replace
}

generate byte years_verified = 0
forvalues y = 2024/2050 {
    assert pop`y' > 0 & !missing(pop`y')
    assert pop`y' == checktotal`y'
    assert pop`y' == pop_rur`y' + pop_urb`y'
    assert pop`y' == pop_rur_nat`y' + pop_urb_nat`y'
    replace years_verified = years_verified + 1
}
drop checktotal*
generate byte sample_population = (years_verified == 27)
assert sample_population == 1
save "`assembled'", replace

* C. Reconcile the December rosters. Excel L, M and R are historical flags.
* Guy's two report flags (N and AA) agree and exclude only Costa Rica.
import excel iso3=B excel_req=L excel_spending=M excel_joint=R                ///
    using "`groups'", sheet("Countries") cellrange(A8:R158) clear
replace iso3 = upper(strtrim(iso3))
isid iso3
foreach v in excel_req excel_spending excel_joint {
    capture confirm string variable `v'
    if !_rc {
        destring `v', replace
    }
    assert inlist(`v',0,1)
}
save "`history'", replace

import excel iso3=B wb_flag=N sdg_flag=AA using "`guy'",                   ///
    sheet("S3_Country") cellrange(A6:AA136) clear
replace iso3 = upper(strtrim(iso3))
isid iso3
assert _N == 131
foreach v in wb_flag sdg_flag {
    capture confirm string variable `v'
    if !_rc {
        destring `v', replace
    }
    assert inlist(`v',0,1)
}
assert wb_flag == sdg_flag & wb_flag == (iso3 != "CRI")
save "`report'", replace

* Both UN tabs in Guy's workbook omit ISO3. Enforce exact row and name
* alignment with Cost Algorithms before using its country codes.
import excel cost_name=A iso3=B ar2024=L ar2030=M ar2035=N ar2040=O         ///
    ar2045=P ar2050=Q au2024=R au2030=S au2035=T au2040=U au2045=V au2050=W ///
    using "`guy'", sheet("Cost Algorithms") cellrange(A6:W136) clear
generate int source_row = _n
replace iso3 = upper(strtrim(iso3))
isid iso3
assert _N == 131 & !missing(cost_name)
merge 1:1 iso3 using "`report'", assert(match) nogen
save "`cost'", replace
foreach tag in F01 F14 {
    local tab "UN Pop 2025"
    if "`tag'" == "F14" local tab "UN Pop 2024"
    import excel tab_name=A `tag'r2024=B `tag'r2030=C `tag'r2035=D         ///
        `tag'r2040=E `tag'r2045=F `tag'r2050=G `tag'u2024=H `tag'u2030=I    ///
        `tag'u2035=J `tag'u2040=K `tag'u2045=L `tag'u2050=M                 ///
        using "`guy'", sheet("`tab'") cellrange(A2:M132) clear
    generate int source_row = _n
    merge 1:1 source_row using "`cost'", assert(match) nogen
    assert strtrim(tab_name) == strtrim(cost_name)
    drop tab_name
    save "`cost'", replace
}
foreach y of local years {
    foreach x in ar au F01r F01u F14r F14u {
        capture confirm string variable `x'`y'
        if !_rc {
            destring `x'`y', replace
        }
        confirm numeric variable `x'`y'
        generate long people = round(1000 * `x'`y', 1)
        drop `x'`y'
        rename people `x'`y'
    }
    assert ar`y' == F01r`y' & au`y' == F01u`y'
}
assert source_row == 9 if iso3 == "BLR"
save "`checkpoints'", replace

* D. Keep all 151 rows. UN data supply every person count. Never copy
* a workbook benchmark, use a peer, or turn an absent spending row into 0.
use "`assembled'", clear
merge 1:1 iso3 using "`history'", assert(match) nogen
merge 1:1 iso3 using "`checkpoints'", assert(master match) generate(_link)
generate byte sample_req_raw = _link == 3
generate byte sample_req_main = sample_req_raw & wb_flag == 1
generate byte sample_req_main_gdp = sample_req_main & !missing(gdp2025_usd) & gdp2025_usd > 0
generate byte sample_gap_main = sample_req_main_gdp & sample_spending
assert sample_req_raw == excel_req & sample_req_raw == sample_requirements_roster
assert sample_req_main == (sample_req_raw & iso3 != "CRI")
assert sample_req_main_gdp == (sample_req_main & iso3 != "PRK")
assert sample_req_main | sample_spending
assert sample_spending == (excel_spending | iso3 == "GNB")
assert sample_gap == (excel_joint | iso3 == "GNB")
assert sample_gap_main == (sample_gap & iso3 != "CRI")
assert sample_gap_main - excel_joint == (iso3 == "GNB") - (iso3 == "CRI")
assert !sample_spending & sample_req_main & !sample_req_main_gdp if iso3 == "PRK"

* Compare 131 x 2 areas x 6 benchmarks separately under each definition.
* The first five Belarus urban entries are the next benchmark. The sixth
* is blank. Verify the shift and retain the official F01 series for all years.
generate byte guy_f01_match = 0 if sample_req_raw
generate byte guy_f14_match = 0 if sample_req_raw
local auditcols
local prev
foreach y of local years {
    assert F01r`y' == pop_rur`y' if sample_req_raw
    assert F01u`y' == pop_urb`y' if sample_req_raw & iso3 != "BLR"
    assert F14r`y' == pop_rur_nat`y' & F14u`y' == pop_urb_nat`y' if sample_req_raw
    if "`prev'" != "" {
        assert guy_urb`prev' == pop_urb`y' if iso3 == "BLR"
    }
    local prev `y'
    replace guy_f01_match = guy_f01_match + (F01r`y' == pop_rur`y') +      ///
        (F01u`y' == pop_urb`y') if sample_req_raw
    replace guy_f14_match = guy_f14_match + (F14r`y' == pop_rur_nat`y') +  ///
        (F14u`y' == pop_urb_nat`y') if sample_req_raw
    rename F01u`y' guy_urb`y'
    local auditcols `auditcols' guy_urb`y' pop_urb`y'
}
assert missing(guy_urb2050) & pop_urb2050 == 6083446 if iso3 == "BLR"
assert guy_f01_match == cond(iso3 == "BLR",6,12) & guy_f14_match == 12 if sample_req_raw
generate byte pop_guy_diff = (guy_f01_match < 12) if sample_req_raw
assert pop_guy_diff == (iso3 == "BLR") if sample_req_raw

local flags sample_population sample_req_raw sample_req_main sample_req_main_gdp sample_gap_main
local expected 151 131 130 129 111 132 112 111
local j 0
foreach flag in `flags' sample_spending sample_gap excel_joint {
    local ++j
    local n : word `j' of `expected'
    quietly count if `flag' == 1
    assert r(N) == `n'
}
label define pop_yesno 0 "No" 1 "Yes", replace
label values `flags' pop_guy_diff pop_yesno
label variable sample_population   "Both UN definitions complete for all 27 mid-years"
label variable sample_req_raw      "On the December 8 cost input roster"
label variable sample_req_main     "Included by both December 8 reporting flags"
label variable sample_req_main_gdp "Reported cost roster with positive project GDP in 2025"
label variable sample_gap_main     "Reported cost roster with project GDP and WSS spending"
label variable pop_guy_diff        "Guy F01 inputs differ from UN (missing outside cost roster)"

* E. Separate comparisons from the operational population series.
* A positive difference means WDI exceeds UN. The threshold is diagnostic.
generate double wdi_minus_un = pop_wdi2025 - pop2025
generate double wdi_diff_pct = 100 * wdi_minus_un / pop2025
generate byte wdi_ge_1pct = abs(wdi_diff_pct) >= 1 if !missing(wdi_diff_pct)
assert missing(wdi_ge_1pct) == !sample_spending
quietly count if wdi_ge_1pct == 1
assert r(N) == 22
quietly count if wdi_ge_1pct == 1 & sample_gap_main
assert r(N) == 12
generate str14 coverage = cond(sample_gap_main,"Matched",cond(sample_req_main,"Cost only","Spending only"))
generate str8 joint_change = cond(sample_gap_main == excel_joint,"Same",cond(sample_gap_main,"Enters","Leaves"))
local auditvars iso3 countryname years_verified pop_wdi2025 pop2025 wdi_minus_un wdi_diff_pct wdi_ge_1pct sample_req_raw guy_f01_match guy_f14_match pop_guy_diff `auditcols'
local rostervars iso3 countryname excel_req excel_spending excel_joint sample_requirements_roster sample_requirements_gdp sample_spending sample_gap sample_population sample_req_raw sample_req_main sample_req_main_gdp sample_gap_main coverage joint_change
sort iso3
save "`audit'", replace

keep `rostervars'
order `rostervars'
save "`roster'", replace
use "`audit'", clear
keep `inherited' `ordered' `flags' pop_guy_diff
order `inherited' `ordered' `flags' pop_guy_diff
isid iso3
assert _N == 151 & c(k) == 427
sort iso3
label data "Beyond the SDGs - country master with UN population, 2024-2050"
save "`mid'/04_master_population.dta", replace
use "`audit'", clear
keep `auditvars'
order `auditvars'
export delimited using "`out'/04_population_validation.csv", nolabel replace
use "`roster'", clear
export delimited using "`out'/04_sample_reconciliation.csv", nolabel replace
use "`mid'/04_master_population.dta", clear
display as result "Phase 4 verified 151 economies, 4,077 country-years and 111 joint members."
