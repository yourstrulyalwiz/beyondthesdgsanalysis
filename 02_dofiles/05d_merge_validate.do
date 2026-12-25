/*******************************************************************************
 Phase 5D   One country merge, accounting tests and coverage audit.
 Keep 151 economies. Leave all cost fields missing for the 20 without inputs.
 Do not reuse the historical 112-country Phase 3 flag for comparisons.
*******************************************************************************/
version 16.0
args root
if `"`root'"' == "" local root "."
local mid "`root'/03_intermediate"
use "`mid'/04_master_population.dta", clear
isid iso3
assert c(k)==427 & _N==151
unab old : _all
merge 1:1 iso3 using "`mid'/05b_requirements_revised.dta", assert(master match) generate(_p5)
assert (_p5==3)==sample_req_raw
assert guy_report==sample_req_main if sample_req_raw
assert req_f01_fix==pop_guy_diff if sample_req_raw
assert missing(guy_row) if !sample_req_raw
assert sample_req_main==(sample_req_raw & iso3!="CRI")
assert sample_req_main_gdp==(sample_req_main & iso3!="PRK")
assert sample_gap_main==(sample_req_main_gdp & sample_spending)
assert sample_gap_main if iso3=="GNB"
assert !sample_gap_main & !sample_spending & sample_req_main if iso3=="BLR"
assert !sample_req_main & sample_req_raw & sample_spending if iso3=="CRI"
assert sample_req_main & missing(gdp2025_usd) & !sample_spending if iso3=="PRK"
drop _p5
assert c(k)==1929 & _N==151
local sizes 131 130 129 132 111
local i 0
foreach f in sample_req_raw sample_req_main sample_req_main_gdp sample_spending sample_gap_main {
    local ++i
    local expected : word `i' of `sizes'
    quietly count if `f'==1
    assert r(N)==`expected'
}
quietly count if req_cov_flags>0 & sample_gap_main
assert r(N)==7
quietly count if req_year_flag==1 & sample_req_main
assert r(N)==31
foreach v of varlist guy_basic_* guy_sm_* req_eq_* req_prog_* {
    assert missing(`v')==!sample_req_raw
}
foreach y in 2030 2040 2050 {
    quietly count if req_water_low`y'==1 & sample_req_main
    assert r(N)==(`y'-2020)/5
    foreach p in guy req_eq req_prog {
        foreach a in r u n {
            assert abs(`p'_sm_`y'_`a'_s-`p'_basic_`y'_`a'_s-`p'_sm_`y'_`a'_si)<.01 if sample_req_raw
            assert abs(`p'_sm_`y'_`a'_h-`p'_basic_`y'_`a'_h)<.01 if sample_req_raw
        }
        foreach lv in basic sm {
            local v `p'_`lv'_`y'_n
            assert abs(`v'_wss-`v'_w-`v'_s)<.01 if sample_req_raw
            assert abs(`v'_wash-`v'_wss-`v'_h)<.01 if sample_req_raw
        }
    }
    foreach lv in basic sm {
        foreach t in cn ce oe {
            assert abs(req_eq_`lv'_`y'_n_wash_`t'-req_prog_`lv'_`y'_n_wash_`t')<.01 if sample_req_raw
        }
        assert req_prog_`lv'_`y'_n_wss<=req_eq_`lv'_`y'_n_wss+.01 if sample_req_raw
        assert abs(guy_`lv'_`y'_u_s_on-req_eq_`lv'_`y'_u_s_on-.5*guy_basic_`y'_u_s_on)<.01 ///
            if sample_req_raw & iso3!="BLR"
        assert abs(guy_`lv'_`y'_u_h_on*.5-req_eq_`lv'_`y'_u_h_on)<.01 ///
            if sample_req_raw & iso3!="BLR"
    }
}
* Independently cross-check the published release benchmarks, USD billions.
local original 359.04 346.61 353.72 976.07 843.19 836.00
local equal 347.79 329.09 330.46 964.82 825.67 812.73
local progressive 346.94 325.53 322.91 959.42 807.14 777.24
local j 0
foreach lv in basic sm {
    foreach y in 2030 2040 2050 {
        local ++j
        foreach p in guy req_eq req_prog {
            local series=cond("`p'"=="guy","original",cond("`p'"=="req_eq","equal","progressive"))
            local goal : word `j' of ``series''
            quietly summarize `p'_`lv'_`y'_n_wss if sample_gap_main, meanonly
            assert r(N)==111 & abs(r(sum)/1e9-`goal')<.005
        }
    }
}
sort iso3
isid iso3
order `old'
cf `old' using "`mid'/04_master_population.dta"
label data "Beyond the SDGs - Phase 5 master, annual requirements in 2025 USD"
save "`mid'/05_master_requirements.dta", replace
keep iso3 countryname sample_req_raw sample_req_main sample_req_main_gdp sample_spending ///
    sample_gap_main guy_row guy_report req_f01_fix req_yr_* req_year_flag req_cov_* ///
    req_bcc_blank req_water_low*
order iso3 countryname sample_req_raw sample_req_main sample_req_main_gdp sample_spending ///
    sample_gap_main guy_row guy_report req_f01_fix req_yr_* req_year_flag req_cov_* ///
    req_bcc_blank req_water_low*
export delimited using "`root'/04_outputs/05_methodological_flags.csv", nolabel replace
use "`mid'/05_master_requirements.dta", clear
display as result "Phase 5 complete. Verified 151 countries, 131 cost inputs and 111 matched economies."
