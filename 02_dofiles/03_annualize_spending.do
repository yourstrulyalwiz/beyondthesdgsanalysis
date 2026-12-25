/*******************************************************************************
 Phase 3   Equivalent annual GDP and water and WSS spending
 Stata 16 or later. No external packages. Run from the project root with
     do 02_dofiles/03_annualize_spending.do
 or supply the root as the first argument. master.do calls this after Phase 2.
 Standalone execution replaces the data in memory. The master restores them.

 Input     country_master.dta and 02_gdp_projections.dta, keyed by iso3
 Output    03_intermediate/03_annualized_spending.dta (one row per economy)
           04_outputs/03_annualized_spending_summary.csv (one row per sample)

 Use a real rate of 5% and end-of-year cash flows, matching the 8 December
 costing workbook (Distributions B3 and row 98, S3_Parameters B6:B8).
 Each window starts in 2025 at t=1. Its suffix identifies the LAST year.
 Use Phase 2's GDP paths for every country. Do not import workbook GDP.
 The sector shares in Phase 1 are percentage points, so divide them by 100.
 Only the final equivalent annual amounts (EAA) and metadata are retained.
*******************************************************************************/
version 16.0
args root
if `"`root'"' == "" local root "."
local mid "`root'/03_intermediate"
local out "`root'/04_outputs"
confirm file "`mid'/country_master.dta"
confirm file "`mid'/02_gdp_projections.dta"
capture mkdir "`out'"

local rate 0.05
local ends 2030 2040 2050
local bounds lower middle upper
local ids countryname wbregion wbsubregion income peer_region income_code gdpsrc2025
local samples sample_requirements_roster sample_requirements_gdp sample_water sample_spending sample_gap
local flags gdp_imputed_ever gdp_first_fill gdp_last_fill gdp_single_peer gdp_sole_peer gdp_unresolved
local methods src_te_water src_ce_water src_re_water src_te_watersan src_ce_watersan src_re_watersan

* A. Select the original spending shares and require an exact ISO3 match.
* Compare baseline GDP and sample flags explicitly before using the two files.
local shares
foreach s in water wss {
    foreach c in te ce re {
        foreach b of local bounds {
            local shares `shares' `c'_`s'_`b'
        }
    }
}
use iso3 gdp2025_usd `samples' `methods' `shares' using "`mid'/country_master.dta", clear
isid iso3
rename gdp2025_usd base_gdp
foreach v of local samples {
    rename `v' base_`v'
}
local levels
forvalues y = 2025/2050 {
    local levels `levels' gdp`y'_usd
}
merge 1:1 iso3 using "`mid'/02_gdp_projections.dta",                     ///
    keepusing(`ids' `samples' `flags' `levels') assert(match) nogen
isid iso3
assert _N == 151
assert base_gdp == gdp2025_usd
foreach v of local samples {
    assert base_`v' == `v' & inlist(`v',0,1)
}
assert sample_water == sample_spending
assert sample_gap == sample_requirements_gdp * sample_spending
assert gdp_unresolved == (iso3 == "PRK")
assert gdp_single_peer == inlist(iso3,"AFG","SYR")
assert gdp_sole_peer == "YEM" if gdp_single_peer
assert !gdp_unresolved if sample_spending
foreach v of local levels {
    assert missing(`v') == gdp_unresolved
    assert `v' > 0 if !gdp_unresolved
}
foreach v of local shares {
    assert missing(`v') == (sample_spending == 0)
    assert `v' >= 0 if sample_spending
}
quietly count if sample_spending
assert r(N) == 132
quietly count if sample_gap
assert r(N) == 112

* B. A(H) = sum of the discount factors from year 1 to H-2024.
* EAA GDP is the constant annual payment with the same present value as
* the actual GDP path. Never divide a discounted sum by the year count.
* Reference factors are release checks only. All weights are calculated.
local ref2030 5.0756920672674468
local ref2040 10.837769560171994
local ref2050 14.375185300995009
assert `rate' >= 0 & `rate' < .
tempname af weight
tempvar pv check
local gdplist
local amounts
local totals
foreach h of local ends {
    local n = `h' - 2024
    scalar `af' = 0
    generate double `pv' = 0
    forvalues y = 2025/`h' {
        scalar `weight' = 1 / ((1 + `rate')^(`y' - 2024))
        scalar `af' = scalar(`af') + scalar(`weight')
        replace `pv' = `pv' + gdp`y'_usd * scalar(`weight')
    }
    assert scalar(`af') > 0 & scalar(`af') < .
    if `rate' == 0.05 {
        assert abs(scalar(`af') - `ref`h'') < 1e-12
    }
    display as text "2025-`h'    payments " as result `n'               ///
        as text "    annuity factor " as result %15.10f scalar(`af')
    generate double eaa_gdp_`h' = `pv' / scalar(`af')
    label variable eaa_gdp_`h' "Equivalent annual GDP, 2025-`h' (constant 2025 USD)"
    assert missing(eaa_gdp_`h') == gdp_unresolved
    assert eaa_gdp_`h' > 0 if !gdp_unresolved
    drop `pv'
    local gdplist `gdplist' eaa_gdp_`h'
    local totals `totals' eaa_gdp_`h'

    * C. With a fixed share, spending EAA equals share times GDP EAA.
    * Validate by separately discounting the actual spending in each year.
    * A source zero remains zero. An unavailable share or GDP stays missing.
    foreach s in water wss {
        local sector "Water"
        if "`s'" == "wss" local sector "WSS"
        foreach c in te ce re {
            local component "total"
            if "`c'" == "ce" local component "capital"
            if "`c'" == "re" local component "recurrent"
            foreach b of local bounds {
                local v `c'_`s'_`b'
                local dest eaa_`v'_`h'
                generate double `dest' = (`v'/100) * eaa_gdp_`h'
                label variable `dest' "`sector' `component', `b' EAA, 2025-`h' (constant 2025 USD)"
                assert missing(`dest') == (sample_spending == 0)
                assert `dest' >= 0 if sample_spending
                assert `dest' == 0 if `v' == 0
                assert abs(100 * `dest' / eaa_gdp_`h' - `v') < 1e-12 if sample_spending
                quietly generate double `check' = 0
                forvalues y = 2025/`h' {
                    quietly replace `check' = `check' + (gdp`y'_usd * `v'/100) / (1 + `rate')^(`y' - 2024)
                }
                assert missing(`check') == missing(`dest')
                assert abs(`dest' - `check'/scalar(`af')) < .01 if sample_spending
                drop `check'
                local amounts `amounts' `dest'
                if "`c'" == "te" local totals `totals' `dest'
            }
            * Sub-cent differences from floating-point arithmetic
            * are tolerated in checks only. Amounts retain full precision.
            assert eaa_`c'_`s'_lower_`h' <= eaa_`c'_`s'_middle_`h' + .01 if sample_spending
            assert eaa_`c'_`s'_middle_`h' <= eaa_`c'_`s'_upper_`h' + .01 if sample_spending
        }
        foreach b of local bounds {
            assert abs(eaa_te_`s'_`b'_`h' - eaa_ce_`s'_`b'_`h' - eaa_re_`s'_`b'_`h') < .01 if sample_spending
        }
    }
}
local n_amounts : word count `amounts'
assert `n_amounts' == 54
local final iso3 `ids' `samples' `flags' `methods' `gdplist' `amounts'
keep `final'
order `final'
assert c(k) == 82
format `gdplist' `amounts' %23.2fc
label data "Beyond the SDGs - equivalent annual GDP and spending in constant 2025 USD"
sort iso3
isid iso3
tempfile wide both
save "`wide'", replace

