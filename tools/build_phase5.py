"""Rebuild the Phase 5 release from the original cost book and Phase 4 master.

Python 3.10+, pandas and NumPy. Run from any directory. The four Stata files
are an independent implementation. Run tests/check_release.py after a build.
"""
from datetime import datetime
from itertools import product
from pathlib import Path
import math

import numpy as np
import pandas as pd
from pandas.io.stata import StataWriterUTF8
from build_phase4 import cells, GUY, MID, OUT, DOC

H = (2030, 2040, 2050)
LEVELS = ('basic', 'sm')
CASES = ('guy', 'req_eq', 'req_prog')
COMP = ('cn', 'on', 'ce', 'oe')
NATIVE = ('capnew', 'opnew', 'capex', 'opex')
COMP_NAME = ('new capital', 'new O&M', 'existing capital', 'existing O&M', 'total')
SVC = dict(w='water', s='sanitation', h='hygiene', wss='WSS', wash='WASH', si='sanitation increment')
AREA = dict(r='rural', u='urban', n='national')
COV = 'Z AE AO AV BK BQ CD CL DC DG'.split()
BCC = 'FJ FU GL HC IA IC IF IH'.split()
COST = ('DS DT DW EH EI EL EQ ET FC FF FJ FK FL FM FQ FU FV FW FX GH GL GM GN GW GX HC HD HE '
        'HU HV IA IB IC ID IE IF IG IH II IJ').split()
YEARS = dict(w='Y', b='BJ', sm='CC', h='DB')
RATES = (7,8,12,13,14,15,19,20,21,25,26,30,31,36,37,39,40,42,43,44,46,47,49,51,52,54,56)
FLAGS = {
    'guy_row':'Row number in S3_Country',
    'guy_report':'Both S3 reporting flags equal one',
    'req_f01_fix':'Official F01 replaces six Belarus urban benchmarks',
    'req_yr_w':'Water coverage year', 'req_yr_b':'Basic sanitation coverage year',
    'req_yr_sm':'SM sanitation coverage year', 'req_yr_h':'Hygiene coverage year',
    'req_year_flag':'At least one coverage year differs from 2024 or is missing',
    'req_cov_rw':'Rural SM water exceeds at least basic', 'req_cov_uw':'Urban SM water exceeds at least basic',
    'req_cov_rs':'Rural SM sanitation exceeds at least basic',
    'req_cov_us':'Urban SM sanitation exceeds at least basic',
    'req_cov_flags':'Number of area and service pairs with SM above at least basic',
    'req_bcc_blank':'Blank behaviour change cells out of eight inputs',
    **{f'req_water_low{y}':f'Original SM water cost below Basic in {y}' for y in H}
}
UNIT = '2025 USD per year'
STAGES = ('05a_requirements_original','05b_requirements_revised','05_master_requirements')


