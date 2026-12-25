/*******************************************************************************
 Phase 6D   Annual national WSS amounts. Positive net means shortfall.
 Matched only. Never allocate spending between areas, service levels or cohorts.
 For each target, two cost bases x two O&M profiles x two pathways x three
 spending estimates. Apply the positive part before pooling countries.
*******************************************************************************/
version 16.0
args root
if `"`root'"' == "" local root "."
local mid "`root'/03_intermediate"
use "`mid'/06c_indicators.dta", clear
local labnet "Net gap"
local labpos "Positive shortfall"
local laboff "Spending above requirement"
local labcap "Capital gap"
local labrec "Recurrent gap"
foreach y in 2030 2040 2050 {
    local selected
    foreach t in eq prog {
        foreach l in basic sm {
            foreach v in bk bo base ck co lc {
                local selected `selected' `v'_`t'_`l'_`y'_n_wss_all
            }
        }
    }
    merge 1:1 iso3 using "`mid'/06_req_`y'_usd.dta", ///
        keepusing(`selected') assert(match) nogen
    quietly foreach t in eq prog {
        foreach l in basic sm {
            local req `t'_`l'_`y'_n_wss_all
            foreach c in base lc {
                local k=cond("`c'"=="base","b","c")
                foreach b in lo mid hi {
                    local bound=cond("`b'"=="lo","lower",cond("`b'"=="mid","middle","upper"))
                    local case `t'_`l'_`y'_`c'_`b'
                    local end `bound'_`y'
                    local need `c'_`req'
                    assert `need'>0 & !missing(`need') if sample_gap_main
                    generate double net_`case'=`need'-eaa_te_wss_`end' if sample_gap_main
                    generate double pos_`case'=max(0,net_`case') if !missing(net_`case')
                    generate double off_`case'=max(0,-net_`case') if !missing(net_`case')
                    generate double cap_`case'=`k'k_`req'-eaa_ce_wss_`end' if sample_gap_main
                    generate double rec_`case'=`k'o_`req'-eaa_re_wss_`end' if sample_gap_main
                    assert abs(net_`case'-pos_`case'+off_`case')<.01 if sample_gap_main
                    assert abs(net_`case'-cap_`case'-rec_`case')<.01 if sample_gap_main
                    foreach metric in net pos off cap rec {
                        local v `metric'_`case'
                        generate double `v'_pc=`v'/epop_n_`y'
                        generate double `v'_gdp=100*`v'/eaa_gdp_`y'
                        assert missing(`v')==!sample_gap_main
                        assert missing(`v'_pc)==!sample_gap_main & missing(`v'_gdp)==!sample_gap_main
                        label variable `v' "`lab`metric'', `case', 2025 USD/year"
                        label variable `v'_pc "`lab`metric'', `case', 2025 USD/person/year"
                        label variable `v'_gdp "`lab`metric'', `case', % of GDP"
                        order `v'_pc `v'_gdp, after(`v')
                        format `v' %20.2fc
                        format `v'_pc `v'_gdp %15.6fc
                    }
                    generate double cov_`case'=100*eaa_te_wss_`end'/`need' if sample_gap_main
                    assert missing(cov_`case')==!sample_gap_main
                    label variable cov_`case' "WSS spending as % of requirements, `case'"
                    format cov_`case' %15.6fc
                }
                local g net_`t'_`l'_`y'_`c'
                assert `g'_hi<=`g'_mid+.01 & `g'_mid<=`g'_lo+.01 if sample_gap_main
            }
        }
    }
    drop `selected'
}
assert c(k)==1256 & _N==151
sort iso3
label data "Beyond the SDGs - Phase 6 all 72 WSS comparisons and ratios"
save "`mid'/06_gap_detail.dta", replace

* Carry every earlier field forward. Store the complete scenario set separately
* to keep this master within the 2,048-variable limit of Stata/BE.
local main
foreach y in 2030 2040 2050 {
    local main `main' epop_r_`y' epop_u_`y' epop_n_`y'
}
local main `main' zero_re_wss peer_wss
foreach l in basic sm {
    foreach y in 2030 2040 2050 {
        local z eq_`l'_`y'_lc_mid
        local main `main' net_`z' pos_`z' off_`z' cap_`z' rec_`z' cov_`z' ///
            net_`z'_pc net_`z'_gdp pos_`z'_pc pos_`z'_gdp net_eq_`l'_`y'_lc_lo ///
            net_eq_`l'_`y'_lc_hi net_eq_`l'_`y'_base_mid net_prog_`l'_`y'_lc_mid
    }
}
use "`mid'/05_master_requirements.dta", clear
unab old : _all
merge 1:1 iso3 using "`mid'/06_gap_detail.dta", keepusing(`main') assert(match) nogen
order `old' `main'
sort iso3
assert _N==151 & c(k)==2024
cf `old' using "`mid'/05_master_requirements.dta"
label data "Beyond the SDGs - Phase 6 country master with annual WSS gaps"
save "`mid'/06_master_gaps.dta", replace
local ids iso3 countryname peer_region income_code sample_req_raw sample_req_main ///
    sample_req_main_gdp sample_spending sample_gap_main gdp_imputed_ever ///
    gdp_single_peer req_cov_flags req_year_flag src_te_watersan src_ce_watersan src_re_watersan
export delimited `ids' `main' using "`root'/04_outputs/06_country_review.csv", nolabel replace
