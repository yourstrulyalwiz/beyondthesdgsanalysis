"""Phase 6 release builder. Independent Stata workflow in 02_dofiles/06*.do.

From the repository root run python tools/build_phase6.py, then
python tests/check_release.py. Uses only Phase 5 inputs and the project's
existing Python dependencies. Does not write to earlier phases.
"""
from datetime import datetime
from itertools import product

import numpy as np
import pandas as pd
from pandas.io.stata import StataWriterUTF8
from build_phase4 import MID, OUT, DOC

YEARS = (2030, 2040, 2050)
PROFILES = ('eq', 'prog')
LEVELS = ('basic', 'sm')
SERVICES = ('w', 's', 'h', 'wss', 'wash')
AREAS = ('r', 'u', 'n')
SCOPE = ('new', 'old', 'all')
BOUNDS = dict(lo='lower', mid='middle', hi='upper')
IDS = 'iso3 countryname peer_region income_code sample_req_raw sample_req_main sample_req_main_gdp sample_spending sample_gap_main'.split()
FLAGS = ['zero_re_wss', 'peer_wss']
POP = [f'epop_{a}_{y}' for y in YEARS for a in AREAS]
MONEY = '2025 USD/year'
UNITS = dict(usd=MONEY, pc='2025 USD/person/year', gdp='% of GDP')
METRICS = dict(bk='Base CapEx', bo='Base OpEx', base='Base total',
               dc='Direct capital support', do='Direct operating support',
               io='Indirect operating support', add='All support',
               ck='CapEx with support', co='OpEx with support', lc='Lifecycle total')
GAPS = dict(net='Net gap', pos='Positive shortfall', off='Spending above requirement',
            cap='Capital gap', rec='Recurrent gap')
TITLE = 'Beyond the SDGs - Phase 6 '
GROUPS = ['AFE','AFW','EAP','ECA','LAC','MNAP','SAR','LIC','LMIC','UMIC',
          'no_china','no_peer_spend','no_peer_gdp','nonzero_re']
BASE = ('cn', 'on', 'ce', 'oe')


def read_source():
    with pd.read_stata(MID/'05_master_requirements.dta', iterator=True) as reader:
        src = reader.read(convert_categoricals=False)
        meta = reader.variable_labels(),dict(zip(reader._varlist,reader._fmtlist)),reader.value_labels()
    assert src.shape == (151,1929) and src.iso3.is_unique and src.iso3.is_monotonic_increasing
    assert src[IDS[-5:]].sum().tolist() == [131,130,129,132,111]
    assert src.sample_gap_main.eq(src.sample_req_main_gdp * src.sample_spending).all()
    raw = pd.read_stata(MID/'05a_requirements_original.dta',convert_categoricals=False)
    for key,value in [('p5_rate',.05),('p5_cap',1.105),('p5_om',1.33)]:
        assert (raw[key]-value).abs().max()<1e-12 and raw[key].count()==131
    return src,meta


def check(a,b,tol=.01):
    np.testing.assert_allclose(a,b,rtol=0,atol=tol,equal_nan=True)


def write_data(stem,df,title,labels,meta):
    old,formats,values = meta
    assert df.shape[1]<=2048 and df.columns.is_unique and df.iso3.is_unique
    names = {v:labels.get(v,old.get(v,'')) for v in df}
    assert all(len(v)<=32 and 0<len(s)<=80 for v,s in names.items())
    path = MID/(stem+'.dta')
    writer=StataWriterUTF8(path,df,version=118,write_index=False,time_stamp=datetime(2026,12,25),
                           variable_labels=names,data_label=TITLE+title,
                           value_labels={c:v for c,v in values.items() if c in df})
    for i,c in enumerate(df):
        if c in formats:
            writer.fmtlist[i]=formats[c]
        elif c in FLAGS:
            writer.fmtlist[i]='%8.0g'
        else:
            writer.fmtlist[i]='%15.6fc' if (c.endswith(('_pc','_gdp')) or c.startswith('cov_') or
                  stem.endswith(('_gdp','_pc'))) else '%20.2fc'
    writer.write_file()
    restored=pd.read_stata(path,convert_categoricals=False)
    pd.testing.assert_frame_equal(df,restored,check_dtype=False,check_exact=True)
    print(stem,*df.shape)


def frame(df,cols):
    return pd.concat([df,pd.DataFrame(cols,index=df.index)],axis=1)


