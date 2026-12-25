"""Independent Phase 5 check. Read-only. No import from either builder.

Evaluate the source sheet's simple arithmetic and MAX expressions for each
affected population path. Test timing via an annual cohort matrix. Do not
execute Excel code, resolve external links or silently fill unknown blanks.
"""
import ast
import math
import operator
from pathlib import Path
import re
import xml.etree.ElementTree as ET
from zipfile import ZipFile

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
MID, OUT, DOC = [ROOT/x for x in ('03_intermediate', '04_outputs', '05_documentation')]
BOOK = ROOT/'Global WASH Cost Estimates, 08Dec2026.xlsx'
YRS = (2030, 2040, 2050)
PATHS = ('basic', 'sm')
PREFIX = ('guy','req_eq','req_prog')
TYPES = ('cn','on','ce','oe')
SECTORS = ('w','s','h','wss','wash','si')
REF = re.compile(r"('Coverage & Cost Data'!|'Cost Algorithms'!|Distributions!)?\$?([A-Z]+)\$?(\d+)")
OPS = {ast.Add:operator.add, ast.Sub:operator.sub, ast.Mult:operator.mul, ast.Div:operator.truediv}
BLANKS = set('FJ FU GL HC IA IC IF IH'.split())


def close(x,y,tol=.01):
    np.testing.assert_allclose(np.asarray(x,dtype=float),np.asarray(y,dtype=float),
                               atol=tol,rtol=0,equal_nan=True)


def read(name):
    return pd.read_stata(MID/(name+'.dta'),convert_categoricals=False).set_index('iso3',verify_integrity=True)


