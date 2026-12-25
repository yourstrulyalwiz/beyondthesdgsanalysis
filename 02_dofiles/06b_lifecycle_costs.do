/*******************************************************************************
 Phase 6B   New, existing and combined annual requirements by service and area.
 Fixed direct capital support (10.5%), direct/indirect recurrent support
 (20% and 13%). No financing charge or climate premium. One file per horizon.
*******************************************************************************/
version 16.0
args root
if `"`root'"' == "" local root "."
local mid "`root'/03_intermediate"
local ids iso3 countryname peer_region income_code sample_req_raw sample_req_main ///
    sample_req_main_gdp sample_spending sample_gap_main
local metrics bk bo base dc do io add ck co lc
local titles `""Base CapEx" "Base OpEx" "Base total" "Direct capital support" "Direct operating support" "Indirect operating support" "All support" "CapEx with support" "OpEx with support" "Lifecycle total""'
foreach y in 2030 2040 2050 {
    use `ids' b_*_`y'_* using "`mid'/06a_base.dta", clear
    isid iso3
    assert _N==151 & c(k)==249
    quietly foreach t in eq prog {
        foreach l in basic sm {
            foreach a in r u n {
                foreach s in w s h wss wash {
                    local z `t'_`l'_`y'_`a'_`s'
                    foreach scope in new old all {
                        local k `z'_`scope'
                        if "`scope'"=="all" {
                            generate double bk_`k'=bk_`z'_new+bk_`z'_old
                            generate double bo_`k'=bo_`z'_new+bo_`z'_old
                        }
                        else {
                            local q = cond("`scope'"=="new","n","e")
                            generate double bk_`k'=b_`z'_c`q'
                            generate double bo_`k'=b_`z'_o`q'
                        }
                        generate double base_`k'=bk_`k'+bo_`k'
                        generate double dc_`k'=.105*bk_`k'
                        generate double do_`k'=.20*bo_`k'
                        generate double io_`k'=.13*bo_`k'
                        generate double add_`k'=dc_`k'+do_`k'+io_`k'
                        generate double ck_`k'=bk_`k'+dc_`k'
                        generate double co_`k'=bo_`k'+do_`k'+io_`k'
                        generate double lc_`k'=ck_`k'+co_`k'
                        assert abs(lc_`k'-base_`k'-add_`k')<.01 if sample_req_raw
                        local i 0
                        foreach v in `metrics' {
                            local ++i
                            local title : word `i' of `titles'
                            label variable `v'_`k' "`title' `z' `scope'"
                            assert missing(`v'_`k')==!sample_req_raw
                            if "`scope'"=="all" {
                                assert abs(`v'_`k'-`v'_`z'_new-`v'_`z'_old)<.01 if sample_req_raw
                            }
                        }
                    }
                    drop b_`z'_*
                }
            }
        }
    }
    order `ids'
    assert c(k)==1809
    format bk_eq_basic_`y'_r_w_new-lc_prog_sm_`y'_n_wash_all %20.2fc
    sort iso3
    label data "Beyond the SDGs - Phase 6 `y' requirements, annual 2025 USD"
    save "`mid'/06_req_`y'_usd.dta", replace
}
