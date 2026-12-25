"""Phase 6 validation. Independent of the builder, safe to run after either build.

Construct costs directly from rural/urban water, sanitation and hygiene in
Phase 5. Recompute annual GDP, population and spending from individual years.
Compare every stored monetary component, all normalizations and all CSV rows.
"""
from pathlib import Path
from itertools import product
import numpy as np
import pandas as pd

ROOT=Path(__file__).resolve().parents[1]
MID=ROOT/'03_intermediate'
OUT=ROOT/'04_outputs'
DOC=ROOT/'05_documentation'
YEARS=[2030,2040,2050]
LEVELS=['basic','sm']
PERIODS=['eq','prog']
VARS=['bk','bo','base','dc','do','io','add','ck','co','lc']
AREAS={'r':'pop_rur','u':'pop_urb','n':'pop'}
SERVICES={'w':'w','s':'s','h':'h','wss':'ws','wash':'wsh'}
RAWPOP=['r','u','n']


def same(a,b,atol=.01):
    np.testing.assert_allclose(a,b,atol=atol,rtol=0,equal_nan=True)


def load(stem,width):
    data=pd.read_stata(MID/(stem+'.dta'),convert_categoricals=False)
    assert data.shape==(151,width) and data.iso3.is_unique and data.iso3.is_monotonic_increasing
    return data


def csv(name):
    return pd.read_csv(OUT/('06_'+name+'.csv'))


def norm(src,y,stem):
    terms=[(i,1/(1.05**(i-2024))) for i in range(2025,y+1)]
    a=sum(v for _,v in terms)
    return sum(src[stem.format(i)].to_numpy()*v for i,v in terms)/a