def col(j):
    return (col((j-1)//26) if j>26 else '')+chr(65+(j-1)%26)


def arithmetic(node):
    if isinstance(node,ast.Constant) and type(node.value) in (float,int):
        return node.value
    if isinstance(node,ast.BinOp):
        return OPS[type(node.op)](arithmetic(node.left),arithmetic(node.right))
    if isinstance(node,ast.UnaryOp) and isinstance(node.op,ast.USub):
        return -arithmetic(node.operand)
    if isinstance(node,ast.Call) and isinstance(node.func,ast.Name) and node.func.id=='MAX':
        return max(map(arithmetic,node.args))
    raise AssertionError('Unexpected expression in cost block')


def source():
    vals,forms={},{}
    with ZipFile(BOOK) as z:
        strings=[''.join(t.text or '' for t in x.findall('.//{*}t'))
                 for x in ET.fromstring(z.read('xl/sharedStrings.xml'))]
        for i,first,last in [(4,6,136),(5,5,136),(11,3,117),(20,2,132),(23,3,12),(24,4,136),(26,45,947)]:
            with z.open(f'xl/worksheets/sheet{i}.xml') as sheet:
                for _,row in ET.iterparse(sheet,events=['end']):
                    if not row.tag.endswith('}row'):
                        continue
                    r=int(row.get('r'))
                    if r>last:
                        break
                    if r>=first and (i!=26 or r in (45,60,933,947)):
                        for cell in row.findall('{*}c'):
                            k=cell.get('r').rstrip('0123456789')
                            v=cell.findtext('{*}v')
                            t=cell.get('t')
                            if v is not None and v!='':
                                if t=='s':
                                    v=strings[int(v)]
                                elif t in (None,'n'):
                                    v=float(v)
                                vals[i,k,r]=v
                            if i==5:
                                f=cell.findtext('{*}f')
                                if f:
                                    forms[k,r]=f
                    row.clear()
    return vals,forms


def replay(values,forms,j,population=None):
    """Recalculate physical volumes and 120 present values, in USD thousands."""
    row={} if population is None else dict(population)
    def resolve(match):
        sheet,c,r=match.groups()
        i={"'Coverage & Cost Data'!":4,'Distributions!':11}.get(sheet,5)
        r=int(r)
        if i==5 and r==j and c in row:
            v=row[c]
        else:
            v=values.get((i,c,r))
        if v is None:
            assert (i==4 and c in BLANKS) or (i==5 and c=='W' and r==14)
            v=0
        return '('+str(float(v))+')'
    for base in range(24,260,26):
        for delta in (0,1,3,5,6,8,10,11,13,15,16,18,20,21,23,25):
            c=col(base+delta)
            expr=REF.sub(resolve,forms[c,j])
            row[c]=arithmetic(ast.parse(expr,mode='eval').body)
            if population is None:
                assert abs(row[c]-values[5,c,j])<1e-6
    return row


def parts(row,idx,level):
    # Read the O&M and capital components directly from the ten block starts.
    out=np.zeros((2,3,4))
    for a in range(2):
        for s,b in enumerate([0 if level=='basic' else 2,4,8]):
            for k in range(4):
                source=30+(b+a)*26+idx*2+k*5
                out[a,s,k]=row[col(source)]
                if s==1 and level=='sm':
                    out[a,s,k]+=row[col(source+52)]
    return out


def report_check(frames,groups,alt):
    name='05_population_sensitivity' if alt else '05_scenario_comparison'
    summaries=pd.read_csv(OUT/(name+'.csv')).set_index(['sample','pathway','horizon','service'],verify_integrity=True)
    assert len(summaries)==66
    for (sample,lv,y,sector),s in summaries.iterrows():
        mask=groups[sample]
        assert len(mask)==s.economies
        vals=[]
        for prefix in PREFIX:
            total=math.fsum(frames[k,lv,y,prefix][sector] for k in mask)/1e9
            vals.append(total)
        expected=[*vals, vals[2]-vals[1],100*(vals[2]/vals[1]-1)]
        close(s.to_numpy()[1:],expected,1e-8)


def run():
    v,form=source()
    m=read('04_master_population')
    x=read('05_master_requirements')
    raw=read('05a_requirements_original')
    costs=read('05b_requirements_revised')
    assert x.shape==(151,1928) and raw.shape==(131,222) and costs.shape==(131,1502)
    pd.testing.assert_frame_equal(m,x[m.columns],check_dtype=False,check_exact=True)
    assert set(x.columns)==set(m.columns)|set(costs.columns)
    assert raw.index.equals(costs.index) and costs.index.equals(m.index[m.sample_req_raw==1])
    pd.testing.assert_frame_equal(costs,x.loc[costs.index,costs.columns],check_dtype=False,check_exact=True)
    assert x.loc[x.sample_req_raw==0,costs.columns].isna().all().all()
    assert (x.sample_req_raw.sum(),x.sample_req_main.sum(),x.sample_req_main_gdp.sum(),
            x.sample_spending.sum(),x.sample_gap_main.sum())==(131,130,129,132,111)
    assert x.at['GNB','sample_gap_main']==x.at['PRK','sample_req_main']==1
    assert x.at['CRI','sample_req_main']==x.at['PRK','sample_req_main_gdp']==0
    assert set(costs.index[costs.req_f01_fix==1])=={'BLR'}
    assert set(costs.index[costs.req_cov_flags>0])==set('BOL BWA COG ERI HTI LBR SDN SLB SSD'.split())
    assert costs.req_cov_flags.sum()==12 and costs.req_bcc_blank.sum()==1042
    assert x.query('sample_req_main==1').req_year_flag.sum()==31
    assert x.query('sample_gap_main==1 and req_cov_flags>0').shape[0]==7
    meta=pd.read_csv(DOC/'05_requirements_dictionary.csv',keep_default_na=False)
    assert list(meta.variable)==['iso3',*x] and meta.position.tolist()==list(range(1,1930))
    assert meta.description.str.len().between(1,80).all()
    close(meta.populated.iloc[427:],x[costs.columns].count(),0)
    flags=pd.read_csv(OUT/'05_methodological_flags.csv',keep_default_na=False,na_values=['']).set_index('iso3')
    pd.testing.assert_frame_equal(flags,x[flags.columns],check_dtype=False,check_exact=True)
    assert v[23,'B',12]==.05 and [v[23,'B',r] for r in (3,4,5)]==[.105,.2,.13]
    original,other={},{}
    max_err=0
    taps={}
    for h,y in enumerate(YRS):
        n=y-2024
        # One new cohort per year. Only the commissioning year costs half.
        cohort=np.tril(np.ones((n,n)),-1)+np.eye(n)/2
        exposure=cohort.mean(axis=1)
        df=1.05**(-np.arange(1,n+1,dtype=float))
        close(exposure.mean(),.5,1e-14)
        close(df.sum(),v[23,'B',6+h],1e-11)
        taps[y]=(df.sum(),np.average(exposure,weights=df))
    for j in range(6,137):
        k=v[24,'B',j]
        assert v[4,'C',j]==v[5,'B',j]==k
        assert raw.at[k,'guy_row']==j and raw.at[k,'guy_report']==v[24,'N',j]==v[24,'AA',j]
        assert v[20,'A',j-4]==v[24,'A',j]
        for code in raw.filter(regex='^in_'):
            close(raw.at[k,code],v.get((4,code[3:],j),np.nan),1e-9)
        for key,sm,b in [('rw','AO','Z'),('uw','AV','AE'),('rs','CD','BK'),('us','CL','BQ')]:
            assert costs.at[k,'req_cov_'+key]==(v[4,sm,j]>v[4,b,j])
        assert costs.at[k,'req_bcc_blank']==sum((4,c,j) not in v for c in BLANKS)
        for label,c in [('w','Y'),('b','BJ'),('sm','CC'),('h','DB')]:
            close(raw.at[k,'req_yr_'+label],v.get((4,c,j),np.nan),0)
        assert costs.at[k,'req_year_flag']==any(v.get((4,c,j))!=2024 for c in ['Y','BJ','CC','DB'])
        book=replay(v,form,j)
        f01={col(i+12):m.at[k,'pop_'+('urb' if i>=6 else 'rur')+str((2024,2030,2035,2040,2045,2050)[i%6])]/1000
             for i in range(12)}
        f14={col(i+12):v[20,col(i+2),j-4] for i in range(12)}
        nat=replay(v,form,j,{c:round(x*1000)/1000 for c,x in f14.items()})
        official=replay(v,form,j,f01)
        for h,y in enumerate(YRS):
            af,weight=taps[y]
            for idx,lv in enumerate(PATHS):
                base=parts(book,h,lv)/af/1000
                # Compare all printed columns and all original entries.
                src=np.zeros_like(base)
                for pos,(a,s,t) in enumerate(np.ndindex(base.shape)):
                    c=col(33+72*idx+24*h+pos)
                    src[a,s,t]=v[24,c,j]
                    name=f'src_{lv}_{y}_{"ru"[a]}_{"wsh"[s]}_{TYPES[t]}'
                    assert abs(raw.at[k,name]-src[a,s,t])*1e6<.01
                max_err=max(max_err,abs(base-src).max()*1e6)
                for alt,row,dest in [(False,official,original),(True,nat,other)]:
                    clean=parts(row,h,lv)
                    basic=parts(row,h,'basic')
                    # Sanitation subtracts only half of the embedded Basic charge.
                    adjusted=clean.copy()
                    adjusted[1,1:,1]-=.5*basic[1,1:,1]
                    progressive=adjusted.copy()
                    progressive[:,:,1]*=2*weight
                    for p,values in zip(PREFIX,[clean if alt else parts(book,h,lv),adjusted,progressive]):
                        usd=values*1000/af*np.array([1.105,1.33,1.105,1.33])
                        combo={'w':usd[:,0,:], 's':usd[:,1,:], 'h':usd[:,2,:],
                               'wss':usd[:,:2,:].sum(axis=1), 'wash':usd.sum(axis=1)}
                        if lv=='sm':
                            service_row=book if not alt and p=='guy' else row
                            combo['si']=np.array([[service_row[col(186+26*a+2*h+5*d)] for d in range(4)]
                                                  for a in range(2)])*1000/af*np.array([1.105,1.33,1.105,1.33])
                            if p=='req_prog':
                                combo['si'][:,1]*=2*weight
                        dest[k,lv,y,p]={s:mat.sum() for s,mat in combo.items()}
                        if alt:
                            continue
                        for s,mat in combo.items():
                            for area,vector in zip('run',[*mat,mat.sum(axis=0)]):
                                stem=f'{p}_{lv}_{y}_{area}_{s}'
                                for t,cash in zip(TYPES,vector):
                                    assert abs(costs.at[k,stem+'_'+t]-cash)<.01,(k,stem,t)
                                assert abs(costs.at[k,stem]-vector.sum())<.01,(k,stem)
    assert max_err<.01
    sets={'report':m.index[m.sample_req_main==1], 'matched':m.index[m.sample_gap_main==1]}
    report_check(original,sets,False)
    report_check(other,sets,True)
    check=pd.read_csv(OUT/'05_requirements_validation.csv').set_index(['pathway','horizon'],verify_integrity=True)
    assert len(check)==6
    for (lv,y),item in check.iterrows():
        c=col(2+3*PATHS.index(lv)+YRS.index(y))
        amt=math.fsum(original[k,lv,y,'guy']['wash'] for k in sets['report'])/1e9
        assert item.economies==130 and item.payments==y-2024
        assert abs(item.annual_diff_usd)<.01 and item.max_cell_diff_usd<.01
        close([amt,item.table12_bn,item.replica_bn],v[26,c,60],1e-11)
        close([item.table11_pv_bn,item.replica_pv_bn,amt*taps[y][0]],v[26,c,45],2e-11)
        if y==2040:
            sum14=math.fsum(other[k,lv,y,'guy']['wash'] for k in sets['report'])
            assert abs(sum14-v[26,'F',933 if lv=='basic' else 947]*1e6)<1000
    for y,num in zip(YRS,[2,4,6]):
        low=(costs[f'guy_sm_{y}_n_w']<costs[f'guy_basic_{y}_n_w']-.01)
        assert costs[f'req_water_low{y}'].eq(low).all() and low.loc[sets['report']].sum()==num
    print('Phase 5 preserved all 427 prior fields for 151 economies. 131 cost rows, 20 unmatched, 130 report, 111 matched.')
    print('Replayed all 15,720 discounted inputs and 18,864 annual cells. WASH reconciled with Tables 11 and 12.')
    print(f'Largest original annual cell difference in USD {max_err:.8f}. Table 35 F14 differences under USD 1,000.')
    print('Verified all 194,535 supported amounts, both 66-row scenario exports, flags and 1,929 dictionary entries.')


if __name__=='__main__':
    if not __debug__:
        raise RuntimeError('Run without -O to enable validation.')
    run()
