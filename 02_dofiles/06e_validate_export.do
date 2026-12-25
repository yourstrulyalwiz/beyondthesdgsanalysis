/*******************************************************************************
 Phase 6E   Report costs on 130, GDP-compatible costs on 129 and WSS comparisons
 on 111 economies. Amounts are annual billions, populations are millions.
 Sum country positive gaps first. Group ratios are ratios of group sums.
*******************************************************************************/
version 16.0
args root
if `"`root'"' == "" local root "."
local mid "`root'/03_intermediate"
local out "`root'/04_outputs"
tempname req cmp
tempfile totals comparisons
use "`mid'/06_master_gaps.dta", clear
isid iso3
assert _N==151 & c(k)==2024
local i 0
local counts 131 130 129 132 111
foreach flag in sample_req_raw sample_req_main sample_req_main_gdp sample_spending sample_gap_main {
    local ++i
    local expected : word `i' of `counts'
    quietly count if `flag'
    assert r(N)==`expected'
}
assert sample_gap_main==(sample_req_main_gdp & sample_spending)
assert !sample_gap_main & sample_req_main & missing(gdp2025_usd) if iso3=="PRK"
assert !sample_gap_main & !sample_req_main & sample_spending if iso3=="CRI"
assert sample_gap_main if iso3=="GNB"
quietly count if sample_gap_main & zero_re_wss==1
assert r(N)==9
quietly count if sample_gap_main & peer_wss==1
assert r(N)==10
quietly count if sample_gap_main & gdp_imputed_ever
assert r(N)==5

* Check national cost totals, both area splits and all component partitions.
local metrics bk bo base dc do io add ck co lc
postfile `req' str8 sample int economies horizon str1 area str4 timing str5 pathway ///
    str4 service str3 scope double (pop_m gdp_bn bk_bn bo_bn base_bn dc_bn do_bn ///
    io_bn add_bn ck_bn co_bn lc_bn base_pc lc_pc base_gdp lc_gdp) using "`totals'", replace
tempname pop gdp
foreach v in `metrics' {
    tempname v`v'
}
foreach y in 2030 2040 2050 {
    use "`mid'/06_req_`y'_usd.dta", clear
    merge 1:1 iso3 using "`mid'/06c_indicators.dta", keepusing(eaa_gdp_`y' epop_r_`y' epop_u_`y' epop_n_`y') assert(match) nogen
    local controls
    foreach t in eq prog {
        foreach l in basic sm {
            foreach a in r u n {
                foreach s in w s h wss wash {
                    local controls `controls' req_`t'_`l'_`y'_`a'_`s'
                }
            }
        }
    }
    merge 1:1 iso3 using "`mid'/05_master_requirements.dta", keepusing(`controls') assert(match) nogen
    quietly foreach t in eq prog {
        foreach l in basic sm {
            local pre `t'_`l'_`y'
            foreach s in w s h wss wash {
                foreach a in r u n {
                    local k `pre'_`a'_`s'
                    assert abs(lc_`k'_all-req_`k')<.01 if sample_req_raw
                }
                foreach scope in new old all {
                    foreach v in `metrics' {
                        local x `v'_`pre'
                        assert abs(`x'_n_`s'_`scope'-`x'_r_`s'_`scope'-`x'_u_`s'_`scope')<.01 if sample_req_raw
                    }
                }
            }
        }
    }
    quietly foreach sample in report gdp matched {
        local f=cond("`sample'"=="report","sample_req_main",cond("`sample'"=="gdp","sample_req_main_gdp","sample_gap_main"))
        count if `f'
        local n=r(N)
        summarize eaa_gdp_`y' if `f', meanonly
        scalar `gdp'=cond(r(N)==`n',r(sum)/1e9,.)
        foreach a in r u n {
            summarize epop_`a'_`y' if `f', meanonly
            local observed=r(N)
            scalar `pop'=r(sum)/1e6
            assert `observed'==`n'
            foreach t in eq prog {
                foreach l in basic sm {
                    foreach s in w s h wss wash {
                        foreach k in new old all {
                            foreach v in `metrics' {
                                summarize `v'_`t'_`l'_`y'_`a'_`s'_`k' if `f', meanonly
                                local observed=r(N)
                                scalar `v`v''=r(sum)/1e9
                                assert `observed'==`n'
                            }
                            post `req' ("`sample'") (`n') (`y') ("`a'") ("`t'") ("`l'") ("`s'") ("`k'") ///
                                (`pop') (`gdp') (`vbk') (`vbo') (`vbase') (`vdc') (`vdo') (`vio') (`vadd') ///
                                (`vck') (`vco') (`vlc') (1000*`vbase'/`pop') (1000*`vlc'/`pop') ///
                                (100*`vbase'/`gdp') (100*`vlc'/`gdp')
                        }
                    }
                }
            }
        }
    }
}
postclose `req'
use "`totals'", clear
assert _N==1620
isid sample horizon area timing pathway service scope
assert missing(gdp_bn)==(sample=="report")
assert abs(base_bn+add_bn-lc_bn)<1e-9
export delimited using "`out'/06_requirements_summary.csv", replace

