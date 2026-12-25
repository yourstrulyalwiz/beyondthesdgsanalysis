"""Optional build for the packaged Phase 4 files and variable dictionary.

Run python tools/build_phase4.py from the project. Requires Python 3.10+,
pandas and numpy. The Stata workflow uses 04_consolidate_population.do
independently. This builder reads only upstream files, never edits them
and refuses to run with assertions disabled.
"""
import datetime
from pathlib import Path
import xml.etree.ElementTree as ET
from zipfile import ZipFile

import numpy as np
import pandas as pd
from pandas.io.stata import StataWriterUTF8

ROOT = Path(__file__).resolve().parents[1]
RAW, MID, OUT, DOC = (ROOT / x for x in ('01_raw', '03_intermediate', '04_outputs', '05_documentation'))
GUY = ROOT / 'Global WASH Cost Estimates, 08Dec2026.xlsx'
EXCEL = RAW / 'Beyond_SDGs_Country_Groups_2026_12_06.xlsx'
FILES = {'F01': RAW / 'WUP2025-F01-Degree-of-Urbanization_Pop_by_category.xlsx',
         'F14': RAW / 'WUP2025-F14-National-Definitions_Pop_by_category.xlsx'}
SOURCES = ('country_master.dta', '02_gdp_projections.dta', '03_annualized_spending.dta')
YEARS = range(2024, 2051)
BENCH = (2024, 2030, 2035, 2040, 2045, 2050)
PARTS = {'pop': ('F01', 'Total'), 'pop_rur': ('F01', 'Rural'),
         'pop_urb': ('F01', 'Cities and Towns'), 'pop_rur_nat': ('F14', 'Rural'),
         'pop_urb_nat': ('F14', 'Urban')}
FLAGS = {
    'sample_population': 'Both UN definitions complete for all 27 mid-years',
    'sample_req_raw': 'On the December 8 cost input roster',
    'sample_req_main': 'Included by both December 8 reporting flags',
    'sample_req_main_gdp': 'Reported cost roster with positive project GDP in 2025',
    'sample_gap_main': 'Reported cost roster with project GDP and WSS spending',
    'pop_guy_diff': 'Guy F01 inputs differ from UN (missing outside cost roster)',
}


def cells(book, tab, first, last, columns=None):
    """Read stored Excel cells, including the original workbook formula caches."""
    with ZipFile(book) as z:
        names = [s.get('name') for s in ET.fromstring(z.read('xl/workbook.xml')).find('{*}sheets')]
        lookup = []
        if 'xl/sharedStrings.xml' in z.namelist():
            lookup = [''.join(t.text or '' for t in x.findall('.//{*}t'))
                      for x in ET.fromstring(z.read('xl/sharedStrings.xml'))]
        rows = {}
        with z.open(f'xl/worksheets/sheet{names.index(tab)+1}.xml') as stream:
            for _, row in ET.iterparse(stream, events=('end',)):
                if row.tag.rsplit('}', 1)[-1] != 'row':
                    continue
                i = int(row.get('r'))
                if i > last:
                    break
                if i >= first:
                    out = {}
                    for c in row.findall('{*}c'):
                        k = c.get('r').rstrip('0123456789')
                        if columns and k not in columns:
                            continue
                        v, typ = c.findtext('{*}v'), c.get('t')
                        if typ == 'inlineStr':
                            v = ''.join(c.itertext())
                        elif v is None:
                            continue
                        elif typ == 's':
                            v = lookup[int(v)]
                        elif typ in (None, 'n'):
                            v = float(v)
                        if v not in (None, ''):
                            out[k] = v
                    rows[i] = out
                row.clear()
        return pd.DataFrame.from_dict(rows, orient='index').sort_index()


