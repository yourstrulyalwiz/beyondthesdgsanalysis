/*******************************************************************************
 Phase 2    Real GDP projections in constant 2025 US dollars, 2026-2050
 Run from the project root:   do 02_dofiles/02_gdp_projections.do
 Or supply the root as the first argument. master.do calls this after Phase 1.
 Stata 16+, built-in commands only. This step replaces the active data in memory.
 The master protects the user's data. Neither input is modified.

 Wide layout. Calendar years suffix the annual series. Period-end years suffix
 group statistics (2030, 2035, 2040, 2045, 2050). All growth rates are decimals.
 Rebuild only from the national source cells and the Phase 1 baseline. Never use
 an earlier projection, a filled growth rate, or a spending imputation as a donor.
*******************************************************************************/
version 16.0
args root
if `"`root'"' == "" local root "."
local raw "`root'/01_raw/Beyond_SDGs_Country_Groups_2026_12_06.xlsx"
local mid "`root'/03_intermediate"
local out "`root'/04_outputs"
confirm file "`raw'"
confirm file "`mid'/country_master.dta"
capture mkdir "`out'"
tempfile rawrates full donors stats
local ends 2030 2035 2040 2045 2050
local group peer_region income_code
local samples sample_requirements_roster sample_requirements_gdp sample_water sample_spending sample_gap

* A. The master supplies the sample, classifications and base level. Countries
* AA:AE contain IMF WEO growth in decimal units. AL:AP contain SSP2 GDP levels
* at 2017 PPP. AQ marks whether levels can be used as a national series.
* The workbook's historical CAGR in AF spans a different interval. Ignore it.
import excel iso3=B gdp_growth_original2026=AA gdp_growth_original2027=AB ///
    gdp_growth_original2028=AC gdp_growth_original2029=AD                  ///
    gdp_growth_original2030=AE ssp2030=AL ssp2035=AM ssp2040=AN            ///
    ssp2045=AO ssp2050=AP gdp_ssp_status=AQ using "`raw'",                 ///
    sheet("Countries") cellrange(A8:AQ158) clear
replace iso3 = upper(strtrim(iso3))
isid iso3
assert _N == 151
replace gdp_ssp_status = strtrim(gdp_ssp_status)
assert inlist(gdp_ssp_status,"Country series","Regional totals only","No series")
foreach v of varlist gdp_growth_original* ssp* {
    capture confirm string variable `v'
    if !_rc {
        destring `v', replace
    }
    confirm numeric variable `v'
    recast double `v'
}
save "`rawrates'", replace
use iso3 countryname wbregion wbsubregion income gdp2025_usd gdpsrc2025 ///
    `samples' using "`mid'/country_master.dta", clear
isid iso3
merge 1:1 iso3 using "`rawrates'", assert(match) nogen
assert _N == 151
assert missing(gdp2025_usd) == (iso3 == "PRK")
assert gdp2025_usd > 0 if !missing(gdp2025_usd)
assert inlist(wbsubregion,"AFE","AFW") if wbregion == "SSA"
generate str4 peer_region = cond(wbregion == "SSA",wbsubregion,wbregion)
generate str4 income_code = ""
replace income_code = "LIC"  if income == "Low income"
replace income_code = "LMIC" if income == "Lower middle income"
replace income_code = "UMIC" if income == "Upper middle income"
replace income_code = "HIC"  if income == "High income"
assert !missing(peer_region,income_code)
label variable peer_region "WB region used for peers, with AFE and AFW separate"
label variable income_code "November 2026 WB income code for peer selection"
label variable gdp_ssp_status "SSP2 country eligibility, Countries column AQ"

