/*******************************************************************************
 Phase 5B   Verify all 144 S3 fields against the 120 discounted inputs.
 Reconcile WASH with Report Tables 11 and 12 before changing any assumption.
 Values in Cost Algorithms are PV in USD thousands. S3 holds annual millions.
 No output is a spending gap. All comparisons use full precision.
*******************************************************************************/
version 16.0
args root
if `"`root'"' == "" local root "."
local book "`root'/Global WASH Cost Estimates, 08Dec2026.xlsx"
local mid "`root'/03_intermediate"
tempfile validation
tempname audit annual pv maxerr
* Read numeric rows separately so mixed label rows never coerce the totals.
matrix `annual'=J(1,6,.)
matrix `pv'=J(1,6,.)
foreach row in 45 60 {
    import excel using "`book'", sheet("Report Tables") cellrange(A`row':G`row') clear
    local j 0
    foreach c in B C D E F G {
        local ++j
        confirm numeric variable `c'
        assert !missing(`c'[1])
        if `row'==45 matrix `pv'[1,`j']=`c'[1]
        if `row'==60 matrix `annual'[1,`j']=`c'[1]
    }
}

* Service blocks A/B basic water, C/D SM water, E/F basic sanitation,
* G/H additional sanitation service chain, I/J hygiene. R precedes U.
import excel using "`book'", sheet("Cost Algorithms") cellrange(A6:JW136) clear
rename B iso3
replace iso3=strtrim(iso3)
isid iso3
local endpoints D I N S F K P U H M R W
local keep
foreach b in A B C D E F G H I J {
    foreach c of local endpoints {
        local keep `keep' `b'`c'
        assert !missing(`b'`c') & `b'`c'>=0
    }
}
keep iso3 `keep'
merge 1:1 iso3 using "`mid'/05a_requirements_original.dta", assert(match) nogen
assert _N==131
quietly count if guy_report==1
assert r(N)==130
postfile `audit' str5 pathway int horizon economies payments double annuity_factor ///
    table12_bn replica_bn annual_diff_usd table11_pv_bn replica_pv_bn max_cell_diff_usd ///
    using "`validation'", replace
local j 0
local verified 0
foreach lv in basic sm {
    local pos 0
    foreach y in 2030 2040 2050 {
        local ++j
        local n=`y'-2024
        scalar `maxerr'=0
        generate double total=0
        foreach a in r u {
            foreach s in w s h {
                if "`s'"=="w" & "`lv'"=="basic" local b=cond("`a'"=="r","A","B")
                if "`s'"=="w" & "`lv'"=="sm"    local b=cond("`a'"=="r","C","D")
                if "`s'"=="s" local b=cond("`a'"=="r","E","F")
                if "`s'"=="h" local b=cond("`a'"=="r","I","J")
                local extra=cond("`a'"=="r","G","H")
                local i `pos'
                foreach t in cn on ce oe {
                    local ++i
                    local c : word `i' of `endpoints'
                    local src src_`lv'_`y'_`a'_`s'_`t'
                    generate double amount=`b'`c'
                    if "`lv'"=="sm" & "`s'"=="s" replace amount=amount+`extra'`c'
                    generate double diff=abs(`src'-amount/p5_af`y'/1000)*1e6
                    assert diff<.01
                    quietly summarize diff, meanonly
                    scalar `maxerr'=max(`maxerr',r(max))
                    local verified=`verified'+_N
                    replace total=total+`src'*cond(inlist("`t'","cn","ce"),p5_cap,p5_om)
                    drop amount diff
                }
            }
        }
        quietly summarize total if guy_report==1, meanonly
        tempname result present
        scalar `result'=r(sum)/1000
        scalar `present'=`result'*p5_af`y'[1]
        assert abs(`result'-`annual'[1,`j'])*1e9<.01
        assert abs(`present'-`pv'[1,`j'])*1e9<.02
        post `audit' ("`lv'") (`y') (130) (`n') (p5_af`y'[1]) ///
            (`annual'[1,`j']) (`result') ((`result'-`annual'[1,`j'])*1e9) ///
            (`pv'[1,`j']) (`present') (`maxerr')
        drop total
        local pos=`pos'+4
    }
}
postclose `audit'
assert `verified'==18864
use "`validation'", clear
assert _N==6
format annuity_factor-max_cell_diff_usd %23.16g
export delimited using "`root'/04_outputs/05_requirements_validation.csv", replace
display as result "Reconciled 18,864 annual country components and all six WASH totals."