def prior_data():
    frames, labels, formats, codes, source = [], {}, {}, {}, {}
    for fn in SOURCES:
        with pd.read_stata(MID / fn, iterator=True) as r:
            part = r.read(convert_categoricals=False).set_index('iso3', verify_integrity=True).sort_index()
            names = r.variable_labels()
            fmt = dict(zip(r._varlist, r._fmtlist))
            val = r.value_labels()
            assert len(part) == 151 and part.index.str.fullmatch('[A-Z]{3}').all()
            if frames:
                assert frames[0].index.equals(part.index)
                for prev in frames:
                    for key in part.columns.intersection(prev.columns):
                        pd.testing.assert_series_equal(prev[key], part[key], check_dtype=False, check_exact=True)
            keep = [k for k in part if k not in source]
            frames.append(part[keep])
            for k in (['iso3'] if not source else []) + keep:
                source[k], labels[k], formats[k] = fn, names[k], fmt[k]
                if k in val:
                    codes[k] = val[k]
    for meta in (labels, formats, source):
        meta['pop_wdi2025'] = meta.pop('pop2025')
    labels['pop_wdi2025'] = 'Dashboard population in 2025 (WDI, people)'
    merged = pd.concat(frames, axis=1, verify_integrity=True).rename(columns={'pop2025': 'pop_wdi2025'})
    assert merged.shape == (151, 285)
    return merged, labels, formats, codes, source


def un_levels(index, labels, source):
    data = {}
    for stub, (tag, tab) in {**PARTS, 'verify': ('F14', 'Total')}.items():
        tbl = cells(FILES[tag], tab, 1, 328)
        assert tbl.loc[1, 'E'] == 'ISO3_Code'
        headers = {str(v): k for k, v in tbl.loc[1].items()}
        assert headers['2024'] == 'CG' and headers['2050'] == 'DG'
        records = tbl.loc[tbl.E.isin(index)].set_index('E', verify_integrity=True).reindex(index)
        for year in YEARS:
            values = pd.to_numeric(records[headers[str(year)]], errors='raise')
            assert values.between(0, 2100000).all()
            people = (values * 1000).round().astype('int32')
            if stub == 'verify':
                assert people.eq(data[f'pop{year}']).all()
                continue
            field = f'{stub}{year}'
            data[field] = people
            labels[field] = f'UN WUP 2025 {tag} - {tab}, {year} (people)'
            source[field] = f'UN DESA WUP 2025 {tag}, {tab}, {headers[str(year)]} (thousands x 1,000, rounded)'
    for year in YEARS:
        total = data[f'pop{year}']
        assert total.gt(0).all()
        for suffix in ('', '_nat'):
            assert (data[f'pop_rur{suffix}{year}'] + data[f'pop_urb{suffix}{year}']).eq(total).all()
    return pd.DataFrame(data, index=index)


def costing_inputs():
    """Match the undated code-free rows by validated names and positions."""
    ca = cells(GUY, 'Cost Algorithms', 6, 136, set('ABLMNOPQRSTUVW'))
    ca = ca.set_index('B', verify_integrity=True)
    rep = cells(GUY, 'S3_Country', 6, 136, {'B', 'N', 'AA'}).set_index('B', verify_integrity=True)
    assert len(ca) == 131 and ca.index.equals(rep.index)
    assert rep.N.eq(rep.AA).all() and rep.N.eq(rep.index != 'CRI').all()
    result = {}
    for tag, tab in [('F01', 'UN Pop 2025'), ('F14', 'UN Pop 2024')]:
        table = cells(GUY, tab, 1, 132)
        assert [int(v) for v in table.loc[1, list('BCDEFGHIJKLM')]] == list(BENCH) * 2
        table = table.iloc[1:].set_axis(ca.index)
        assert table.A.eq(ca.A).all()
        for area, block, alg in [('rur', 'BCDEFG', 'LMNOPQ'), ('urb', 'HIJKLM', 'RSTUVW')]:
            for year, col, cost in zip(BENCH, block, alg):
                v = (pd.to_numeric(table[col]) * 1000).round()
                if tag == 'F01':
                    np.testing.assert_equal(v.to_numpy(), (ca[cost] * 1000).round().to_numpy())
                result[tag, area, year] = v
    return rep, result


