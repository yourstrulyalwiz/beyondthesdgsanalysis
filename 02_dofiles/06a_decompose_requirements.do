/*******************************************************************************
 Phase 6A   Annual base costs before support. One record per economy.
 cn/on = investment/O&M for newly served users
 ce/oe = replacement/O&M for existing users
 Use Phase 5 estimates once. Do not discount them again or add borrowing costs.
*******************************************************************************/
version 16.0
args root
if `"`root'"' == "" local root "."
local mid "`root'/03_intermediate"
local ids iso3 countryname peer_region income_code sample_req_raw sample_req_main ///
    sample_req_main_gdp sample_spending sample_gap_main
use "`mid'/05a_requirements_original.dta", clear
assert _N==131 & abs(p5_cap-1.105)<1e-12 & abs(p5_om-1.33)<1e-12 & abs(p5_rate-.05)<1e-12
tempname capital operating
scalar `capital'=p5_cap[1]
scalar `operating'=p5_om[1]
use "`mid'/05_master_requirements.dta", clear
isid iso3
assert _N==151 & c(k)==1929
assert sample_gap_main==(sample_req_main_gdp & sample_spending)
keep `ids' req_eq_* req_prog_*
drop *_si *_si_*
local out
quietly foreach t in eq prog {
    foreach l in basic sm {
        foreach y in 2030 2040 2050 {
            foreach a in r u n {
                foreach s in w s h wss wash {
                    local z `t'_`l'_`y'_`a'_`s'
                    assert abs(req_`z'-req_`z'_cn-req_`z'_on-req_`z'_ce-req_`z'_oe)<.01 if sample_req_raw
                    foreach j in cn on ce oe {
                        local scale=cond(inlist("`j'","cn","ce"),"`capital'","`operating'")
                        generate double b_`z'_`j'=req_`z'_`j'/`scale'
                        assert missing(b_`z'_`j')==!sample_req_raw
                        assert b_`z'_`j'>=0 if sample_req_raw
                        label variable b_`z'_`j' "Before support `z'_`j' (USD/yr)"
                        local out `out' b_`z'_`j'
                    }
                }
            }
        }
    }
}
keep `ids' `out'
order `ids' `out'
assert c(k)==729
format b_* %20.2fc
sort iso3
label data "Beyond the SDGs - Phase 6 annual costs before support"
save "`mid'/06a_base.dta", replace