def run():
    old=load('05_master_requirements',1929)
    base=load('06a_base',729)
    ind=load('06c_indicators',104)
    detail=load('06_gap_detail',1256)
    new=load('06_master_gaps',2024)
    pd.testing.assert_frame_equal(new.iloc[:,:1929],old,check_exact=True,check_dtype=False)
    for df in (base,ind,detail):
        pd.testing.assert_frame_equal(df.iloc[:,:9],old[df.columns[:9]],check_dtype=False,check_exact=True)
    for field in new.columns[1929:]:
        same(new[field],detail[field],1e-8)
    for field in ind.columns[9:]:
        same(ind[field],detail[field],1e-8)
    raw=old.sample_req_raw.eq(1).to_numpy()
    report=raw & old.iso3.ne('CRI').to_numpy()
    gdp=report & old.gdp2025_usd.gt(0).to_numpy()
    spenders=old.te_wss_middle.notna().to_numpy()
    joint=gdp & spenders
    assert list(map(sum,[raw,report,gdp,spenders,joint]))==[131,130,129,132,111]
    assert (new.sample_gap_main==joint).all()
    assert set(new.iso3[joint & new.zero_re_wss.eq(1)])==set('COL GIN IDN IND LAO SDN TCD TUR UKR'.split())
    same(ind.zero_re_wss,old.re_wss_middle.eq(0).where(spenders).astype(float),0)
    same(ind.peer_wss,old.src_te_watersan.eq(2).where(spenders).astype(float),0)
    controls=pd.read_csv(OUT/'05_scenario_comparison.csv').query("service=='wss'").set_index(['sample','horizon','pathway'])
    costs=csv('requirements_summary').set_index(['sample','horizon','area','timing','pathway','service','scope'])
    assert costs.index.is_unique and len(costs)==1620
    main,others=csv('gap_summary'),csv('group_gaps')
    assert len(main)==72 and len(others)==1008 and set(main.group)=={'matched'}
    allg=pd.concat([main,others]).set_index(['group','horizon','timing','pathway','basis','spending'])
    assert allg.index.is_unique
    regions=np.where(old.wbregion=='SSA',old.wbsubregion,old.wbregion)
    income=old.income.map({'Low income':'LIC','Lower middle income':'LMIC','Upper middle income':'UMIC'})
    groups={'matched':joint,**{k:joint & (regions==k) for k in set(regions[joint])},
            **{k:joint & (income.to_numpy()==k) for k in ['LIC','LMIC','UMIC']},
            'no_china':joint & old.iso3.ne('CHN').to_numpy(),
            'no_peer_spend':joint & old.src_te_watersan.eq(1).to_numpy(),
            'no_peer_gdp':joint & old.gdp_imputed_ever.eq(0).to_numpy(),
            'nonzero_re':joint & old.re_wss_middle.gt(0).to_numpy()}
    assert set(allg.index.get_level_values(0))==set(groups)
    assert [groups[g].sum() for g in ('no_china','no_peer_spend','no_peer_gdp','nonzero_re')]==[110,101,106,102]
    dic=pd.read_csv(DOC/'06_gaps_dictionary.csv')
    assert list(dic.variable)==list(new) and list(dic.populated)==list(new.replace("",np.nan).count())
    dd=pd.read_csv(DOC/'06_detail_dictionary.csv')
    def validate_dictionary(name,data):
        a=dd[dd.file==name]
        assert list(a.variable)==list(data) and list(a.populated)==list(data.count())
        assert a.position.tolist()==list(range(1,data.shape[1]+1))
    for name,df in [('06a_base',base),('06c_indicators',ind),('06_gap_detail',detail)]:
        validate_dictionary(name,df)
    audit=csv('country_review')
    assert audit.iso3.equals(new.iso3) and set(new.columns[1929:])<=set(audit.columns)
    for c in audit:
        if new[c].dtype=='object':
            assert audit[c].equals(new[c])
        else:
            same(audit[c],new[c])
    print('Phase 6 preserved 151 economies and every Phase 5 field. Both dictionaries and country review checked.')
    observed=0
    for y in YEARS:
        gd=norm(old,y,'gdp{}_usd')
        same(ind[f'eaa_gdp_{y}'],gd,.04)
        pop={a:norm(old,y,k+'{}') for a,k in AREAS.items()}
        for a in pop:
            same(ind[f'epop_{a}_{y}'],pop[a],.00001)
        same(pop['r']+pop['u'],pop['n'],.00001)
        spend={}
        for component,bound in product(('te','ce','re'),('lower','middle','upper')):
            key=f'eaa_{component}_wss_{bound}_{y}'
            x=gd*old[f'{component}_wss_{bound}'].to_numpy()/100
            spend[component,bound]=x
            same(ind[key],x)
            same(ind[key+'_gdp'],100*x/gd,1e-9)
            same(ind[key+'_pc'],x/pop['n'],1e-8)
        files={u:load(f'06_req_{y}_{u}',1809) for u in ['usd','pc','gdp']}
        validate_dictionary(f'06_req_{y}_usd',files['usd'])
        for f in files.values():
            assert f.columns.equals(files['usd'].columns)
            pd.testing.assert_frame_equal(f.iloc[:,:9],old[f.columns[:9]],check_dtype=False)
        for t,l,a,s in product(PERIODS,LEVELS,AREAS,SERVICES):
            tag=f'{t}_{l}_{y}_{a}_{s}'
            parts=[]
            for k in ['cn','on','ce','oe']:
                v=sum(old[f'req_{t}_{l}_{y}_{area}_{svc}_{k}'].to_numpy()
                      for area in ('ru' if a=='n' else a) for svc in SERVICES[s])
                same(v,old[f'req_{tag}_{k}'])
                same(base[f'b_{tag}_{k}'],v/(1.105 if k in ('cn','ce') else 1.33))
                parts.append(v)
            for scope in ['new','old','all']:
                cap,op=parts[:2] if scope=='new' else parts[2:] if scope=='old' else (parts[0]+parts[2],parts[1]+parts[3])
                ck=cap/1.105
                co=op/1.33
                values=np.column_stack([ck,co,ck+co,cap-ck,co/5,co*.13,cap+op-ck-co,cap,op,cap+op])
                keys=[f'{k}_{tag}_{scope}' for k in VARS]
                same(files['usd'][keys],values)
                same(files['pc'][keys],values/pop[a][:,None],1e-6)
                same(files['gdp'][keys],values*100/gd[:,None],1e-8)
                for sample,mask in [('report',report),('gdp',gdp),('matched',joint)]:
                    row=costs.loc[(sample,y,a,t,l,s,scope)]
                    sums=values[mask].sum(axis=0)
                    same(row[[k+'_bn' for k in VARS]].to_numpy(dtype=float),sums/1e9,1e-9)
                    pg,pp=gd[mask].sum(),pop[a][mask].sum()
                    assert int(row.economies)==mask.sum()
                    same([row.gdp_bn,row.pop_m,row.base_pc,row.lc_pc,row.base_gdp,row.lc_gdp],
                         [pg/1e9,pp/1e6,sums[2]/pp,sums[9]/pp,100*sums[2]/pg,100*sums[9]/pg],1e-8)
                    if (s,a,scope)==('wss','n','all') and sample!='gdp':
                        same(sums[9]/1e9,controls.at[(sample,y,l),'equal_bn' if t=='eq' else 'progressive_bn'],1e-10)
            if (a,s)!=('n','wss'):
                continue
            for basis in ['base','lc']:
                capital,operating=(ck,co) if basis=='base' else (cap,op)
                req=capital+operating
                previous=None
                for b,bound in [('lo','lower'),('mid','middle'),('hi','upper')]:
                    sp=spend['te',bound]
                    net=np.where(joint,req-sp,np.nan)
                    if previous is not None:
                        assert (previous[joint]>=net[joint]-.01).all()
                    previous=net
                    key=f'{t}_{l}_{y}_{basis}_{b}'
                    signed=np.where(joint,capital-spend['ce',bound],np.nan)
                    rec=np.where(joint,operating-spend['re',bound],np.nan)
                    same(signed+rec,net)
                    pos,off=np.maximum(net,0),np.maximum(-net,0)
                    for code,values in zip(['net','pos','off','cap','rec'],[net,pos,off,signed,rec]):
                        same(detail[code+'_'+key],values)
                        same(detail[code+'_'+key+'_pc'],values/pop['n'],1e-6)
                        same(detail[code+'_'+key+'_gdp'],100*values/gd,1e-8)
                    same(detail['cov_'+key],np.where(joint,100*sp/req,np.nan),1e-7)
                    observed+=int(joint.sum())
                    for g,mask in groups.items():
                        sub=allg.loc[(g,y,t,l,basis,bound)]
                        assert (sub.economies,sub.n_short,sub.n_above)==(sum(mask),sum(net[mask]>0),sum(net[mask]<0))
                        pg,pp=gd[mask].sum(),pop['n'][mask].sum()
                        same([sub.gdp_bn,sub.pop_m,sub.coverage_pct],
                             [pg/1e9,pp/1e6,100*sp[mask].sum()/req[mask].sum()],1e-8)
                        for k,v in zip(['req','spend','net','short','offset','cap_gap','rec_gap','cap_req',
                                        'rec_req','cap_spend','rec_spend'],
                                       [req,sp,net,pos,off,signed,rec,capital,operating,spend['ce',bound],spend['re',bound]]):
                            val=v[mask].sum()
                            same(sub[k+'_bn'],val/1e9,1e-9)
                            if k+'_pc' in sub:
                                same([sub[k+'_pc'],sub[k+'_gdp']],[val/pp,100*val/pg],1e-7)
        print(y,'all annual, per person and GDP country requirements and spending gap scenarios verified.')
    assert observed==7992
    print('Verified 7,992 matched country comparisons, 1,620 cost summaries, 72 full-sample and 1,008 group/sensitivity rows.')
    print('All 40 unmatched rows retain missing gaps. Confirmed 9 matched recurrent zeros, 10 total-spending peer flags and 5 GDP peer flags.')


if __name__=='__main__':
    if not __debug__:
        raise RuntimeError('Run without -O to preserve validation.')
    run()