def compare(df, rep, inputs):
    old = cells(EXCEL, 'Countries', 8, 158, set('BLMR')).set_index('B', verify_integrity=True)
    old = old.loc[df.index, ['L', 'M', 'R']].astype('int8')
    old.columns = ['excel_req', 'excel_spending', 'excel_joint']
    assert rep.index.isin(df.index).all()
    df['sample_population'] = np.int8(1)
    df['sample_req_raw'] = df.index.isin(rep.index).astype('int8')
    df['sample_req_main'] = rep.N.reindex(df.index, fill_value=0).astype('int8')
    df['sample_req_main_gdp'] = (df.sample_req_main.eq(1) & df.gdp2025_usd.gt(0)).astype('int8')
    df['sample_gap_main'] = df.sample_req_main_gdp * df.sample_spending
    assert old.excel_req.equals(df.sample_req_raw.rename('excel_req'))
    assert df.sample_req_raw.eq(df.sample_requirements_roster).all()
    assert df.sample_gap_main.eq(df.sample_req_main * df.sample_spending).all()
    assert df.sample_req_main_gdp.eq(df.sample_req_main * (df.index != 'PRK')).all()
    assert (df.sample_req_main + df.sample_spending).ge(1).all()
    for before, after in ((old.excel_spending, df.sample_spending), (old.excel_joint, df.sample_gap)):
        assert (after - before).eq((df.index == 'GNB').astype(int)).all()
    assert (df.sample_gap - df.sample_gap_main).eq((df.index == 'CRI').astype(int)).all()
    assert list(df[list(FLAGS)[:-1]].sum()) == [151, 131, 130, 129, 111]
    audit = df[['countryname']].assign(years_verified=len(YEARS))
    audit[['pop_wdi2025','pop2025']] = df[['pop_wdi2025','pop2025']]
    audit['wdi_minus_un'] = df.pop_wdi2025 - df.pop2025
    audit['wdi_diff_pct'] = 100 * audit.wdi_minus_un / df.pop2025
    audit['wdi_ge_1pct'] = audit.wdi_diff_pct.abs().ge(1).where(df.pop_wdi2025.notna())
    audit['wdi_ge_1pct'] = audit.wdi_ge_1pct.astype('float64')
    audit['sample_req_raw'] = df.sample_req_raw
    for tag, suffix in [('F01', ''), ('F14', '_nat')]:
        count = pd.Series(0, index=rep.index)
        for area in ('rur', 'urb'):
            for y in BENCH:
                count += inputs[tag, area, y].eq(df.loc[rep.index, f'pop_{area}{suffix}{y}']).astype(int)
        if tag == 'F01':
            assert (count != 12).sum() == 1 and count['BLR'] == 6
        else:
            assert count.eq(12).all()
        audit[f'guy_{tag.lower()}_match'] = count
    audit['pop_guy_diff'] = audit.guy_f01_match.lt(12).astype('float64').where(df.sample_req_raw.eq(1))
    df['pop_guy_diff'] = audit.pop_guy_diff
    for i, year in enumerate(BENCH):
        original = inputs['F01', 'urb', year]
        if i < 5:
            assert original.BLR == df.loc['BLR', f'pop_urb{BENCH[i+1]}']
        else:
            assert pd.isna(original.BLR) and df.loc['BLR', 'pop_urb2050'] == 6083446
        audit[f'guy_urb{year}'] = original
        audit[f'pop_urb{year}'] = df[f'pop_urb{year}']
    members = ['sample_requirements_roster', 'sample_requirements_gdp', 'sample_spending',
               'sample_gap', *list(FLAGS)[:-1]]
    roster = pd.concat([df[['countryname']], old, df[members]], axis=1)
    roster['coverage'] = np.select([df.sample_gap_main.eq(1), df.sample_req_main.eq(1)],
                                   ['Matched', 'Cost only'], default='Spending only')
    roster['joint_change'] = np.select([df.sample_gap_main.gt(old.excel_joint),
                                        df.sample_gap_main.lt(old.excel_joint)], ['Enters','Leaves'], default='Same')
    return audit, roster


