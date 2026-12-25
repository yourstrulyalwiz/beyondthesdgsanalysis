"""Optional independent release checks. Run with Python 3.10+, NumPy and pandas.
Reads saved outputs and raw inputs. Does not require Stata or write any data.
"""
from pathlib import Path
import re
import xml.etree.ElementTree as ET
from zipfile import ZipFile

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
RAW, MID, OUT = [ROOT / d for d in ('01_raw', '03_intermediate', '04_outputs')]
BOOK = RAW / 'Beyond_SDGs_Country_Groups_2026_12_06.xlsx'
ENDS = (2030, 2035, 2040, 2045, 2050)


def countries():
    """Read the original cells at their stored precision, including cached numeric values."""
    with ZipFile(BOOK) as f:
        strings = []
        if 'xl/sharedStrings.xml' in f.namelist():
            strings = [''.join(s.itertext()) for s in ET.fromstring(f.read('xl/sharedStrings.xml'))]
        assert ET.fromstring(f.read('xl/workbook.xml')).find('{*}sheets')[0].get('name') == 'Countries'
        sheet = ET.fromstring(f.read('xl/worksheets/sheet1.xml'))
        rows = []
        for row in sheet.find('{*}sheetData'):
            if not 8 <= int(row.get('r')) <= 158:
                continue
            cells = {}
            for c in row:
                col = re.sub('[0-9]', '', c.get('r'))
                v, typ = c.findtext('{*}v'), c.get('t')
                if typ == 's':
                    v = strings[int(v)]
                elif typ == 'inlineStr':
                    v = ''.join(c.find('{*}is').itertext())
                elif typ in (None, 'n') and v:
                    v = float(v)
                if v not in (None, ''):
                    cells[col] = v
            rows.append(cells)
    return pd.DataFrame(rows).set_index('B', verify_integrity=True).sort_index()


def read(name, key):
    return pd.read_stata(MID / name, convert_categoricals=False).set_index(key, verify_integrity=True).sort_index()


def check(a, b, atol=1e-12):
    np.testing.assert_allclose(np.asarray(a, dtype=float), np.asarray(b, dtype=float),
                               atol=atol, rtol=2e-12, equal_nan=True)