* D. Keep the two overlapping samples separate. Sum amounts over exactly
* the same countries in both numerator and denominator. Every member has
* complete GDP and spending at all three horizons. WSS is part of water.
local summary sample_id n_economies
foreach h of local ends {
    local summary `summary' eaa_gdp_`h'
    foreach s in water wss {
        foreach b of local bounds {
            local summary `summary' eaa_te_`s'_`b'_`h'
        }
        local summary `summary' pct_`s'_middle_`h'
    }
}
foreach sample in sample_spending sample_gap {
    use "`wide'", clear
    keep if `sample' == 1
    local n = _N
    foreach v of local totals {
        assert !missing(`v')
    }
    collapse (sum) `totals'
    generate str16 sample_id = "`sample'"
    generate int n_economies = `n'
    foreach h of local ends {
        foreach s in water wss {
            generate double pct_`s'_middle_`h' = 100 * eaa_te_`s'_middle_`h' / eaa_gdp_`h'
            assert !missing(pct_`s'_middle_`h')
        }
    }
    if "`sample'" == "sample_spending" {
        save "`both'", replace
    }
    else {
        append using "`both'"
    }
}
order `summary'
gsort -n_economies
isid sample_id
assert _N == 2 & c(k) == 29
assert n_economies == cond(sample_id == "sample_gap",112,132)
if `rate' == 0.05 {
    * Reference estimates are in billions and rounded to two decimals.
    assert abs(eaa_te_wss_middle_2030/1e9 - 151.71) < .005 if sample_id == "sample_gap"
    assert abs(eaa_te_wss_middle_2040/1e9 - 175.12) < .005 if sample_id == "sample_gap"
    assert abs(eaa_te_wss_middle_2050/1e9 - 193.58) < .005 if sample_id == "sample_gap"
}
list sample_id n_economies eaa_te_wss_middle_*, noobs abbreviate(24)
export delimited using "`out'/03_annualized_spending_summary.csv", nolabel replace
use "`wide'", clear
save "`mid'/03_annualized_spending.dta", replace
display as result "Phase 3 complete. 151 economies, 150 with GDP, 132 with spending, 112 in the joint sample."