def base_inputs(m,meta):
    values,labels={},{}
    for t,l,y,a,s,k in product(PROFILES,LEVELS,YEARS,AREAS,SERVICES,BASE):
        tag=f'{t}_{l}_{y}_{a}_{s}_{k}'
        values['b_'+tag]=m['req_'+tag]/(1.105 if k in ('cn','ce') else 1.33)
        labels['b_'+tag]=f'Before support {tag} (USD/yr)'
    df=frame(m[IDS],values)
    write_data('06a_base',df,'annual costs before support',labels,meta)
    return df


def requirements(m,base,y,meta):
    out,labels={},{}
    for t,l,a,s in product(PROFILES,LEVELS,AREAS,SERVICES):
        tag=f'{t}_{l}_{y}_{a}_{s}'
        cn,on,ce,oe=[base[f'b_{tag}_{k}'] for k in BASE]
        for scope,bk,bo in [('new',cn,on),('old',ce,oe),('all',cn+ce,on+oe)]:
            dc,di,ind=.105*bk,.20*bo,.13*bo
            ck,co=bk+dc,bo+di+ind
            v=[bk,bo,bk+bo,dc,di,ind,dc+di+ind,ck,co,ck+co]
            for (code,desc),arr in zip(METRICS.items(),v):
                key=f'{code}_{tag}_{scope}'
                out[key]=arr
                labels[key]=f'{desc} {tag} {scope}'
        check(out['lc_'+tag+'_all'],m['req_'+tag])
        for metric in METRICS:
            check(out[metric+'_'+tag+'_all'],out[metric+'_'+tag+'_new']+out[metric+'_'+tag+'_old'])
    df=frame(base[IDS],out)
    write_data(f'06_req_{y}_usd',df,f'{y} requirements, annual 2025 USD',labels,meta)
    return df,labels


def indicators(m,meta):
    active=m.sample_spending.eq(1)
    values={'zero_re_wss':(m.re_wss_middle.eq(0)).astype(float).where(active),
            'peer_wss':m.src_te_watersan.eq(2).astype(float).where(active)}
    labels={'zero_re_wss':'Dashboard recurrent WSS estimate is zero, middle spending',
            'peer_wss':'Total WSS spending is a region-income estimate'}
    for y in YEARS:
        years=np.arange(2025,y+1)
        weights=1.05**(2024.-years)
        values[f'eaa_gdp_{y}']=m[f'eaa_gdp_{y}']
        for a,stem in zip(AREAS,['pop_rur','pop_urb','pop']):
            key=f'epop_{a}_{y}'
            values[key]=np.average(m[[f'{stem}{j}' for j in years]],axis=1,weights=weights)
            assert (values[key]>0).all()
            labels[key]=f'F01 {a}, discount-weighted population 2025-{y} (people)'
        check(values[f'epop_r_{y}']+values[f'epop_u_{y}'],values[f'epop_n_{y}'],1e-5)
        for comp,b in product(('te','ce','re'),BOUNDS.values()):
            k=f'eaa_{comp}_wss_{b}_{y}'
            values[k]=m[k]
            values[k+'_pc']=m[k]/values[f'epop_n_{y}']
            values[k+'_gdp']=m[k]*100/m[f'eaa_gdp_{y}']
            labels[k+'_pc']=f'Annual WSS {comp} {b} {y}, 2025 USD/person'
            labels[k+'_gdp']=f'Annual WSS {comp} {b} {y}, % of equivalent GDP'
    df=frame(m[IDS],values)
    write_data('06c_indicators',df,'F01, GDP and national WSS spending',labels,meta)
    return df,labels


def normalize(df,y,labels,den,meta):
    cols=df.columns[len(IDS):]
    areas=[c.split('_')[4] for c in cols]
    matrix=df[cols].to_numpy()
    for unit in ['pc','gdp']:
        if unit=='pc':
            amounts=matrix/np.column_stack([den[f'epop_{a}_{y}'] for a in areas])
        else:
            amounts=100*matrix/den[f'eaa_gdp_{y}'].to_numpy()[:,None]
        suffix=' per person' if unit=='pc' else ' % GDP'
        view=pd.concat([df[IDS],pd.DataFrame(amounts,columns=cols)],axis=1)
        write_data(f'06_req_{y}_{unit}',view,f'{y} requirements, '+UNITS[unit],
                   {k:v+suffix for k,v in labels.items()},meta)


