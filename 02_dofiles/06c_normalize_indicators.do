/*******************************************************************************
 Phase 6C   Discount-weighted mean UN F01 populations and equivalent GDP.
 PC uses the residents of the selected area. An area GDP share is that area's
 contribution relative to NATIONAL GDP. Denominators stay missing for PRK GDP.
*******************************************************************************/
version 16.0
args root
if `"`root'"' == "" local root "."
local mid "`root'/03_intermediate"
local ids iso3 countryname peer_region income_code sample_req_raw sample_req_main ///
    sample_req_main_gdp sample_spending sample_gap_main
use "`mid'/05_master_requirements.dta", clear
keep `ids' pop20* pop_rur20* pop_urb20* eaa_*_wss_* eaa_gdp_* re_wss_middle src_te_watersan
isid iso3
generate byte zero_re_wss=(re_wss_middle==0) if sample_spending
generate byte peer_wss=(src_te_watersan==2) if sample_spending
label variable zero_re_wss "Dashboard recurrent WSS estimate is zero, middle spending"
label variable peer_wss "Total WSS spending is a region-income estimate"
local fields `ids' zero_re_wss peer_wss
tempname w af
quietly foreach y in 2030 2040 2050 {
    local fields `fields' eaa_gdp_`y'
    assert missing(eaa_gdp_`y')==(iso3=="PRK")
    assert eaa_gdp_`y'>0 if iso3!="PRK"
    scalar `af'=0
    foreach a in r u n {
        generate double epop_`a'_`y'=0
        label variable epop_`a'_`y' "F01 `a', discount-weighted population 2025-`y' (people)"
        local fields `fields' epop_`a'_`y'
    }
    forvalues j=2025/`y' {
        scalar `w'=1.05^(-(`j'-2024))
        scalar `af'=`af'+`w'
        assert pop`j'==pop_rur`j'+pop_urb`j' & !missing(pop`j')
        replace epop_r_`y'=epop_r_`y'+pop_rur`j'*`w'
        replace epop_u_`y'=epop_u_`y'+pop_urb`j'*`w'
        replace epop_n_`y'=epop_n_`y'+pop`j'*`w'
    }
    foreach a in r u n {
        replace epop_`a'_`y'=epop_`a'_`y'/`af'
        assert epop_`a'_`y'>0 & !missing(epop_`a'_`y')
    }
    assert abs(epop_r_`y'+epop_u_`y'-epop_n_`y')<.00001
    foreach k in te ce re {
        foreach b in lower middle upper {
            local z eaa_`k'_wss_`b'_`y'
            generate double `z'_pc=`z'/epop_n_`y'
            generate double `z'_gdp=100*`z'/eaa_gdp_`y'
            assert missing(`z'_pc)==!sample_spending & missing(`z'_gdp)==!sample_spending
            label variable `z'_pc "Annual WSS `k' `b' `y', 2025 USD/person"
            label variable `z'_gdp "Annual WSS `k' `b' `y', % of equivalent GDP"
            local fields `fields' `z' `z'_pc `z'_gdp
        }
    }
}
keep `fields'
order `fields'
format epop_* %20.2fc
format *_pc *_gdp %15.6fc
assert c(k)==104
sort iso3
label data "Beyond the SDGs - Phase 6 F01, GDP and national WSS spending"
save "`mid'/06c_indicators.dta", replace
foreach y in 2030 2040 2050 {
    foreach unit in pc gdp {
        use "`mid'/06_req_`y'_usd.dta", clear
        quietly ds `ids', not
        local fields `r(varlist)'
        merge 1:1 iso3 using "`mid'/06c_indicators.dta", ///
            keepusing(epop_r_`y' epop_u_`y' epop_n_`y' eaa_gdp_`y') assert(match) nogen
        quietly foreach v in `fields' {
            local parts : subinstr local v "_" " ", all
            local a : word 5 of `parts'
            local desc : variable label `v'
            if "`unit'"=="pc" {
                replace `v'=`v'/epop_`a'_`y'
                label variable `v' "`desc' per person"
                assert missing(`v')==!sample_req_raw
            }
            else {
                replace `v'=100*`v'/eaa_gdp_`y'
                label variable `v' "`desc' % GDP"
                assert missing(`v')==(!sample_req_raw | missing(eaa_gdp_`y'))
            }
        }
        drop epop_* eaa_gdp_*
        format `fields' %15.6fc
        order `ids' `fields'
        sort iso3
        label data "Beyond the SDGs - Phase 6 `y' requirements, `unit'"
        save "`mid'/06_req_`y'_`unit'.dta", replace
    }
}
