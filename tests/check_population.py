"""Independent read-only Phase 4 test. Run directly or via check_release.py.

Reconstruct population counts from stored decimal cells using fixed Excel
coordinates, independently of the Stata code and optional Python builder.
"""
from decimal import Decimal, ROUND_HALF_UP
from hashlib import sha256
from pathlib import Path
import xml.etree.ElementTree as ET
from zipfile import ZipFile

import numpy as np
import pandas as pd

ROOT = Path(__file__).resolve().parents[1]
RAW, MID, OUT, DOC = (ROOT / s for s in ('01_raw','03_intermediate','04_outputs','05_documentation'))
F01 = RAW / 'WUP2025-F01-Degree-of-Urbanization_Pop_by_category.xlsx'
F14 = RAW / 'WUP2025-F14-National-Definitions_Pop_by_category.xlsx'
COST = ROOT / 'Global WASH Cost Estimates, 08Dec2026.xlsx'
MASTER = RAW / 'Beyond_SDGs_Country_Groups_2026_12_06.xlsx'
YEARS = (2024, 2030, 2035, 2040, 2045, 2050)
COLUMNS = 'CG CH CI CJ CK CL CM CN CO CP CQ CR CS CT CU CV CW CX CY CZ DA DB DC DD DE DF DG'.split()


def extract(book, sheet, cols, first, last):
    with ZipFile(book) as z:
        strings = [''.join(i.itertext()) for i in ET.fromstring(z.read('xl/sharedStrings.xml'))]
        result = {}
        with z.open(f'xl/worksheets/sheet{sheet}.xml') as f:
            for _, r in ET.iterparse(f, events=['end']):
                if not r.tag.endswith('}row'):
                    continue
                i = int(r.get('r'))
                if i > last:
                    break
                if i >= first:
                    d = result[i] = {}
                    for cell in r:
                        name = cell.get('r', '').rstrip('0123456789')
                        if name in cols:
                            v = cell.findtext('{*}v')
                            if v is not None:
                                d[name] = strings[int(v)] if cell.get('t') == 's' else v
                r.clear()
    return result


def people(v):
    return int((Decimal(v)*1000).to_integral_value(rounding=ROUND_HALF_UP))


def table(path):
    if path.suffix == '.dta':
        df = pd.read_stata(path, convert_categoricals=False)
    else:
        df = pd.read_csv(path, keep_default_na=False, na_values=[''])
    assert df.iso3.is_unique and len(df) == 151
    return df.set_index('iso3').sort_index()