* B. Compute all five ORIGINAL national compound annual growth rates (CAGRs)
* before filling any gap. One missing WEO year disqualifies the entire donor
* block. A recipient still keeps every national year it does have.
generate double factor = 1
forvalues y = 2026/2030 {
    assert gdp_growth_original`y' > -1 if !missing(gdp_growth_original`y')
    replace factor = factor * (1 + gdp_growth_original`y')
}
generate double gdp_cagr2030 = factor^(1/5) - 1
drop factor
foreach b in 2035 2040 2045 2050 {
    local a = `b' - 5
    generate double gdp_cagr`b' = (ssp`b'/ssp`a')^(1/5) - 1                ///
        if gdp_ssp_status == "Country series" & !missing(ssp`a',ssp`b') ///
        & ssp`a' > 0 & ssp`b' > 0
    assert missing(gdp_cagr`b') if gdp_ssp_status != "Country series"
    local start = `a' + 1
    forvalues y = `start'/`b' {
        generate double gdp_growth_original`y' = gdp_cagr`b'
    }
}
drop ssp2030 ssp2035 ssp2040 ssp2045 ssp2050

* Equal weight per valid national CAGR, specific to this group and interval.
* A country with original SSP2 data can supply a later rate even if its early
* WEO rates were missing. No feedback from projections into these means.
local blockcols
foreach b of local ends {
    local start = `b' - 4
    bysort `group' (iso3): egen int gdp_peer_n`b' = count(gdp_cagr`b')
    bysort `group' (iso3): egen double gdp_growth_peer`b' = mean(gdp_cagr`b')
    assert missing(gdp_growth_peer`b') == (gdp_peer_n`b' == 0)
    bysort `group' (gdp_cagr`b' iso3): generate str3 sole`b' = iso3[1] if gdp_peer_n`b' == 1
    generate byte gdp_nfill`b' = 0
    label variable gdp_cagr`b' "National CAGR eligible as input, `start'-`b' (fraction)"
    label variable gdp_growth_peer`b' "Mean of original national CAGRs, `start'-`b' (fraction)"
    label variable gdp_peer_n`b' "Eligible national CAGRs in group, `start'-`b'"
    label variable gdp_nfill`b' "Number of annual rates replaced, `start'-`b'"
    local blockcols `blockcols' gdp_cagr`b' gdp_growth_peer`b' gdp_peer_n`b' gdp_nfill`b'
}
generate byte gdp_original_complete = !missing(gdp2025_usd,gdp_cagr2030,  ///
    gdp_cagr2035,gdp_cagr2040,gdp_cagr2045,gdp_cagr2050)
generate byte gdp_imp_years = 0
generate int gdp_first_fill = .
generate int gdp_last_fill = .
generate byte gdp_single_peer = 0
generate str3 gdp_sole_peer = ""

* C. Chain each rate onto last year's level. A missing base level cannot be
* recovered from a rate. An imputation flag covers the rate used that year,
* even if an earlier imputation also affects the chained dollar level.
local levels gdp2025_usd
local originals
local applied
local sources
local imputed
forvalues y = 2026/2050 {
    local a = `y' - 1
    local b = 5 * ceil(`y'/5)
    local src = cond(`y' <= 2030,"WEO","SSP2")
    generate byte gdp_imputed`y' = missing(gdp_growth_original`y')        ///
        & !missing(gdp`a'_usd,gdp_growth_peer`b')
    generate double gdp_growth_applied`y' = gdp_growth_original`y' if !missing(gdp`a'_usd)
    replace gdp_growth_applied`y' = gdp_growth_peer`b' if gdp_imputed`y'
    generate str4 gdp_growth_source`y' = "None"
    replace gdp_growth_source`y' = "`src'" if !missing(gdp`a'_usd,gdp_growth_original`y')
    replace gdp_growth_source`y' = "Peer" if gdp_imputed`y'
    generate double gdp`y'_usd = gdp`a'_usd * (1 + gdp_growth_applied`y')
    replace gdp_imp_years = gdp_imp_years + gdp_imputed`y'
    replace gdp_nfill`b' = gdp_nfill`b' + gdp_imputed`y'
    replace gdp_first_fill = `y' if gdp_imputed`y' & missing(gdp_first_fill)
    replace gdp_last_fill = `y' if gdp_imputed`y'
    replace gdp_single_peer = 1 if gdp_imputed`y' & gdp_peer_n`b' == 1
    replace gdp_sole_peer = sole`b' if gdp_imputed`y' & gdp_peer_n`b' == 1
    label variable gdp`y'_usd "Real GDP in `y' (constant 2025 USD)"
    label variable gdp_growth_original`y' "Original national real growth in `y' (fraction)"
    label variable gdp_growth_applied`y' "Real growth applied in `y' (fraction)"
    label variable gdp_growth_source`y' "Growth used in `y' (WEO, SSP2, Peer or None)"
    label variable gdp_imputed`y' "Used a group growth rate in `y'"
    assert gdp_growth_original`y' == gdp_growth_applied`y' if !missing(gdp`a'_usd,gdp_growth_original`y')
    assert missing(gdp_growth_original`y') & missing(gdp_cagr`b') if gdp_imputed`y'
    assert gdp_peer_n`b' > 0 & gdp_growth_applied`y' == gdp_growth_peer`b' if gdp_imputed`y'
    assert missing(gdp`y'_usd) == (iso3 == "PRK")
    assert (gdp_growth_source`y' == "None") == missing(gdp`y'_usd)
    assert gdp`y'_usd > 0 if !missing(gdp`y'_usd)
    local levels `levels' gdp`y'_usd
    local originals `originals' gdp_growth_original`y'
    local applied `applied' gdp_growth_applied`y'
    local sources `sources' gdp_growth_source`y'
    local imputed `imputed' gdp_imputed`y'
}
drop sole2030 sole2035 sole2040 sole2045 sole2050
generate byte gdp_imputed_ever = gdp_imp_years > 0
generate byte gdp_unresolved = missing(gdp2050_usd)
label variable gdp_original_complete "Complete GDP path from national inputs alone"
label variable gdp_imp_years "Number of annual growth rates replaced over 2026-2050"
label variable gdp_first_fill "First year using a peer rate"
label variable gdp_last_fill "Last year using a peer rate"
label variable gdp_imputed_ever "At least one annual growth rate replaced"
label variable gdp_single_peer "At least one substitution with exactly one donor"
label variable gdp_sole_peer "ISO3 of the sole donor where applicable in this release"
label variable gdp_unresolved "No continuous GDP path through 2050"
label define p2_yn 0 "No" 1 "Yes", replace
label values gdp_original_complete gdp_imputed_ever gdp_single_peer gdp_unresolved `imputed' p2_yn
format `levels' %23.2fc
format `originals' `applied' gdp_growth_peer* gdp_cagr* %12.9f
local flags gdp_original_complete gdp_imputed_ever gdp_imp_years gdp_first_fill ///
    gdp_last_fill gdp_single_peer gdp_sole_peer gdp_unresolved