def dictionary(df, labels, codes, source):
    p1 = cells(DOC / 'country_master_dictionary.xlsx', 'Dictionary', 8, 80).set_index('B')
    p3 = pd.read_csv(DOC / '03_annualized_spending_dictionary.csv', keep_default_na=False).set_index('variable')
    notes = {'sample_req_raw': 'Copy of the December cost roster. Includes CRI and PRK.',
             'sample_req_main': 'Excludes CRI only from the cost roster.',
             'sample_req_main_gdp': 'Excludes PRK from the reporting roster because GDP is missing.',
             'sample_gap_main': 'Use this joint sample in later comparisons. Includes GNB and excludes CRI.',
             'sample_gap': 'Legacy Phase 3 selection. Use sample_gap_main for the revised sample.',
             'pop_guy_diff': 'Blank outside the raw roster. BLR has five shifted values and one blank.',
             'pop_wdi2025': 'Renamed from Phase 1 pop2025. Missing for 19 economies without dashboard data.',
             'gdp_sole_peer': 'Blank when no substitution depends on one donor.',
             'gdp_first_fill': 'Blank if no peer substitution was made.',
             'gdp_last_fill': 'Blank if no peer substitution was made.'}
    rows = []
    for j, key in enumerate(df, 1):
        src = source[key]
        unit, detail = 'Code', ''
        if src == SOURCES[0]:
            k = 'pop2025' if key == 'pop_wdi2025' else key
            unit, detail = p1.at[k, 'D'], p1.at[k, 'E']
        elif src == SOURCES[1]:
            if key.startswith(('gdp_cagr', 'gdp_growth_peer', 'gdp_growth_original', 'gdp_growth_applied')):
                unit = 'Decimal rate'
            elif key.endswith('_usd'):
                unit = 'Constant 2025 USD'
            elif key.startswith(('gdp_nfill', 'gdp_peer_n')):
                unit = 'Economies'
            elif key in ('gdp_first_fill','gdp_last_fill'):
                unit = 'Year'
            elif key == 'gdp_imp_years':
                unit = 'Years'
            elif key in codes:
                unit = 'Indicator'
            detail = 'See 02_gdp_dictionary.md'
        elif src == SOURCES[2]:
            unit, detail = p3.at[key, 'unit'], p3.at[key, 'source_or_calculation']
        elif key in FLAGS:
            unit = 'Indicator'
        else:
            unit = 'People'
        coding = ', '.join(f'{v} = {s}' for v, s in codes.get(key, {}).items())
        note = '. '.join(s for s in (coding, notes.get(key,'')) if s)
        count = int((df[key].notna() & df[key].ne('')).sum())
        rows.append([j, key, labels[key], unit, src, detail, note, count, len(df) - count])
    return pd.DataFrame(rows, columns=['position','variable','description','unit','source',
                                       'detail','codes_and_notes','populated','blank_or_missing'])


def build():
    df, labels, formats, codes, source = prior_data()
    levels = un_levels(df.index, labels, source)
    df = pd.concat([df, levels], axis=1, verify_integrity=True)
    audit, roster = compare(df, *costing_inputs())
    df = df.reset_index()
    assert df.shape == (151, 427)
    labels.update(FLAGS)
    for key in FLAGS:
        codes[key] = {0:'No', 1:'Yes'}
    for k, src in zip(FLAGS, ['F01 and F14, 2024-2050','Cost Algorithms B6:B136',
                              'S3_Country N and AA','sample_req_main and positive gdp2025_usd',
                              'sample_req_main_gdp and sample_spending','UN Pop 2025 and official F01']):
        source[k] = src
    assert all(labels[k] and len(labels[k]) <= 80 for k in df)
    meta = dictionary(df, labels, codes, source)
    assert meta.unit.notna().all()
    path = MID / '04_master_population.dta'
    writer = StataWriterUTF8(path, df, write_index=False, version=118, time_stamp=datetime.datetime(2026,12,25),
                             variable_labels=labels, value_labels=codes,
                             data_label='Beyond the SDGs - country master with UN population, 2024-2050')
    for j, k in enumerate(df):
        if k in formats:
            writer.fmtlist[j] = formats[k]
        if k in levels:
            writer.fmtlist[j] = '%16.0fc'
    writer.write_file()
    readback = pd.read_stata(path, convert_categoricals=False)
    pd.testing.assert_frame_equal(df, readback, check_dtype=False, check_exact=True)
    meta.to_csv(DOC / '04_master_population_dictionary.csv', index=False)
    audit.to_csv(OUT / '04_population_validation.csv', index_label='iso3', float_format='%.16g')
    roster.to_csv(OUT / '04_sample_reconciliation.csv', index_label='iso3')
    print(f'{path.name}: {len(df)} economies, {len(df.columns)} fields, {levels.size:,} UN population cells')
    print(roster.coverage.value_counts().to_string())


if __name__ == '__main__':
    if not __debug__:
        raise RuntimeError('Run without -O so validation assertions are enabled.')
    build()
