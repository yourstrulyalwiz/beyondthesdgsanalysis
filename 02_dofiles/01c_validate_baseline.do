/*******************************************************************************
 01C  |  Check the 2025 baseline before master.do saves it
 The counts below describe this release. Review them against the inputs when
 refreshing the study. They are controls only and never select observations.
*******************************************************************************/
version 16.0
isid iso3
assert _N == 151
assert c(k) == 73
assert missing(gdp2025_usd) == (iso3 == "PRK")
assert gdp2025_usd > 0 if !missing(gdp2025_usd)
assert !missing(wbregion, income, countryname)
assert income == "Low income" if iso3 == "ETH"

* Release counts. A missing spending value never becomes a zero.
quietly count if sample_requirements_roster == 1
assert r(N) == 131
quietly count if sample_requirements_gdp == 1
assert r(N) == 130
quietly count if sample_water == 1
assert r(N) == 132
quietly count if sample_spending == 1
assert r(N) == 132
quietly count if sample_gap == 1
assert r(N) == 112
assert sample_water == sample_spending
assert sample_gap == sample_requirements_gdp * sample_spending
assert !missing(pop2025,govexp_pctgdp) & pop2025 > 0 & govexp_pctgdp > 0 if sample_spending
assert missing(pop2025) & missing(govexp_pctgdp) if !sample_spending
assert sample_gap == 1 if iso3 == "GNB"
assert sample_gap == 0 & sample_spending == 1 if iso3 == "GRC"
quietly count if src_te_watersan == 1
assert r(N) == 121
quietly count if src_te_watersan == 2
assert r(N) == 11
quietly count if src_te_water == 1
assert r(N) == 131
assert (src_te_water == 2) == (iso3 == "GNB")
foreach v in src_te_water src_ce_water src_re_water src_te_watersan        ///
             src_ce_watersan src_re_watersan {
    assert inlist(`v',1,2) if sample_spending
    assert missing(`v') if !sample_spending
}

* Check all 18 USD series. The alternate calculation divides by 100 first.
* The one-cent tolerance only concerns checks. Stored levels are not rounded.
quietly ds lev_*
local levels `r(varlist)'
local nlevels : word count `levels'
assert `nlevels' == 18
foreach s in water wss {
    local sample sample_water
    if "`s'" == "wss" local sample sample_spending
    foreach c in te ce re {
        local v `c'_`s'
        foreach b in lower middle upper {
            local share `v'_`b'
            local amount lev_`share'
            assert !missing(`share',`amount') if `sample'
            assert missing(`share') & missing(`amount') if !`sample'
            assert `share' >= 0 & `amount' >= 0 if `sample'
            assert `amount' == 0 if `share' == 0 & `sample'
            assert abs(`amount' - (`share' / 100) * gdp2025_usd) < .01 if `sample'
        }
        * Recurrent lower and middle shares can differ below machine precision
        * at the scale of one percentage point (ARM, BWA, JAM and MEX).
        * Apply tolerances only in the test. Do not change the source values.
        assert `v'_lower - `v'_middle <= 1e-12 & `v'_middle - `v'_upper <= 1e-12 if `sample'
        assert lev_`v'_lower - lev_`v'_middle < .01 &                       ///
               lev_`v'_middle - lev_`v'_upper < .01 if `sample'
    }
    foreach b in lower middle upper {
        assert abs(te_`s'_`b' - ce_`s'_`b' - re_`s'_`b') < 1e-10 if `sample'
        assert abs(lev_te_`s'_`b' - lev_ce_`s'_`b' - lev_re_`s'_`b') < .01 if `sample'
    }
}

* The log reports coverage, methodology, uncovered countries and USD totals.
tabulate sample_requirements_gdp sample_spending, missing
tabulate src_te_water src_te_watersan, missing
list iso3 countryname if !sample_spending, noobs abbreviate(20)
list iso3 gdpsrc2025 if inlist(iso3,"AFG","BHS","LBN"), noobs abbreviate(24)
foreach s in water wss {
    foreach b in lower middle upper {
        quietly summarize lev_te_`s'_`b', meanonly
        display as text "`s'  `b'    n = " as result %4.0f r(N)            ///
            as text "    2025 USD " as result %22.2fc r(sum)
    }
}
display as result "All 2025 baseline checks passed."
