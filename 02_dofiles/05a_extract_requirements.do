/*******************************************************************************
 Phase 5A   Extract the 8 December 2026 cost workbook without altering it.
 Run 5A through 5D in order. Stata 16+, built-in commands, one row per ISO3.
 Each do-file takes an optional project root. master.do manages the session.
 The staging file preserves Excel units, missing inputs and currency precision.
*******************************************************************************/
version 16.0
args root
if `"`root'"' == "" local root "."
local book "`root'/Global WASH Cost Estimates, 08Dec2026.xlsx"
local mid "`root'/03_intermediate"
tempfile source driver
confirm file "`book'"

* Validate both header rows. Do not use firstrow, which would duplicate names.
import excel using "`book'", sheet("S3_Country") cellrange(A4:FT5) allstring clear
unab cols : AG-FT
local i 0
foreach path in Basic SM {
    foreach y in 2030 2040 2050 {
        foreach area in R U {
            foreach svc in W S H {
                foreach part in capnew opnew capex opex {
                    local ++i
                    local c : word `i' of `cols'
                    assert strtrim(`c'[1])=="`path' `y' `area' `svc'" & strtrim(`c'[2])=="`part'"
                }
            }
        }
    }
}
assert `i'==144

* Separate numeric import so the text headers cannot reduce precision.
import excel using "`book'", sheet("S3_Country") cellrange(A6:FT136) clear
keep B N AA AG-FT
rename B iso3
replace iso3=strtrim(iso3)
generate int guy_row=_n+5
isid iso3
assert _N==131 & strlen(iso3)==3
assert N==AA & N==(iso3!="CRI")
generate byte guy_report=N
generate byte req_f01_fix=(iso3=="BLR")
label variable guy_row "Row number in S3_Country"
label variable guy_report "Both S3 reporting flags equal one"
label variable req_f01_fix "Official F01 replaces six Belarus urban benchmarks"
drop N AA
local i 0
foreach path in basic sm {
    foreach y in 2030 2040 2050 {
        foreach a in r u {
            foreach s in w s h {
                foreach t in cn on ce oe {
                    local ++i
                    local c : word `i' of `cols'
                    local dest src_`path'_`y'_`a'_`s'_`t'
                    confirm numeric variable `c'
                    assert !missing(`c') & `c'>=0
                    rename `c' `dest'
                    recast double `dest'
                    label variable `dest' "S3_Country `c', annual USD millions before support"
                }
            }
        }
    }
}
sort iso3
save "`source'", replace

