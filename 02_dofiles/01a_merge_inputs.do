/*******************************************************************************
 01A  |  Assemble the 2025 baseline from two sources
 Called by master.do with the project directory as its first argument.
 Result in memory, one record for each ISO3 in the country workbook.

 Source 1   Beyond_SDGs_Country_Groups_2026_12_06.xlsx, Countries, rows 8-158
            Use column S for the agreed 2025 GDP and T for its source.
 Source 2   dashboard_country.dta, GitHub revision aae0781e77a7247e5dbb31e51fbd258b0b56f60c
            Retain the original 18 GDP shares, six source codes, population,
            mean government expenditure share and three estimation indicators.

 The earlier analytical dataset has no role in this build. The source files
 remain unchanged. Excel's former recovery status and spending roster would
 exclude Guinea-Bissau, so calculate coverage from the available estimates.
*******************************************************************************/
version 16.0
args root
if `"`root'"' == "" local root "."
tempfile shares

* Select exact input names. Dashboard GDP, population aliases, lev_*, pc_*,
* exp_*, exp_usd, infrastructure indicators, earlier groupings, predictions,
* dashboard filters and obsolete aggregation fields never enter the merge.
* The standalone variable exp is a historical percentage and is kept as such.
local rates
foreach s in water wss {
    foreach c in te ce re {
        foreach b in lower middle upper {
            local rates `rates' `c'_`s'_`b'
        }
    }
}
use countrycode pop2025 exp boost soe_share soe_is_own                       ///
    src_te_water src_ce_water src_re_water                                  ///
    src_te_watersan src_ce_watersan src_re_watersan `rates'                 ///
    using "`root'/01_raw/dashboard_country.dta", clear

rename countrycode iso3
rename exp govexp_pctgdp
replace iso3 = upper(strtrim(iso3))
assert regexm(iso3,"^[A-Z][A-Z][A-Z]$")
isid iso3
assert _N == 132
foreach v of local rates {
    confirm numeric variable `v'
    assert !missing(`v') & `v' >= 0
}
save "`shares'", replace

* Select only country attributes, the original requirements roster and 2025 GDP.
* Column U is a legacy availability flag, not a government expenditure amount.
* Columns M:R, U:V and BG contain old coverage or recovery logic and are omitted.
* Columns Y:AS hold growth inputs and projections and belong to the next stage.
* Use the workbook's FY2027 classifications. For example, Ethiopia is low income
* in column X. No competing dashboard classification survives in the output.
import excel iso3=B countryname=C lldc=D ldc=E sids=F fcv27=G fragility27=H  ///
    fcs26=I hipc=J hipc_stage=K sample_requirements_roster=L                  ///
    gdp2025_usd=S gdpsrc2025=T lending=W income=X                            ///
    waterstress=AT waterstress_cat=AU waterstress_year=AV waterstress_status=AW ///
    sdgregion=AX wbregion=BD wbsubregion=BF                                 ///
    using "`root'/01_raw/Beyond_SDGs_Country_Groups_2026_12_06.xlsx",       ///
    sheet("Countries") cellrange(A8:BF158) clear

replace iso3 = upper(strtrim(iso3))
assert regexm(iso3,"^[A-Z][A-Z][A-Z]$")
isid iso3
assert _N == 151
foreach v in countryname hipc_stage gdpsrc2025 lending income waterstress_cat ///
             waterstress_status sdgregion wbregion wbsubregion {
    confirm string variable `v'
    replace `v' = strtrim(`v')
}
* Destring only when Excel returned a mixed-type column. Unexpected text stops
* the run. Preserve the fractional scale for water stress, where 1 means 100%.
foreach v in lldc ldc sids fcv27 fragility27 fcs26 hipc sample_requirements_roster ///
             gdp2025_usd waterstress waterstress_year {
    capture confirm string variable `v'
    if !_rc {
        destring `v', replace
    }
    confirm numeric variable `v'
}
foreach v in lldc ldc sids fcv27 fragility27 fcs26 hipc sample_requirements_roster {
    assert inlist(`v',0,1)
    recast byte `v'
}
recast double gdp2025_usd waterstress
recast int waterstress_year
assert gdp2025_usd > 0 if !missing(gdp2025_usd)
assert !missing(countryname, gdpsrc2025, wbregion, income)
assert inlist(wbsubregion, "AFE","AFW") if wbregion == "SSA"

* Workbook is the master. Stop for duplicate codes or any dashboard-only code.
* Nineteen workbook rows have no spending record. Their numeric fields stay missing.
merge 1:1 iso3 using "`shares'", assert(master match) generate(_link)
quietly count if _link == 3
assert r(N) == 132
quietly count if _link == 1
assert r(N) == 19
assert !missing(gdp2025_usd) if _link == 3
assert !missing(te_wss_lower, te_water_lower) if _link == 3
drop _link
recast double govexp_pctgdp
recast long pop2025
sort iso3