def gap_detail(m,ind,labels,meta):
    active=m.sample_gap_main.eq(1)
    values={}
    for y in YEARS:
        req=pd.read_stata(MID/f'06_req_{y}_usd.dta',convert_categoricals=False)
        assert req.iso3.equals(m.iso3)
        for t,l,cost,b in product(PROFILES,LEVELS,['base','lc'],BOUNDS):
            case=f'{t}_{l}_{y}_{cost}_{b}'
            tag=f'{t}_{l}_{y}_n_wss_all'
            sp,cap,recur=[ind[f'eaa_{k}_wss_{BOUNDS[b]}_{y}'] for k in ['te','ce','re']]
            need=req[cost+'_'+tag]
            k='b' if cost=='base' else 'c'
            gap=need-sp
            parts=[gap,gap.clip(lower=0),(-gap).clip(lower=0),
                   req[k+'k_'+tag]-cap,req[k+'o_'+tag]-recur]
            check(parts[3]+parts[4],gap)
            assert (need[active]>0).all()
            for (metric,desc),arr in zip(GAPS.items(),parts):
                name=metric+'_'+case
                v=arr.where(active)
                assert v.count()==111
                values[name]=v
                values[name+'_pc']=v/ind[f'epop_n_{y}']
                values[name+'_gdp']=100*v/ind[f'eaa_gdp_{y}']
                for code,unit in [('',MONEY),('_pc',UNITS['pc']),('_gdp',UNITS['gdp'])]:
                    labels[name+code]=f'{desc}, {case}, {unit}'
            values['cov_'+case]=(100*sp/need.where(need>0)).where(active)
            labels['cov_'+case]=f'WSS spending as % of requirements, {case}'
    df=frame(ind,values)
    write_data('06_gap_detail',df,'all 72 WSS comparisons and ratios',labels,meta)
    return df


def main_fields():
    cols=POP+FLAGS
    for l,y in product(LEVELS,YEARS):
        z=f'eq_{l}_{y}_lc_mid'
        cols += [k+'_'+z for k in ['net','pos','off','cap','rec','cov']]
        cols += [k+'_'+z+'_'+suffix for k in ['net','pos'] for suffix in ['pc','gdp']]
        cols += [f'net_eq_{l}_{y}_lc_lo',f'net_eq_{l}_{y}_lc_hi',
                 f'net_eq_{l}_{y}_base_mid',f'net_prog_{l}_{y}_lc_mid']
    return cols

def req_rows(df,den,y):
    for name,flag in [('report','sample_req_main'),('gdp','sample_req_main_gdp'),('matched','sample_gap_main')]:
        members=df[flag].eq(1)
        v=df.loc[members].iloc[:,len(IDS):].sum(min_count=int(members.sum()))/1e9
        assert v.notna().all()
        g=den.loc[members,f'eaa_gdp_{y}'].sum(min_count=int(members.sum()))/1e9
        for a in AREAS:
            p=den.loc[members,f'epop_{a}_{y}'].sum()/1e6
            for t,l,s,k in product(PROFILES,LEVELS,SERVICES,SCOPE):
                tag=f'{t}_{l}_{y}_{a}_{s}_{k}'
                x={code+'_bn':v[code+'_'+tag] for code in METRICS}
                yield dict(sample=name,economies=int(members.sum()),horizon=y,area=a,timing=t,pathway=l,
                           service=s,scope=k,pop_m=p,gdp_bn=g,**x,
                           base_pc=1000*x['base_bn']/p,lc_pc=1000*x['lc_bn']/p,
                           base_gdp=100*x['base_bn']/g,lc_gdp=100*x['lc_bn']/g)