def run():
    raw = countries()
    master = read('country_master.dta', 'iso3')
    wide = read('02_gdp_projections.dta', 'iso3')
    groups = read('02_gdp_peer_statistics.dta', ['peer_region', 'income_code'])
    dashboard = pd.read_stata(RAW / 'dashboard_country.dta', convert_categoricals=False)
    assert len(dashboard) == 132 and dashboard.countrycode.is_unique
    dashboard = dashboard.set_index('countrycode').reindex(master.index)
    assert master.index.equals(raw.index) and wide.index.equals(raw.index)
    assert master.shape == (151, 72) and wide.shape == (151, 167) and groups.shape == (22, 41)
    check(master.gdp2025_usd, raw.S, .01)
    check(wide.gdp2025_usd, raw.S, .01)
    for v in [k for k in master if k.startswith('lev_')]:
        check(master[v[4:]], dashboard[v[4:]])
        check(master[v], dashboard[v[4:]] * raw.S / 100, .01)
    for v in [k for k in master if k.startswith('sample_')]:
        check(wide[v], master[v])
    print('Phase 1 matched 151 ISO3 codes, 18 spending shares and 18 USD series.')
    region = raw.BF.fillna(raw.BD)
    income = raw.X.map({'Low income': 'LIC', 'Lower middle income': 'LMIC',
                        'Upper middle income': 'UMIC', 'High income': 'HIC'})
    assert region.equals(wide.peer_region) and income.equals(wide.income_code)
    assert raw.AQ.equals(wide.gdp_ssp_status)
    grp = [region, income]
    cohort = raw.groupby(grp).size().sort_index()
    assert list(cohort.index) == list(groups.index)
    check(cohort, groups.group_size)
    weo = raw[['AA', 'AB', 'AC', 'AD', 'AE']].astype(float)
    weo.columns = range(2026, 2031)
    orig = {2030: (1 + weo).prod(axis=1, min_count=5)**.2 - 1}
    for b, start, finish in zip(ENDS[1:], ['AL','AM','AN','AO'], ['AM','AN','AO','AP']):
        orig[b] = ((raw[finish] / raw[start])**.2 - 1).where(raw.AQ == 'Country series')
    gdp = raw.S.copy()
    fills = pd.DataFrame(index=raw.index)
    national = {}
    for b in ENDS:
        check(wide[f'gdp_cagr{b}'], orig[b])
        s = orig[b].groupby(grp)
        for fn in ['count', 'mean', 'median', 'std', 'min', 'max']:
            prefix = {'count':'n', 'std':'sd'}.get(fn, fn)
            check(groups[f'{prefix}{b}'], s.agg(fn).sort_index())
        mean = s.transform('mean')
        check(wide[f'gdp_growth_peer{b}'], mean)
        check(wide[f'gdp_peer_n{b}'], s.transform('count'))
        for y in range(b-4, b+1):
            national[y] = weo[y] if b == 2030 else orig[b]
            used = national[y].fillna(mean).where(gdp.notna())
            fills[y] = national[y].isna() & used.notna()
            assert not (fills[y] & orig[b].notna()).any()
            source = np.where(used.isna(), 'None', np.where(fills[y], 'Peer', 'WEO' if y <= 2030 else 'SSP2'))
            assert (wide[f'gdp_growth_source{y}'] == source).all()
            check(wide[f'gdp_growth_original{y}'], national[y])
            check(wide[f'gdp_growth_applied{y}'], used)
            check(wide[f'gdp_imputed{y}'], fills[y])
            gdp = gdp * (1 + used)
            check(wide[f'gdp{y}_usd'], gdp, .01)
        n = fills.loc[:, b-4:b].sum(axis=1)
        check(wide[f'gdp_nfill{b}'], n)
        check(groups[f'users{b}'], n.gt(0).groupby(grp).sum().sort_index())
        check(groups[f'years{b}'], n.groupby(grp).sum().sort_index())
    check(wide.gdp_imp_years, fills.sum(axis=1))
    check(wide.gdp_imputed_ever, fills.any(axis=1))
    check(wide.gdp_first_fill, fills.idxmax(axis=1).where(fills.any(axis=1)))
    check(wide.gdp_last_fill, fills.iloc[:, ::-1].idxmax(axis=1).where(fills.any(axis=1)))
    check(wide.gdp_original_complete, gdp.notna() & ~fills.any(axis=1))
    check(wide.gdp_unresolved, gdp.isna())
    assert list(gdp[gdp.isna()].index) == ['PRK']
    assert list(wide.index[wide.gdp_single_peer == 1]) == ['AFG','SYR']
    assert set(wide.index[wide.gdp_sole_peer == 'YEM']) == {'AFG', 'SYR'}
    assert fills.to_numpy().sum() == 198 and fills.any(axis=1).sum() == 12
    for var, old, new in [('sample_spending',126,132), ('sample_gap',107,112),
                          ('sample_requirements_roster',119,130)]:
        rows = master[var].eq(1)
        assert (wide.gdp_original_complete[rows].sum(), gdp[rows].count()) == (old,new)
    print('Phase 2 matched 3,900 GDP values and 26 missing levels, with 198 substituted rates.')
    print('All 22 groups and five intervals matched. Projections cover 132 spending and 112 joint economies.')
    for name, source in [('peer_summary',groups), ('imputation_audit',wide[wide.gdp_original_complete == 0])]:
        disk = pd.read_csv(OUT / f'02_gdp_{name}.csv', keep_default_na=False).set_index(source.index.names).sort_index()
        assert list(source.index) == list(disk.index)
        for k in disk:
            if source[k].dtype == object:
                assert disk[k].equals(source[k])
            else:
                check(pd.to_numeric(disk[k],errors='raise'), source[k], .01 if k.endswith('_usd') else 1e-12)
    sensitivity = pd.read_csv(OUT / '02_gdp_sensitivity.csv').set_index(['iso3','omitted_iso3'],verify_integrity=True)
    expected = set()
    for c in wide.index[fills.any(axis=1)]:
        same = region.eq(region[c]) & income.eq(income[c])
        for omit in wide.index[same]:
            affected = {b: int(fills.loc[c,b-4:b].any() and pd.notna(orig[b][omit])) for b in ENDS}
            if not any(affected.values()):
                continue
            expected.add((c,omit))
            row = sensitivity.loc[(c,omit)]
            alt = raw.S[c]
            for b in ENDS:
                assert affected[b] == row[f'used{b}']
                rate = orig[b][same].drop(omit).mean()
                for y in range(b-4,b+1):
                    alt *= 1 + (rate if fills.loc[c,y] else national[y][c])
            check(row.gdp2050_usd, gdp[c], .01)
            check(row.gdp2050_omit_usd, alt, .01)
            check(row.change_fraction, alt/gdp[c]-1)
    assert set(sensitivity.index) == expected and len(expected) == 100
    print('Both CSV summaries and 100 donor exclusions matched. Only the two Yemen exclusions have no alternative.')


if __name__ == '__main__':
    if not __debug__:
        raise RuntimeError('Run Python without optimization so assertions remain enabled.')
    run()