* Only these 50 rate and price fields enter the ten active service blocks.
* Empty behaviour-change entries stay missing in 05a. See 05c for arithmetic.
local cov Z AE AO AV BK BQ CD CL DC DG
local unit DS DT DW EH EI EL EQ ET FC FF FJ FK FL FM FQ FU FV FW FX GH GL GM GN GW GX HC HD HE HU HV IA IB IC ID IE IF IG IH II IJ
local bcc FJ FU GL HC IA IC IF IH
import excel using "`book'", sheet("Coverage & Cost Data") cellrange(A6:IJ136) clear
rename C iso3
replace iso3=strtrim(iso3)
isid iso3
assert _N==131
foreach x of local bcc {
    capture confirm variable `x', exact
    if _rc generate double `x'=.
}
keep iso3 `cov' `unit' Y BJ CC DB
foreach x in `cov' `unit' Y BJ CC DB {
    capture confirm string variable `x'
    if !_rc destring `x', replace
    confirm numeric variable `x'
    recast double `x'
}
rename (Y BJ CC DB) (req_yr_w req_yr_b req_yr_sm req_yr_h)
label variable req_yr_w "Water coverage year"
label variable req_yr_b "Basic sanitation coverage year"
label variable req_yr_sm "SM sanitation coverage year"
label variable req_yr_h "Hygiene coverage year"
generate byte req_year_flag=(req_yr_w!=2024 | req_yr_b!=2024 | req_yr_sm!=2024 | req_yr_h!=2024)
label variable req_year_flag "At least one coverage year differs from 2024 or is missing"
local inputorder
foreach x of local cov {
    local inputorder `inputorder' in_`x'
    assert inrange(`x',0,100)
    rename `x' in_`x'
    label variable in_`x' "Coverage & Cost Data `x' (percent)"
}
generate byte req_bcc_blank=0
foreach x of local unit {
    local inputorder `inputorder' in_`x'
    local optional : list x in bcc
    if !`optional' assert !missing(`x')
    if `optional' replace req_bcc_blank=req_bcc_blank+missing(`x')
    assert `x'>=0
    rename `x' in_`x'
    label variable in_`x' "Coverage & Cost Data `x' (USD per person)"
}
label variable req_bcc_blank "Blank behaviour change cells out of eight inputs"
generate byte req_cov_rw=in_AO>in_Z
generate byte req_cov_uw=in_AV>in_AE
generate byte req_cov_rs=in_CD>in_BK
generate byte req_cov_us=in_CL>in_BQ
generate byte req_cov_flags=req_cov_rw+req_cov_uw+req_cov_rs+req_cov_us
label variable req_cov_rw "Rural SM water exceeds at least basic"
label variable req_cov_uw "Urban SM water exceeds at least basic"
label variable req_cov_rs "Rural SM sanitation exceeds at least basic"
label variable req_cov_us "Urban SM sanitation exceeds at least basic"
label variable req_cov_flags "Number of area and service pairs with SM above at least basic"
quietly summarize req_cov_flags, meanonly
assert r(sum)==12
quietly count if req_cov_flags>0
assert r(N)==9
quietly summarize req_bcc_blank, meanonly
assert r(sum)==1042
merge 1:1 iso3 using "`source'", assert(match) nogen
quietly count if guy_report & req_year_flag
assert r(N)==31
save "`driver'", replace

* Use active support rates and discount factors, not historical display tabs.
import excel using "`book'", sheet("S3_Parameters") cellrange(A3:B12) clear
assert _N==10 & abs(B[1]-.105)<1e-10 & abs(B[2]-.20)<1e-10
assert abs(B[3]-.13)<1e-10 & abs(B[10]-.05)<1e-10
tempname rate cap om
scalar `rate'=B[10]
scalar `cap'=1+B[1]
scalar `om'=1+B[2]+B[3]
local j 3
foreach y in 2030 2040 2050 {
    local ++j
    tempname ann`y'
    scalar `ann`y''=B[`j']
    assert abs(`ann`y''-(1-(1+`rate')^(-(`y'-2024)))/`rate')<1e-10
}

* Only endpoints drive project horizons. Phase 4 checks all six benchmarks.
import excel iso3=B src_pop_r2024=L src_pop_r2030=M src_pop_r2040=O src_pop_r2050=Q ///
    src_pop_u2024=R src_pop_u2030=S src_pop_u2040=U src_pop_u2050=W ///
    using "`book'", sheet("Cost Algorithms") cellrange(A6:W136) clear
replace iso3=strtrim(iso3)
isid iso3
foreach a in r u {
    foreach y in 2024 2030 2040 2050 {
        local v src_pop_`a'`y'
        assert missing(`v')==(iso3=="BLR" & "`a'"=="u" & `y'==2050)
        recast double `v'
        label variable `v' "Original population `a' `y', thousands (Cost Algorithms)"
    }
}
merge 1:1 iso3 using "`driver'", assert(match) nogen
generate double p5_rate=`rate'
generate double p5_cap=`cap'
generate double p5_om=`om'
label variable p5_rate "Real discount rate"
label variable p5_cap "Capital multiplier including support"
label variable p5_om "Recurrent multiplier including support"
foreach y in 2030 2040 2050 {
    generate double p5_af`y'=`ann`y''
    label variable p5_af`y' "End-year annuity factor `y'"
}
order iso3 guy_row guy_report req_f01_fix req_yr_w req_yr_b req_yr_sm req_yr_h ///
    req_year_flag req_cov_rw req_cov_uw req_cov_rs req_cov_us req_cov_flags req_bcc_blank ///
    p5_rate p5_cap p5_om p5_af* `inputorder' src_pop_* src_basic_* src_sm_*
assert _N==131 & c(k)==223
label data "Cost inputs and original annual USD millions before support"
sort iso3
save "`mid'/05a_requirements_original.dta", replace