* Generate spending comparisons. AFE and AFW are disjoint parts of SSA.
use "`mid'/06_gap_detail.dta", clear
merge 1:1 iso3 using "`mid'/05_master_requirements.dta", keepusing(gdp_imputed_ever) assert(match) nogen
keep if sample_gap_main
assert _N==111
assert inlist(peer_region,"AFE","AFW","EAP","ECA","LAC","MNAP","SAR")
assert inlist(income_code,"LIC","LMIC","UMIC")
local fields
foreach v in req spend net short offset cap_gap rec_gap {
    local fields `fields' `v'_pc `v'_gdp
}
postfile `cmp' str15 group int economies horizon str4 timing str5 pathway str4 basis ///
    str6 spending int n_short n_above double (gdp_bn pop_m req_bn spend_bn net_bn ///
    short_bn offset_bn cap_req_bn cap_spend_bn cap_gap_bn rec_req_bn rec_spend_bn ///
    rec_gap_bn coverage_pct `fields') using "`comparisons'", replace
tempname need
foreach v in net pos off cap rec te ce re {
    tempname s`v'
}
tempvar include
generate byte `include'=1
quietly foreach g in matched AFE AFW EAP ECA LAC MNAP SAR LIC LMIC UMIC no_china no_peer_spend no_peer_gdp nonzero_re {
    replace `include'=(peer_region=="`g'" | income_code=="`g'")
    if "`g'"=="matched" replace `include'=1
    if "`g'"=="no_china" replace `include'=(iso3!="CHN")
    if "`g'"=="no_peer_spend" replace `include'=(peer_wss==0)
    if "`g'"=="no_peer_gdp" replace `include'=(gdp_imputed_ever==0)
    if "`g'"=="nonzero_re" replace `include'=(zero_re_wss==0)
    count if `include'
    local n=r(N)
    assert `n'>0
    foreach y in 2030 2040 2050 {
        summarize eaa_gdp_`y' if `include', meanonly
        scalar `gdp'=r(sum)/1e9
        summarize epop_n_`y' if `include', meanonly
        scalar `pop'=r(sum)/1e6
        foreach t in eq prog {
            foreach l in basic sm {
                foreach c in base lc {
                    foreach b in lo mid hi {
                        local bound=cond("`b'"=="lo","lower",cond("`b'"=="mid","middle","upper"))
                        local q `t'_`l'_`y'_`c'_`b'
                        foreach v in te ce re {
                            summarize eaa_`v'_wss_`bound'_`y' if `include', meanonly
                            scalar `s`v''=r(sum)/1e9
                        }
                        foreach v in net pos off cap rec {
                            summarize `v'_`q' if `include', meanonly
                            local observed=r(N)
                            scalar `s`v''=r(sum)/1e9
                            assert `observed'==`n'
                        }
                        count if `include' & net_`q'>0
                        local positive=r(N)
                        count if `include' & net_`q'<0
                        local above=r(N)
                        scalar `need'=`snet'+`ste'
                        local ratios
                        foreach x in `need' `ste' `snet' `spos' `soff' `scap' `srec' {
                            local ratios `ratios' (1000*`x'/`pop') (100*`x'/`gdp')
                        }
                        post `cmp' ("`g'") (`n') (`y') ("`t'") ("`l'") ("`c'") ("`bound'") ///
                            (`positive') (`above') (`gdp') (`pop') (`need') (`ste') (`snet') (`spos') (`soff') ///
                            (`scap'+`sce') (`sce') (`scap') (`srec'+`sre') (`sre') (`srec') ///
                            (100*`ste'/`need') `ratios'
                    }
                }
            }
        }
    }
}
postclose `cmp'
use "`comparisons'", clear
assert _N==1080
isid group horizon timing pathway basis spending
assert abs(net_bn-short_bn+offset_bn)<1e-9 & abs(net_bn-cap_gap_bn-rec_gap_bn)<1e-9
assert abs(req_bn-spend_bn-net_bn)<1e-9
assert abs(net_bn-196.743717)<.000001 if group=="matched" & horizon==2030 & ///
    pathway=="basic" & timing=="eq" & basis=="lc" & spending=="middle"
export delimited if group=="matched" using "`out'/06_gap_summary.csv", replace
export delimited if group!="matched" using "`out'/06_group_gaps.csv", replace
use "`mid'/06_master_gaps.dta", clear
display as result "Phase 6 complete. Review 06_master_gaps.dta and the four Phase 6 tables."
