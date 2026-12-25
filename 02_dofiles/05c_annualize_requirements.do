/*******************************************************************************
 Phase 5C   Rebuild service costs and compare O&M timing, 2025-2030/40/50
 Units for all three final series are equivalent annual 2025 USD with support.
 No additional discounting of the already annualized S3 amounts.
*******************************************************************************/
version 16.0
args root
if `"`root'"' == "" local root "."
local book "`root'/Global WASH Cost Estimates, 08Dec2026.xlsx"
local mid "`root'/03_intermediate"
tempfile inputs annuals
tempname report
local flags guy_row guy_report req_f01_fix req_yr_w req_yr_b req_yr_sm req_yr_h ///
    req_year_flag req_cov_rw req_cov_uw req_cov_rs req_cov_us req_cov_flags req_bcc_blank
local benchmarks 2024 2030 2040 2050

* Read active technology shares and lifetimes. Subscripts are row numbers.
import excel using "`book'", sheet("Distributions") cellrange(A3:B56) clear
assert _N==54 & abs(B[1]-.05)<1e-10
foreach j in 7 8 12 13 14 15 19 20 21 25 26 30 31 36 37 39 40 42 43 44 46 47 49 51 52 54 56 {
    tempname d`j'
    scalar `d`j''=B[`j'-2]
    assert !missing(`d`j'') & `d`j''>=0
    if `j'>=36 assert `d`j''>0
}
assert abs(`d7'+`d8'-1)<1e-12 & abs(`d13'+`d14'+`d15'-1)<1e-12
assert abs(`d20'+`d21'-1)<1e-12 & abs(`d25'+`d26'-1)<1e-12

use "`mid'/05a_requirements_original.dta", clear
local pops
foreach y of local benchmarks {
    local pops `pops' pop_rur`y' pop_urb`y' pop_rur_nat`y' pop_urb_nat`y'
}
merge 1:1 iso3 using "`mid'/04_master_population.dta", ///
    keepusing(`pops' sample_req_raw sample_req_main sample_gap_main pop_guy_diff) ///
    assert(match using) keep(match) nogen
assert _N==131 & sample_req_raw==1
assert guy_report==sample_req_main & req_f01_fix==pop_guy_diff
foreach y of local benchmarks {
    assert round(src_pop_r`y'*1000)==pop_rur`y'
    assert round(src_pop_u`y'*1000)==pop_urb`y' if !req_f01_fix
    assert pop_rur`y'+pop_urb`y'==pop_rur_nat`y'+pop_urb_nat`y'
}
* Belarus is rebuilt using F01 at each endpoint. Phase 4 also fixes 2035
* and 2045. Only 2024 and the target year enter the core cost formulas.
* Preserve blanks in the source file and mimic Excel arithmetic only here.
foreach c in FJ FU GL HC IA IC IF IH {
    replace in_`c'=0 if missing(in_`c')
}

* Per-person rates. k is capital, o is annual O&M, e is replacement and
* m is annual O&M for existing service. Subscripts identify service blocks.
* 1 and 2 basic water, 3 and 4 SM water, 5 and 6 basic sanitation,
* 7 and 8 incremental SM sanitation, 9 and 10 hygiene. Odd numbers are rural.
generate double k1=`d7'*in_DS+`d8'*in_DT
generate double o1=`d7'*in_EH+`d8'*in_EI
generate double e1=`d7'*in_DS/`d36'+`d8'*in_DT/`d37'
generate double m1=o1
generate double k2=in_EQ
generate double o2=in_FC
generate double e2=k2/`d40'
generate double m2=o2
generate double k3=in_DW
generate double o3=in_EL
generate double e3=k3/`d39'
generate double m3=o3
generate double k4=in_ET
generate double o4=in_FF
generate double e4=k4/`d39'
generate double m4=o4
generate double k5=`d12'*in_FJ+`d13'*in_FK+`d14'*in_FL+`d15'*in_FM
generate double m5=`d13'*in_FV+`d14'*in_FW+`d15'*in_FX
generate double o5=`d12'*in_FU+m5
generate double e5=`d13'*in_FK/`d42'+`d14'*in_FL/`d43'+`d15'*in_FM/`d44'
generate double k6=`d19'*in_GL+`d20'*in_GM+`d21'*in_GN
generate double m6=`d20'*in_HD+`d21'*in_HE
generate double o6=`d19'*in_HC+m6
generate double e6=`d20'*in_GM/`d46'+`d21'*in_GN/`d47'

* Decisions still open. Retain the recurrent rural maintenance allowance
* in GH and the HP-HK sewerage differential embedded in HV without changes.
generate double k7=in_FQ
generate double o7=in_GH
generate double e7=k7/`d49'
generate double m7=o7
generate double k8=`d25'*in_GW+`d26'*in_GX
generate double o8=`d25'*in_HU+`d26'*in_HV
generate double e8=`d25'*in_GW/`d51'+`d26'*in_GX/`d52'
generate double m8=o8
generate double k9=`d30'*in_IA+in_IB
generate double o9=`d30'*in_IC+in_ID+in_IE
generate double e9=`d30'*in_IA+in_IB/`d54'
generate double m9=o9
generate double k10=`d31'*in_IF+in_IG
generate double o10=`d30'*in_IH+in_II+in_IJ
generate double e10=`d31'*in_IF+in_IG/`d56'
generate double m10=o10
* B39 is intentional in block 3. The book uses B30 for urban hygiene O&M.
* IH is blank throughout. Keep these references for exact replication.
forvalues i=1/10 {
    assert !missing(k`i',o`i',e`i',m`i') & min(k`i',o`i',e`i',m`i')>=0
}
save "`inputs'", replace

* First repeat the analysis with F14 for the separate sensitivity table.
* Then compute the F01 series used in the country files.
local covers Z AE AO AV BK BQ CD CL DC DG
tempname af ramp total weight
foreach pop in F14 F01 {
    use "`inputs'", clear
    local def ""
    if "`pop'"=="F14" local def "_nat"
    foreach y in 2030 2040 2050 {
        local n=`y'-2024
        scalar `af'=0
        scalar `ramp'=0
        scalar `total'=0
        forvalues t=1/`n' {
            scalar `weight'=(1+p5_rate[1])^(-`t')
            scalar `af'=`af'+`weight'
            scalar `ramp'=`ramp'+`weight'*(`t'-.5)/`n'
            scalar `total'=`total'+(`t'-.5)/`n'
        }
        assert abs(`af'-p5_af`y')<1e-10 & abs(`total'-`n'*.5)<1e-12
        scalar `ramp'=`ramp'/`af'
        assert inrange(`ramp',0,.5)
        display as text "`pop'  `y'  new O&M factor  " as result %12.9f `ramp'

        * All ten blocks use the same endpoint approach. Do not cap SM at Basic.
        * The full annual charge for all new users is b#on before timing.
        forvalues i=1/10 {
            local c : word `i' of `covers'
            local a=cond(mod(`i',2)==1,"rur","urb")
            local base pop_`a'`def'2024
            local target pop_`a'`def'`y'
            assert !missing(`base',`target',in_`c')
            generate double old=`base'*in_`c'/100
            generate double new=max(0,`target'-old)
            generate double b`i'cn=new*k`i'*p5_cap/`n'
            generate double b`i'on=new*o`i'*p5_om
            generate double b`i'ce=old*e`i'*p5_cap
            generate double b`i'oe=old*m`i'*p5_om
            drop old new
        }
        foreach lv in basic sm {
            foreach a in r u {
                foreach s in w s h {
                    local i=cond("`s'"=="w",cond("`lv'"=="basic",1,3),cond("`s'"=="s",5,9))+("`a'"=="u")
                    local z=`i'+2
                    foreach t in cn on ce oe {
                        local id `lv'_`y'_`a'_`s'_`t'
                        local support=cond(inlist("`t'","cn","ce"),"p5_cap","p5_om")
                        generate double flow=b`i'`t'
                        generate double original=flow
                        * Guy charges all years for urban Basic sanitation and
                        * hygiene. The SM service chain is already at half.
                        if "`t'"=="on" & !inlist(`i',6,10) replace original=original*.5
                        if "`lv'"=="sm" & "`s'"=="s" {
                            replace flow=flow+b`z'`t'
                            replace original=original+b`z'`t'*cond("`t'"=="on",.5,1)
                        }
                        if "`pop'"=="F01" {
                            generate double guy_`id'=src_`id'*1e6*`support'
                            assert abs(guy_`id'-original)<.01 if !req_f01_fix | "`a'"=="r"
                        }
                        else {
                            generate double guy_`id'=original
                        }
                        * This applies .5 or the discounted ramp to full O&M
                        * exactly once. Other annual flows stay the same.
                        generate double req_eq_`id'=flow*cond("`t'"=="on",.5,1)
                        generate double req_prog_`id'=flow*cond("`t'"=="on",`ramp',1)
                        assert req_prog_`id'<=req_eq_`id'+.01
                        drop flow original
                    }
                }
            }
        }
        drop b1cn-b10oe
    }
    * Trim the inputs before generating the wider output fields.
    keep iso3 `flags' sample_gap_main guy_basic_* guy_sm_* req_eq_* req_prog_*
    foreach p in guy req_eq req_prog {
        local scenario=cond("`p'"=="guy","Original",cond("`p'"=="req_eq","Equal","Progressive"))
        foreach lv in basic sm {
            local path=upper("`lv'")
            local services w s h wss wash
            if "`lv'"=="sm" local services `services' si
            foreach y in 2030 2040 2050 {
                local st `p'_`lv'_`y'
                foreach a in r u n {
                    local area=cond("`a'"=="r","rural",cond("`a'"=="u","urban","national"))
                    foreach s of local services {
                        local service=upper("`s'")
                        if "`s'"=="w" local service water
                        if "`s'"=="s" local service sanitation
                        if "`s'"=="h" local service hygiene
                        if "`s'"=="si" local service "sanitation increment"
                        local stem `st'_`a'_`s'
                        foreach t in cn on ce oe {
                            local v `stem'_`t'
                            if "`a'"=="n" {
                                generate double `v'=`st'_r_`s'_`t'+`st'_u_`s'_`t'
                            }
                            else if "`s'"=="wss" {
                                generate double `v'=`st'_`a'_w_`t'+`st'_`a'_s_`t'
                            }
                            else if "`s'"=="wash" {
                                generate double `v'=`st'_`a'_wss_`t'+`st'_`a'_h_`t'
                            }
                            else if "`s'"=="si" {
                                * Diagnostic only. The SM pathway includes this amount.
                                generate double `v'=`st'_`a'_s_`t'-`p'_basic_`y'_`a'_s_`t'
                            }
                            local kind=cond("`t'"=="cn","new capital",cond("`t'"=="on","new O&M", ///
                                cond("`t'"=="ce","existing capital","existing O&M")))
                            label variable `v' "`scenario' `path' `y' `area' `service' `kind' (USD/yr)"
                            assert !missing(`v') & `v'>=-.0001
                        }
                        generate double `stem'=`stem'_cn+`stem'_on+`stem'_ce+`stem'_oe
                        label variable `stem' "`scenario' `path' `y' `area' `service' total (USD/yr)"
                        assert !missing(`stem') & `stem'>=-.0001
                    }
                }
            }
        }
    }

    local orig guy_bn
    local target 05_scenario_comparison
    if "`pop'"=="F14" {
        local orig original_timing_bn
        local target 05_population_sensitivity
    }
    postfile `report' str7 sample int economies str5 pathway int horizon str4 service ///
        double `orig' equal_bn progressive_bn change_bn change_pct using "`annuals'", replace
    tempname value0 value1 value2
    foreach sample in report matched {
        local flag=cond("`sample'"=="report","guy_report","sample_gap_main")
        quietly count if `flag'==1
        local num=r(N)
        assert `num'==cond("`sample'"=="report",130,111)
        foreach lv in basic sm {
            local services w s h wss wash
            if "`lv'"=="sm" local services `services' si
            foreach y in 2030 2040 2050 {
                foreach s of local services {
                    local j 0
                    foreach p in guy req_eq req_prog {
                        quietly summarize `p'_`lv'_`y'_n_`s' if `flag'==1, meanonly
                        scalar `value`j''=r(sum)/1e9
                        assert r(N)==`num'
                        local ++j
                    }
                    assert `value1'>0 & `value2'<=`value1'+1e-10
                    if "`pop'"=="F14" & "`sample'"=="report" & "`s'"=="wash" & `y'==2040 {
                        * Table 35 uses fractional persons. The Phase 4 F14 series
                        * uses whole persons. The aggregate tolerance is USD 1,000.
                        assert abs(`value0'-cond("`lv'"=="basic",345.957070551188,791.942212328775))<1e-6
                    }
                    post `report' ("`sample'") (`num') ("`lv'") (`y') ("`s'") ///
                        (`value0') (`value1') (`value2') (`value2'-`value1') ///
                        (100*(`value2'/`value1'-1))
                }
            }
        }
    }
    postclose `report'
    if "`pop'"=="F01" {
        drop sample_gap_main
        foreach y in 2030 2040 2050 {
            generate byte req_water_low`y'=guy_sm_`y'_n_w<guy_basic_`y'_n_w-.01
            label variable req_water_low`y' "Original SM water cost below Basic in `y'"
        }
        * Keep the dictionary order regardless of Excel column order.
        local ordered
        foreach p in guy req_eq req_prog {
            foreach lv in basic sm {
                local services w s h wss wash
                if "`lv'"=="sm" local services `services' si
                foreach y in 2030 2040 2050 {
                    foreach a in r u n {
                        foreach s of local services {
                            local stem `p'_`lv'_`y'_`a'_`s'
                            local ordered `ordered' `stem'_cn `stem'_on `stem'_ce `stem'_oe `stem'
                        }
                    }
                }
            }
        }
        order iso3 `flags' req_water_low* `ordered'
        format guy_basic_* guy_sm_* req_eq_* req_prog_* %20.2fc
        isid iso3
        assert _N==131 & c(k)==1503
        label data "Cost roster with three annual requirements series, 2025 USD"
        sort iso3
        save "`mid'/05b_requirements_revised.dta", replace
    }
    use "`annuals'", clear
    assert _N==66
    format `orig'-change_pct %23.16g
    export delimited using "`root'/04_outputs/`target'.csv", replace
}