def letters(k):
    return (letters((k-1)//26) if k>26 else '') + chr(65+(k-1)%26)


def data(sheet, last, key, columns):
    df = cells(GUY, sheet, 6, last, [key] + columns).set_index(key, verify_integrity=True)
    assert df.index.str.fullmatch('[A-Z]{3}').all() and len(df)==131
    return df.sort_index()


def save(which, df, labels, formats=None, codes=None):
    path = MID / (STAGES[which]+'.dta')
    title = ['Cost inputs and original annual USD millions before support',
             'Cost roster with three annual requirements series, 2025 USD',
             'Beyond the SDGs - Phase 5 master, annual requirements in 2025 USD'][which]
    assert df.columns.is_unique and df.iso3.is_unique and df.shape[1]<=2048
    assert all(len(c)<=32 and 0<len(labels[c])<=80 for c in df)
    writer = StataWriterUTF8(path, df, version=118, write_index=False, data_label=title,
                             time_stamp=datetime(2026,12,25), variable_labels=labels, value_labels=codes)
    for j,c in enumerate(df):
        if formats and c in formats:
            writer.fmtlist[j]=formats[c]
        elif c.startswith(('req_eq_', 'req_prog_', 'guy_basic_', 'guy_sm_')):
            writer.fmtlist[j]='%20.2fc'
    writer.write_file()
    check = pd.read_stata(path, convert_categoricals=False)
    pd.testing.assert_frame_equal(df.reset_index(drop=True),check,check_dtype=False,check_exact=True)
    print(path.name, df.shape)


def extract(m):
    annual = [letters(i) for i in range(33,177)]
    hdr = cells(GUY,'S3_Country',4,5,annual)
    s3 = data('S3_Country',136,'B',['N','AA']+annual)
    idx = s3.index
    assert idx.equals(m.index[m.sample_req_raw==1])
    assert s3.N.eq(s3.AA).all() and s3.N.eq(m.loc[idx,'sample_req_main']).all()
    assert s3[annual].notna().all().all() and (s3[annual]>=0).all().all()
    ref = cells(GUY,'S3_Country',6,136,['B'])
    assert ref.B.is_unique
    ref = pd.Series(ref.index,index=ref.B).reindex(idx)
    dr = data('Coverage & Cost Data',136,'C',COV+COST+list(YEARS.values()))
    assert dr.index.equals(idx)
    dr = dr.reindex(columns=COV+COST+list(YEARS.values())).astype(float)
    assert dr[[c for c in COV+COST if c not in BCC]].notna().all().all()
    assert dr[COV].ge(0).all().all() and dr[COV].le(100).all().all()
    p = cells(GUY,'S3_Parameters',3,12,['B']).B
    r = float(p[12])
    assert (p[3],p[4],p[5],r)==(.105,.2,.13,.05)
    cfg = cells(GUY,'Distributions',3,117,['B','C'])
    assert cfg.at[3,'B']==r
    factors = np.array([sum((1+r)**(-t) for t in range(1,y-2024+1)) for y in H])
    np.testing.assert_allclose(p.loc[[6,7,8]],factors,rtol=1e-13)
    np.testing.assert_allclose(cfg.loc[[97,107,117],'C'].astype(float),factors/(np.array(H)-2024),rtol=1e-13)
    d = {j:float(cfg.at[j,'B']) for j in RATES}
    mult = np.array([1+p[3],1+p[4]+p[5]]*2)
    pvcols = [letters(30+26*b+2*h+5*k) for b,h,k in product(range(10),range(3),range(4))]
    ca = data('Cost Algorithms',136,'B',list('LMNOPQRSTUVW')+pvcols)
    assert ca.index.equals(idx) and ca[pvcols].notna().all().all()
    assert ca[pvcols].ge(0).all().all()
    flags = pd.DataFrame({'guy_row':ref.astype('int16'), 'guy_report':s3.N.astype('int8'),
                          'req_f01_fix':(idx=='BLR').astype('int8')},index=idx)
    for k,c in YEARS.items():
        flags['req_yr_'+k]=dr[c]
    flags['req_year_flag']=dr[list(YEARS.values())].ne(2024).any(axis=1).astype('int8')
    for nm,sm,ba in [('rw','AO','Z'),('uw','AV','AE'),('rs','CD','BK'),('us','CL','BQ')]:
        flags['req_cov_'+nm]=(dr[sm]>dr[ba]).astype('int8')
    flags['req_cov_flags']=flags.filter(like='req_cov_').sum(axis=1).astype('int8')
    flags['req_bcc_blank']=dr[BCC].isna().sum(axis=1).astype('int8')
    assert flags.req_cov_flags.sum()==12 and flags.req_bcc_blank.sum()==1042
    assert (flags.req_year_flag*flags.guy_report).sum()==31
    raw = {c:flags[c] for c in flags}
    labels = {'iso3':'Three-letter economy code', **{c:FLAGS[c] for c in flags}}
    for name,val in zip(['p5_rate','p5_cap','p5_om']+['p5_af'+str(y) for y in H],[r,*mult[:2],*factors]):
        raw[name]=val
        labels[name]={'p5_rate':'Real discount rate','p5_cap':'Capital multiplier including support',
                      'p5_om':'Recurrent multiplier including support'}.get(name,'End-year annuity factor '+name[-4:])
    for c in COV+COST:
        raw['in_'+c]=dr[c]
        labels['in_'+c]='Coverage & Cost Data '+c+(' (percent)' if c in COV else ' (USD per person)')
    for a,cols in zip('ru',('LMOQ','RSUW')):
        for y,c in zip((2024,*H),cols):
            name=f'src_pop_{a}{y}'
            raw[name]=ca[c]
            labels[name]=f'Cost Algorithms {c}, {AREA[a]} population {y} in thousands'
    orig={}
    checks = []
    for pos,(lv,y,a,s,i) in enumerate(product(LEVELS,H,'ru','wsh',range(4))):
        c=annual[pos]
        path='Basic' if lv=='basic' else 'SM'
        assert hdr.at[4,c]==f'{path} {y} {a.upper()} {s.upper()}' and hdr.at[5,c]==NATIVE[i]
        key=f'{lv}_{y}_{a}_{s}_{COMP[i]}'
        raw['src_'+key]=s3[c]
        labels['src_'+key]=f'S3_Country {c}, annual USD millions before support'
        orig[lv,y,a,s,COMP[i]]=s3[c].to_numpy()*1e6*mult[i]
        b={'w':0 if lv=='basic' else 2,'s':4,'h':8}[s]+(a=='u')
        cols=[letters(30+26*b+2*H.index(y)+5*i)]
        if s=='s' and lv=='sm':
            cols.append(letters(30+26*(b+2)+2*H.index(y)+5*i))
        rebuilt=ca[cols].sum(axis=1)/factors[H.index(y)]/1000
        err=(rebuilt-s3[c]).abs()*1e6
        assert err.max()<.01
        checks.append((lv,y,c,'+'.join(cols),err.max()))
    raw = pd.DataFrame(raw,index=idx)
    raw.index.name='iso3'
    save(0,raw.reset_index(),labels)
    return raw,flags,d,mult,orig,checks


def costs(raw, m, d, mult, scenario, population):
    """Rebuild annual components from physical volumes and price inputs.

    Use per-person rates for 10 service/area blocks, including the additional
    sanitation service chain. All calculations use people and full dollars.
    """
    def x(code):
        v=raw['in_'+code]
        if code in BCC:
            v=v.fillna(0)
        assert v.notna().all() and (v>=0).all()
        return v.to_numpy()
    # Each tuple gives coverage, new capital, full annual O&M for new users,
    # annual replacement and O&M for existing users. Keep the original B39
    # and B30 references. Changing these would change the source convention.
    rk=d[7]*x('DS')+d[8]*x('DT')
    ro=d[7]*x('EH')+d[8]*x('EI')
    sk=sum(d[j]*x(c) for j,c in zip((13,14,15),('FK','FL','FM')))
    so=sum(d[j]*x(c) for j,c in zip((13,14,15),('FV','FW','FX')))
    uk=d[20]*x('GM')+d[21]*x('GN')
    uo=d[20]*x('HD')+d[21]*x('HE')
    # Keep GH and HV exactly as supplied pending the two methodological queries.
    fk=d[25]*x('GW')+d[26]*x('GX')
    fo=d[25]*x('HU')+d[26]*x('HV')
    hk=d[30]*x('IA')
    ho=d[30]*x('IC')+x('ID')+x('IE')
    ik=d[31]*x('IF')
    io=d[30]*x('IH')+x('II')+x('IJ')
    rates=[
        ('Z',rk,ro,d[7]*x('DS')/d[36]+d[8]*x('DT')/d[37],ro),
        ('AE',x('EQ'),x('FC'),x('EQ')/d[40],x('FC')),
        ('AO',x('DW'),x('EL'),x('DW')/d[39],x('EL')),
        ('AV',x('ET'),x('FF'),x('ET')/d[39],x('FF')),
        ('BK',sk+d[12]*x('FJ'),so+d[12]*x('FU'),
         d[13]*x('FK')/d[42]+d[14]*x('FL')/d[43]+d[15]*x('FM')/d[44],so),
        ('BQ',uk+d[19]*x('GL'),uo+d[19]*x('HC'),d[20]*x('GM')/d[46]+d[21]*x('GN')/d[47],uo),
        ('CD',x('FQ'),x('GH'),x('FQ')/d[49],x('GH')),
        ('CL',fk,fo,d[25]*x('GW')/d[51]+d[26]*x('GX')/d[52],fo),
        ('DC',hk+x('IB'),ho,hk+x('IB')/d[54],ho),
        ('DG',ik+x('IG'),io,ik+x('IG')/d[56],io)]
    def pop(a,y):
        if population=='book':
            v=raw[f'src_pop_{a}{y}']
            # Empty W14 is interpreted as zero only in the uncorrected replay.
            assert set(v.index[v.isna()])==({'BLR'} if a=='u' and y==2050 else set())
            return v.fillna(0).to_numpy()*1000
        area = 'rur' if a=='r' else 'urb'
        suffix='_nat' if population=='F14' else ''
        return m.loc[raw.index,f'pop_{area}{suffix}{y}'].to_numpy(dtype=float)
    result={}
    for y in H:
        n=y-2024
        years=np.arange(1,n+1)
        w=(1+raw.p5_rate.iloc[0])**(-years)
        ramp=(years-.5)/n
        assert abs(ramp.mean()-.5)<1e-14
        weights = ramp if scenario=='req_prog' else np.full(n,.5)
        blocks=[]
        for i,(base,cap,op,repl,oldop) in enumerate(rates):
            a='ru'[i%2]
            old=pop(a,2024)*x(base)/100
            new=np.maximum(0,pop(a,y)-old)
            # End-of-year discounting and division by the same annuity factor.
            # Constant annual streams simplify to their undiscounted annual amount.
            profile=np.ones(n) if scenario=='guy' and i in (5,9) else weights
            ea=(new[:,None]*op[:,None]*profile)@w/w.sum()
            blocks.append(np.column_stack([new*cap/n,ea,old*repl,old*oldop])*mult)
        for lv,a,s in product(LEVELS,'ru','wsh'):
            u=int(a=='u')
            k={'w':0 if lv=='basic' else 2,'s':4,'h':8}[s]+u
            amt=blocks[k]
            if s=='s' and lv=='sm':
                amt=amt+blocks[6+u]
            for i,part in enumerate(COMP):
                result[lv,y,a,s,part]=amt[:,i]
    return result

def expand(prefix, raw, ix):
    """Create a consistent cube of service, area and component amounts."""
    records,labels={},{}
    for lv,y in product(LEVELS,H):
        for area in AREA:
            areas='ru' if area=='n' else area
            for service in SVC:
                if service=='si' and lv=='basic':
                    continue
                def amount(part):
                    if service=='si':
                        return sum(raw['sm',y,a,'s',part]-raw['basic',y,a,'s',part] for a in areas)
                    services={'wss':'ws','wash':'wsh'}.get(service,service)
                    return sum(raw[lv,y,a,s,part] for a in areas for s in services)
                parts=[amount(c) for c in COMP]
                for i,k in enumerate((*COMP,'')):
                    col=f'{prefix}_{lv}_{y}_{area}_{service}'+('_'+k if k else '')
                    records[col]=parts[i] if k else sum(parts)
                    title={'guy':'Original','req_eq':'Equal','req_prog':'Progressive'}[prefix]
                    labels[col]=f'{title} {lv.upper()} {y} {AREA[area]} {SVC[service]} {COMP_NAME[i]} (USD/yr)'
    df=pd.DataFrame(records,index=ix)
    assert df.shape==(131,495) and (df>=-.0001).all().all()
    return df,labels


def groups(df,m,national=False):
    rows=[]
    for name,flag in [('report','sample_req_main'),('matched','sample_gap_main')]:
        use=df.loc[m.loc[df.index,flag]==1]
        for lv,y in product(LEVELS,H):
            for s in ('w','s','h','wss','wash','si'):
                if lv=='basic' and s=='si':
                    continue
                amounts=[math.fsum(use[f'{prefix}_{lv}_{y}_n_{s}'])/1e9 for prefix in CASES]
                rows.append((name,len(use),lv,y,s,*amounts,amounts[2]-amounts[1],
                             100*(amounts[2]/amounts[1]-1)))
    return pd.DataFrame(rows,columns=['sample','economies','pathway','horizon','service',
                        'guy_bn' if not national else 'original_timing_bn','equal_bn','progressive_bn',
                        'change_bn','change_pct'])


def build():
    with pd.read_stata(MID/'04_master_population.dta',iterator=True) as r:
        m=r.read(convert_categoricals=False).set_index('iso3',verify_integrity=True)
        old_labels=r.variable_labels()
        fmt=dict(zip(r._varlist,r._fmtlist))
        codes=r.value_labels()
    assert m.shape==(151,426) and m.index.is_monotonic_increasing
    raw,flags,d,mult,original,errors=extract(m)
    rebuilt=costs(raw,m,d,mult,'guy','book')
    for k in original:
        np.testing.assert_allclose(rebuilt[k],original[k],rtol=0,atol=.01)
    main=[]
    alt=[]
    labels=FLAGS.copy()
    for prefix in CASES:
        first=original if prefix=='guy' else costs(raw,m,d,mult,prefix,'F01')
        frame,desc=expand(prefix,first,raw.index)
        main.append(frame)
        labels.update(desc)
        ar=costs(raw,m,d,mult,prefix,'F14')
        alt.append(expand(prefix,ar,raw.index)[0])
    cube=pd.concat(main,axis=1)
    s14=groups(pd.concat(alt,axis=1),m,True)
    result=groups(cube,m)
    external=cells(GUY,'Report Tables',45,60,list('BCDEFG'))
    table35=cells(GUY,'Report Tables',933,947,['F'])
    validate=[]
    ix=flags.guy_report==1
    for y in H:
        flags[f'req_water_low{y}']=(cube[f'guy_sm_{y}_n_w']<cube[f'guy_basic_{y}_n_w']-.01).astype('int8')
    for i,(lv,y) in enumerate(product(LEVELS,H)):
        col=letters(i+2)
        published=float(external.at[60,col])
        pv=float(external.at[45,col])
        af=float(raw[f'p5_af{y}'].iloc[0])
        calc=math.fsum(cube.loc[ix,f'guy_{lv}_{y}_n_wash'])/1e9
        cell_err=max(z[-1] for z in errors if z[:2]==(lv,y))
        assert abs(published-calc)*1e9<.01 and abs(pv-af*calc)*1e9<.02
        validate.append([lv,y,int(ix.sum()),y-2024,af,published,calc,1e9*(calc-published),pv,af*calc,cell_err])
        if y==2040:
            item=s14.query("sample=='report' and pathway==@lv and horizon==2040 and service=='wash'")
            # F14 is rounded to people in Phase 4. Verify to the displayed USD million.
            assert abs(float(table35.at[933 if lv=='basic' else 947,'F'])/1000-item.original_timing_bn.item())<.000001
    check=pd.DataFrame(validate,columns=['pathway','horizon','economies','payments','annuity_factor',
        'table12_bn','replica_bn','annual_diff_usd','table11_pv_bn','replica_pv_bn','max_cell_diff_usd'])
    revised=pd.concat([flags,cube],axis=1,verify_integrity=True)
    revised.index.name='iso3'
    master=m.join(revised,how='left',validate='1:1')
    assert master.shape==(151,426+len(FLAGS)+1485)
    assert master.loc[master.sample_req_raw==0,revised.columns].isna().all().all()
    save(1,revised.reset_index(),{'iso3':old_labels['iso3'],**labels})
    save(2,master.reset_index(),{**old_labels,**labels},fmt,codes)
    old=pd.read_csv(DOC/'04_master_population_dictionary.csv',keep_default_na=False)
    assert list(old.variable)==['iso3',*m]
    entries=old.to_dict('records')
    for col in revised:
        if col in FLAGS:
            source='S3_Country, Coverage & Cost Data and Phase 4'
            detail='See PROJECT.md for source cells and flag definitions.'
            unit='Indicator'
            if col.startswith('req_yr_'):
                unit='Year'
            if col in ('guy_row','req_bcc_blank','req_cov_flags'):
                unit='Count or row'
            notes='Missing outside the cost roster. '+('1 yes, 0 no.' if unit=='Indicator' else '')
        else:
            scenario=next(p for p in CASES if col.startswith(p+'_'))
            source={'guy':'S3_Country AG:FT and S3_Parameters B3:B5',
                    'req_eq':'F01, Coverage & Cost Data and Distributions',
                    'req_prog':'F01 with midyear commissioning and discounted O&M'}[scenario]
            unit=UNIT
            lv,y,a,s,*c=col[len(scenario)+1:].split('_')
            detail=f'{AREA[a]} {SVC[s]}, 2025-{y}. '+(
                {'cn':'Capital for new users','on':'O&M for new users','ce':'Replacement for existing users',
                 'oe':'O&M for existing users'}[c[0]] if c else 'All four components')
            if a!='n' and s in ('w','s','h') and c:
                pos=(LEVELS.index(lv)*72+H.index(int(y))*24+'ru'.index(a)*12+'wsh'.index(s)*4+COMP.index(c[0]))
                detail+=f'. Original S3 field {errors[pos][2]} from Cost Algorithms {errors[pos][3]}'
            notes='Includes support once. Use sample_req_main for reporting. '+(
                'SM sanitation less Basic. Already in the SM total.' if s=='si' else 'Missing for 20 absent cost records.')
        entries.append(dict(position=len(entries)+1,variable=col,description=labels[col],unit=unit,
                            source=source,detail=detail,codes_and_notes=notes,
                            populated=master[col].count(),blank_or_missing=master[col].isna().sum()))
    pd.DataFrame(entries).to_csv(DOC/'05_requirements_dictionary.csv',index=False)
    audit=master.reset_index()[['iso3','countryname','sample_req_raw','sample_req_main',
                  'sample_req_main_gdp','sample_spending','sample_gap_main',*FLAGS]]
    for name,table in [('requirements_validation',check),('scenario_comparison',result),
                       ('population_sensitivity',s14),('methodological_flags',audit)]:
        table.to_csv(OUT/f'05_{name}.csv',index=False,float_format='%.16g')
    print(result.query("sample=='matched' and service=='wss'").round(5).to_string(index=False))


if __name__=='__main__':
    if not __debug__:
        raise RuntimeError('Keep validation enabled. Run without -O.')
    build()