local ids iso3 countryname wbregion wbsubregion income peer_region income_code gdpsrc2025 gdp_ssp_status
order `ids' `samples' `flags' `levels' `blockcols' `originals' `applied' `sources' `imputed'
sort iso3
isid iso3
label data "Beyond the SDGs - wide real GDP, constant 2025 USD, 2025-2050"

* D. Release checks. The controls below never determine eligibility.
assert c(k) == 168
assert gdp_imp_years == 25 if gdp_single_peer
assert gdp_growth_source2026 == "WEO" & gdp_growth_source2027 == "WEO" if iso3 == "VEN"
assert gdp_growth_source2028 == "Peer" if iso3 == "VEN"
assert missing(gdp_cagr2030) if iso3 == "VEN"
assert gdp_unresolved == (iso3 == "PRK")
assert gdp_single_peer == inlist(iso3,"AFG","SYR")
assert gdp_sole_peer == "YEM" if gdp_single_peer
assert gdp_first_fill == 2028 & gdp_nfill2030 == 3 if iso3 == "VEN"
assert gdp_peer_n2030 == 0 & gdp_imp_years == 0 if iso3 == "PRK"
assert gdp_imp_years == gdp_nfill2030 + gdp_nfill2035 + gdp_nfill2040 + gdp_nfill2045 + gdp_nfill2050
assert gdp_original_complete + gdp_imputed_ever + gdp_unresolved == 1
quietly count if gdp_original_complete
assert r(N) == 138
quietly count if gdp_imputed_ever
assert r(N) == 12
quietly summarize gdp_imp_years, meanonly
assert r(sum) == 198
foreach b of local ends {
    quietly count if gdp_nfill`b' > 0
    assert r(N) == 8
}
quietly count if !gdp_unresolved & sample_requirements_roster
assert r(N) == 130
quietly count if !gdp_unresolved & sample_spending
assert r(N) == 132
quietly count if !gdp_unresolved & sample_gap
assert r(N) == 112
quietly count if gdp_imputed_ever & sample_gap
assert r(N) == 5
quietly count if gdp_imputed_ever & sample_spending
assert r(N) == 6
* The independent assessment workbook reports these three benchmark sums
* in billions. Check the scale to one part per million across import engines.
local expected2030 58534.70227730782
local expected2040 78935.78673069068
local expected2050 100807.612004139
foreach y in 2030 2040 2050 {
    quietly summarize gdp`y'_usd, meanonly
    local total_bn = r(sum)/1e9
    assert r(N) == 150
    assert abs(`total_bn'/`expected`y'' - 1) < 1e-6
    display as text "GDP `y' in constant 2025 USD billions  " as result %15.3fc `total_bn'
}
list iso3 peer_region income_code gdp_first_fill gdp_last_fill gdp_sole_peer ///
    gdp_unresolved if !gdp_original_complete, noobs abbreviate(18)
save "`full'", replace

* E. Wide peer statistics. The 22 rows describe all observed groups.
* N counts original rates, even for a country with no baseline (PRK after
* 2030). SD is the sample standard deviation and is missing for N < 2.
local statcols peer_region income_code group_size
bysort `group' (iso3): generate int group_size = _N
label variable group_size "Economies on the roster in this group"
foreach b of local ends {
    local start = `b' - 4
    bysort `group' (iso3): egen double median`b' = median(gdp_cagr`b')
    bysort `group' (iso3): egen double sd`b' = sd(gdp_cagr`b')
    bysort `group' (iso3): egen double min`b' = min(gdp_cagr`b')
    bysort `group' (iso3): egen double max`b' = max(gdp_cagr`b')
    replace sd`b' = . if gdp_peer_n`b' < 2
    bysort `group' (iso3): egen int users`b' = total(gdp_nfill`b' > 0)
    bysort `group' (iso3): egen int years`b' = total(gdp_nfill`b')
    rename gdp_peer_n`b' n`b'
    rename gdp_growth_peer`b' mean`b'
    foreach stat in median sd min max {
        label variable `stat'`b' "National CAGRs, `stat', `start'-`b' (fraction)"
    }
    label variable users`b' "Economies receiving peer growth, `start'-`b'"
    label variable years`b' "Annual rates replaced, `start'-`b'"
    local statcols `statcols' n`b' mean`b' median`b' sd`b' min`b' max`b' users`b' years`b'
}
bysort `group' (iso3): keep if _n == 1
keep `statcols'
order `statcols'
sort `group'
isid `group'
assert _N == 22
assert c(k) == 43
format mean* median* sd* min* max* %12.9f
foreach b of local ends {
    assert n`b' + users`b' <= group_size
    assert missing(mean`b') == (n`b' == 0)
    assert missing(sd`b') == (n`b' < 2)
    assert inrange(mean`b',min`b'-1e-12,max`b'+1e-12) if n`b' > 0
    quietly summarize n`b', meanonly
    assert r(sum) == cond(`b' == 2030,142,143)
}
label data "Beyond the SDGs - five-year GDP growth by WB region and income"
save "`stats'", replace

* F. Omit one eligible economy at a time across all relevant periods. Keep
* all national years fixed, including the first two Venezuelan observations.
* If the only donor is omitted the alternative level must remain missing.
use "`full'", clear
keep iso3 countryname `group' gdp_cagr*
rename iso3 omitted_iso3
rename countryname omitted_name
foreach b of local ends {
    rename gdp_cagr`b' donor`b'
}
save "`donors'", replace
use "`full'", clear
keep if gdp_imputed_ever
joinby `group' using "`donors'"
local uses
foreach b of local ends {
    generate byte used`b' = gdp_nfill`b' > 0 & !missing(donor`b')
    generate double alt`b' = gdp_growth_peer`b'
    replace alt`b' = (gdp_peer_n`b' * gdp_growth_peer`b' - donor`b') /   ///
        (gdp_peer_n`b' - 1) if used`b' & gdp_peer_n`b' > 1
    replace alt`b' = . if used`b' & gdp_peer_n`b' == 1
    local uses `uses' used`b'
}
keep if used2030 | used2035 | used2040 | used2045 | used2050
assert iso3 != omitted_iso3
isid iso3 omitted_iso3
assert _N == 100
generate double gdp2050_omit_usd = gdp2025_usd
forvalues y = 2026/2050 {
    local b = 5 * ceil(`y'/5)
    replace gdp2050_omit_usd = gdp2050_omit_usd *                          ///
        (1 + cond(gdp_imputed`y',alt`b',gdp_growth_original`y'))
}
generate double change_fraction = gdp2050_omit_usd/gdp2050_usd - 1
assert missing(change_fraction) == gdp_single_peer
assert omitted_iso3 == "YEM" if gdp_single_peer
keep iso3 omitted_iso3 omitted_name `uses' gdp2050_usd gdp2050_omit_usd change_fraction
order iso3 omitted_iso3 omitted_name `uses' gdp2050_usd gdp2050_omit_usd change_fraction
sort iso3 omitted_iso3

* G. Publish the validated tables. CSV rates are fractions and levels are
* full USD. The country audit reports only the 13 incomplete original paths.
export delimited using "`out'/02_gdp_sensitivity.csv", nolabel replace
use "`stats'", clear
save "`mid'/02_gdp_peer_statistics.dta", replace
export delimited using "`out'/02_gdp_peer_summary.csv", nolabel replace
use "`full'", clear
local audit iso3 countryname peer_region income_code sample_requirements_roster ///
    sample_spending sample_gap gdp_ssp_status `flags' gdp2025_usd gdp2030_usd ///
    gdp2035_usd gdp2040_usd gdp2045_usd gdp2050_usd `blockcols'
export delimited `audit' if !gdp_original_complete using "`out'/02_gdp_imputation_audit.csv", nolabel replace
save "`mid'/02_gdp_projections.dta", replace
display as result "Phase 2 complete. 151 wide records, 150 GDP paths and 22 peer groups."