def run():
    for path, digest in (
        (F01, 'c9877c81cbb5f4dd4c66a8d28895c7567da0b187ff097c3fb17dabb60708df88'),
        (F14, 'f359eb5677a9a92f6ef8b098e50320064876c131fe7585c09b956c7cf6a7011f'),
        (COST, '7a822886126b6778431fb10c009146277ac790c7717491f8c62cc43bcecc0c30'),
    ):
        assert sha256(path.read_bytes()).hexdigest() == digest, f'Source release changed: {path.name}'
    path = MID / '04_master_population.dta'
    x = table(path)
    audit = table(OUT / '04_population_validation.csv')
    roster = table(OUT / '04_sample_reconciliation.csv')
    assert x.index.equals(audit.index) and x.index.equals(roster.index) and x.shape == (151,426)
    prior = set()
    for name in ['country_master', '02_gdp_projections', '03_annualized_spending']:
        a = table(MID / f'{name}.dta').rename(columns={'pop2025':'pop_wdi2025'})
        assert a.index.equals(x.index)
        pd.testing.assert_frame_equal(x[a.columns], a, check_dtype=False, check_exact=True)
        prior.update(a)
    assert len(prior) == 285
    for t in [audit, roster]:
        for key in t.columns.intersection(x.columns):
            pd.testing.assert_series_equal(t[key], x[key], check_dtype=False, check_exact=True)
    meta = pd.read_csv(DOC / '04_master_population_dictionary.csv', keep_default_na=False)
    assert list(meta.position) == list(range(1,428))
    assert list(meta.variable) == ['iso3', *x.columns] and meta.variable.is_unique
    assert (meta.populated + meta.blank_or_missing == 151).all()
    assert meta[['unit','source','description']].ne('').all().all()
    assert meta.populated.tolist() == (x.reset_index().notna() & x.reset_index().ne('')).sum().tolist()
    with pd.read_stata(path,iterator=True) as r:
        labels = r.variable_labels()
    assert all(labels[k] for k in meta.variable)
    print('Phase 4 preserved 286 unique Phase 1-3 fields including ISO3, with all missing values unchanged.')
    print('Verified 427 fields, dictionary coverage and both 151-row audit exports.')

    # Annual series. The second Total sheet checks the same field independently.
    distinct = set()
    for file, sheet, stub in [(F01,6,'pop'),(F14,4,'pop'),(F01,2,'pop_rur'),
                              (F01,5,'pop_urb'),(F14,2,'pop_rur_nat'),(F14,3,'pop_urb_nat')]:
        rows = extract(file, sheet, {'E', *COLUMNS}, 1, 328)
        assert [int(rows[1][c]) for c in COLUMNS] == list(range(2024,2051))
        selected = [row for row in rows.values() if row.get('E') in x.index]
        assert len(selected) == len(x) == len({r['E'] for r in selected})
        expected = {row['E']: [people(row[c]) for c in COLUMNS] for row in selected}
        keys = [f'{stub}{y}' for y in range(2024,2051)]
        distinct.update(keys)
        np.testing.assert_array_equal(x[keys].values, [expected[k] for k in x.index])
    assert len(distinct) == 135 and x[list(distinct)].ge(0).all().all()
    for y in range(2024,2051):
        assert (x[f'pop{y}'] > 0).all()
        for suf in ('', '_nat'):
            assert (x[f'pop_rur{suf}{y}'] + x[f'pop_urb{suf}{y}'] == x[f'pop{y}']).all()
    assert audit.years_verified.eq(27).all() and x.sample_population.eq(1).all()
    print('All 20,385 UN levels match the original files. Both area splits and national totals agree for 4,077 country-years.')

    # Read both workbook tabs and their actual links to Cost Algorithms.
    ca = extract(COST,5,'ABLMNOPQRSTUVW',6,136)
    rep = extract(COST,24,{'B','N','AA'},6,136)
    raw = {r['B'] for r in ca.values()}
    reported = {r['B'] for r in rep.values() if r['N']=='1'}
    assert len(raw) == 131 and raw - reported == {'CRI'}
    assert all(rep[j]['N']==rep[j]['AA'] and rep[j]['B']==ca[j]['B'] for j in ca)
    for sheet, suffix, matches in [(19,'','guy_f01_match'), (20,'_nat','guy_f14_match')]:
        cells = extract(COST,sheet,'ABCDEFGHIJKLM',2,132)
        bad = set()
        for j, row in ca.items():
            k = row['B']
            src = cells[j-4]
            assert src['A'] == row['A']
            matched = 0
            for i,(c,d) in enumerate(zip('BCDEFGHIJKLM','LMNOPQRSTUVW')):
                area, y = ('rur' if i<6 else 'urb'), YEARS[i%6]
                v = people(src[c]) if c in src else None
                if sheet == 19:
                    assert v == (people(row[d]) if d in row else None)
                    if area == 'urb':
                        data = audit.at[k,f'guy_urb{y}']
                        if v is None:
                            assert pd.isna(data)
                        else:
                            assert data == v
                if v == x.at[k, f'pop_{area}{suffix}{y}']:
                    matched += 1
                else:
                    bad.add((k,area,y))
                    assert v == (None if y == 2050 else x.at[k, f'pop_urb{YEARS[i%6+1]}'])
            assert audit.at[k,matches] == matched
        assert bad == ({('BLR','urb',y) for y in YEARS} if sheet == 19 else set())
        assert audit.loc[~x.index.isin(raw),matches].isna().all()
    assert x.loc['BLR','pop_urb2050'] == 6083446
    assert x.pop_guy_diff.isna().equals(~x.index.to_series().isin(raw))
    assert set(x.index[x.pop_guy_diff.eq(1)]) == {'BLR'}
    print('Guy workbook F01 matches 1,566/1,572. Only Belarus urban differs (five shifted, one absent). F14 matches 1,572/1,572.')

    hist = extract(MASTER,1,'BLMR',8,158)
    for c,key in [('L','excel_req'),('M','excel_spending'),('R','excel_joint')]:
        assert set(roster.index[roster[key]==1]) == {r['B'] for r in hist.values() if r[c]=='1'}
    joint0 = set(roster.index[roster.excel_joint.eq(1)])
    spending = set(x.index[x.eaa_te_wss_middle_2050.notna()])
    gdp = set(x.index[x.gdp2025_usd.gt(0)])
    joint = reported & spending & gdp
    assert list(map(len,[raw,reported,reported&gdp,spending,joint])) == [131,130,129,132,111]
    for flag, target in [('sample_population',set(x.index)),('sample_req_raw',raw),
                         ('sample_req_main',reported),('sample_req_main_gdp',reported & gdp),
                         ('sample_spending',spending),('sample_gap',raw & spending),('sample_gap_main',joint)]:
        assert x[flag].isin([0,1]).all() and set(x.index[x[flag].eq(1)]) == target
    assert (joint-joint0,joint0-joint) == ({'GNB'},{'CRI'})
    assert reported-gdp == {'PRK'} and set(x.index) == reported|spending
    for k in x.index:
        assert roster.at[k,'coverage'] == ('Matched' if k in joint else 'Cost only' if k in reported else 'Spending only')
        assert roster.at[k,'joint_change'] == {'GNB':'Enters','CRI':'Leaves'}.get(k,'Same')
    assert [x.loc[sorted(joint),f'pop{y}'].sum() for y in (2025,2030,2040,2050)] == [
        6588195551,6898667902,7465590049,7925152995]
    print('Eligibility verified. 130 report costs, 129 also have GDP, 132 have spending and 111 qualify for comparison.')
    print('Against the Excel joint roster, GNB enters and CRI leaves. PRK retains population without GDP or spending.')

    db = pd.read_stata(RAW / 'dashboard_country.dta', convert_categoricals=False).set_index('countrycode')
    np.testing.assert_array_equal(db.pop2025.reindex(x.index),x.pop_wdi2025)
    diff = x.pop_wdi2025 - x.pop2025
    np.testing.assert_array_equal(audit.wdi_minus_un, diff)
    np.testing.assert_allclose(audit.wdi_diff_pct, 100*diff/x.pop2025, rtol=1e-6, atol=1e-10, equal_nan=True)
    np.testing.assert_array_equal(audit.wdi_ge_1pct, diff.abs().ge(x.pop2025 * .01).astype(float).where(diff.notna()))
    assert (diff.eq(0).sum(),diff.abs().le(1).sum(),audit.wdi_ge_1pct.sum(),
            audit.loc[sorted(joint),'wdi_ge_1pct'].sum()) == (89,104,22,12)
    print('All 132 WDI baselines preserved. Absolute differences of at least 1% from F01 affect 22, including 12 joint members.')


if __name__ == '__main__':
    if not __debug__:
        raise RuntimeError('Run without -O to enable checks.')
    run()