def gap_rows(m,detail):
    masks={'matched':m.sample_gap_main.eq(1)}
    for g in GROUPS[:10]:
        masks[g]=(m.peer_region if g in GROUPS[:7] else m.income_code).eq(g)
    masks.update(no_china=m.iso3.ne('CHN'),no_peer_spend=detail.peer_wss.eq(0),
                 no_peer_gdp=m.gdp_imputed_ever.eq(0),nonzero_re=detail.zero_re_wss.eq(0))
    for group,keep in masks.items():
        d=detail.loc[keep & masks['matched']]
        n=len(d)
        for y in YEARS:
            g=d[f'eaa_gdp_{y}'].sum()/1e9
            pop=d[f'epop_n_{y}'].sum()/1e6
            for t,l,c,b in product(PROFILES,LEVELS,['base','lc'],BOUNDS):
                tag=f'{t}_{l}_{y}_{c}_{b}'
                cols=[k+'_'+tag for k in GAPS]
                net,pos,off,cap,rec=d[cols].sum(min_count=n)/1e9
                sp,cs,rs=[d[f'eaa_{k}_wss_{BOUNDS[b]}_{y}'].sum()/1e9 for k in ('te','ce','re')]
                cost=sp+net
                assert abs(net-(pos-off))<1e-8 and abs(net-cap-rec)<1e-8 and cost>0
                recd=dict(group=group,economies=n,horizon=y,timing=t,pathway=l,basis=c,spending=BOUNDS[b],
                          n_short=int((d[cols[0]]>0).sum()),n_above=int((d[cols[0]]<0).sum()),
                          gdp_bn=g,pop_m=pop,req_bn=cost,spend_bn=sp,net_bn=net,short_bn=pos,
                          offset_bn=off,cap_req_bn=cs+cap,cap_spend_bn=cs,cap_gap_bn=cap,
                          rec_req_bn=rs+rec,rec_spend_bn=rs,rec_gap_bn=rec,coverage_pct=100*sp/cost)
                for key,x in zip(('req','spend','net','short','offset','cap_gap','rec_gap'),
                                 (cost,sp,net,pos,off,cap,rec)):
                    recd[key+'_pc']=1000*x/pop
                    recd[key+'_gdp']=100*x/g
                yield recd


def dictionary(m,master,detail,labels):
    old=pd.read_csv(DOC/'05_requirements_dictionary.csv',keep_default_na=False)
    assert list(old.variable)==list(m.columns)
    book=old.to_dict('records')
    for v in master.columns[len(m.columns):]:
        if v in POP:
            unit='people'
            note='UN F01 population weighted by the end-year discount factors at 5%.'
        elif v in FLAGS:
            unit='indicator'
            note='1 yes, 0 no, missing outside the spending sample.'
        else:
            unit=('% of requirement' if v.startswith('cov_') else UNITS['pc'] if v.endswith('_pc')
                  else UNITS['gdp'] if v.endswith('_gdp') else MONEY)
            note='Only for sample_gap_main. lo and hi refer to spending. See PROJECT.md for definitions.'
        book.append(dict(position=len(book)+1,variable=v,description=labels[v],unit=unit,
                         source='06_gap_detail.dta',detail=note,codes_and_notes='',
                         populated=master[v].count(),blank_or_missing=master[v].isna().sum()))
    pd.DataFrame(book).to_csv(DOC/'06_gaps_dictionary.csv',index=False)
    # The same 1,800 names in a horizon's three files use different units.
    rows=[]
    for filename in ['06a_base','06c_indicators','06_gap_detail']+[f'06_req_{y}_usd' for y in YEARS]:
        with pd.read_stata(MID/(filename+'.dta'),iterator=True) as f:
            raw=f.read(convert_categoricals=False)
            for j,(col,label) in enumerate(f.variable_labels().items(),1):
                rows.append([filename,j,col,label,raw[col].count(),raw[col].isna().sum()])
    pd.DataFrame(rows,columns='file position variable description populated blank_or_missing'.split()).to_csv(
        DOC/'06_detail_dictionary.csv',index=False)


def build():
    m,meta=read_source()
    base=base_inputs(m,meta)
    ind,labels=indicators(m,meta)
    req=[]
    for y in YEARS:
        df,lab=requirements(m,base,y,meta)
        normalize(df,y,lab,ind,meta)
        req.extend(req_rows(df,ind,y))
    pd.DataFrame(req).to_csv(OUT/'06_requirements_summary.csv',index=False)
    detail=gap_detail(m,ind,labels,meta)
    master=pd.concat([m,detail[main_fields()]],axis=1)
    assert master.shape==(151,2024)
    write_data('06_master_gaps',master,'country master with annual WSS gaps',labels,meta)
    review=IDS+['gdp_imputed_ever','gdp_single_peer','req_cov_flags','req_year_flag',
                'src_te_watersan','src_ce_watersan','src_re_watersan']+main_fields()
    master[review].to_csv(OUT/'06_country_review.csv',index=False)
    summary=pd.DataFrame(gap_rows(m,detail))
    main=summary.group.eq('matched')
    assert main.sum()==72 and len(summary)==1080
    summary[main].to_csv(OUT/'06_gap_summary.csv',index=False)
    summary[~main].to_csv(OUT/'06_group_gaps.csv',index=False)
    dictionary(m,master,detail,labels)


if __name__=='__main__':
    if not __debug__:
        raise RuntimeError('Run without -O to preserve validation.')
    build()
