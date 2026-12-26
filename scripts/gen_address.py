#!/usr/bin/env python3
"""Sinh crates/tvkey-tools/data/dia-gioi.txt: đơn vị hành chính trước và sau 01/07/2025.

Hai nguồn dựng độc lập, đều MIT, được đối chiếu với nhau trước khi ghi:
  A. vietnam-address-kit (qua gói vietnam-address): Quyết định 19/2025/QĐ-TTg, các nghị quyết 2025 và 2026
  B. vn-local-divisions: danh mục Cục Thống kê, sapnhap.bando.com.vn
Xã / phường cũ bị chia: lấy hợp của hai nguồn, để người dùng thấy đủ phương án.
Chạy: python3 scripts/gen_address.py (cần npm). Có nghị quyết mới thì nâng số phiên bản gói rồi chạy lại.
Kiểm tra thay đổi mới ở https://danhmuchanhchinh.nso.gov.vn/NghiDinh.aspx"""
import json, os, re, subprocess, sys, tempfile, unicodedata

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'crates/tvkey-tools/data/dia-gioi.txt')
PKG = {'a': 'vietnam-address@0.2.0', 'b': 'vn-local-divisions@1.0.1'}
UNIT = {'Tỉnh': 'I', 'Thành phố': 'C', 'Quận': 'Q', 'Huyện': 'H', 'Thị xã': 'S', 'Phường': 'P', 'Xã': 'X', 'Thị trấn': 'T', 'Đặc khu': 'D'}
WARD_A = {4: 'T', 5: 'P', 6: 'X', 7: 'D'}
# TP Thủ Đức lập năm 2021 từ ba quận, tên quận cũ vẫn được dùng nhiều.
MORE_DISTRICTS = {'769': ['Q|2', 'Q|9', 'Q|Thủ Đức']}


def key(s):
    """Như keys() trong address.rs: dấu thanh dời về cuối từ, y = i, bỏ ký tự khác."""
    out = ''
    for w in re.split(r'[^\w]+', s.lower()):
        w = unicodedata.normalize('NFD', w).replace('y', 'i')
        tone = ''.join(c for c in w if c in '\u0300\u0301\u0303\u0309\u0323')
        out += ''.join(c for c in w if c not in tone) + tone
    return out


def split(full):
    for u in sorted(UNIT, key=len, reverse=True):
        if full.startswith(u + ' '):
            return UNIT[u], full[len(u) + 1:].strip()
    return '', full


def clean(s):
    s = re.sub(r'\s+', ' ', unicodedata.normalize('NFC', s).replace('’', "'")).strip()
    return re.sub(r'^(?:Phường |Quận )?0*(\d+)$', r'\1', s)      # "Phường 05" → "5"


def main():
    with tempfile.TemporaryDirectory() as t:
        for k, p in PKG.items():
            os.mkdir(f'{t}/{k}')
            subprocess.run(['npm', 'pack', p, '--silent'], cwd=f'{t}/{k}', check=True, stdout=subprocess.DEVNULL)
            subprocess.run('tar xzf *.tgz', shell=True, cwd=f'{t}/{k}', check=True)
        a = json.load(open(f'{t}/a/package/dist/data/admin.json', encoding='utf-8'))
        js = {f: open(f'{t}/b/package/dist/data/{f}-data.js', encoding='utf-8').read() for f in ('legacy', 'current', 'conversion')}

    def table(f, name):
        return [r.split('|') for r in re.search(r'const ' + name + r' = `(.*?)`', js[f], re.S)[1].split('\n')]

    conv = {r[0]: r[1:] for r in table('conversion', 'WARD_CONVERSIONS')}
    new_b = {r[0]: split(r[1]) for r in table('current', 'WARDS')}
    old_b = {r[0]: (*split(r[1]), r[2]) for r in table('legacy', 'WARDS')}
    dist_b = {r[0]: (*split(r[1]), r[2]) for r in table('legacy', 'DISTRICTS')}
    old_a = {r[0]: r for r in a['oldWards']}

    # ---- đối chiếu: lệch thì dừng, không đoán
    assert len(a['provinces']) == 34 and len(a['oldProvinces']) == 63 and len(a['wards']) == 3321 == len(new_b)
    assert {r[0] for r in a['wards']} == set(new_b)
    both = set(old_a) & set(old_b)
    clash = [k for k in both if not set(a['map'][k]) & set(conv[k])]
    assert not clash, clash
    diff = sum(set(a['map'][k]) != set(conv[k]) for k in both)
    print(f'xã phường cũ có ở cả hai nguồn: {len(both)}, khớp hoàn toàn: {len(both) - diff}, lệch số phương án: {diff}')

    out = ['# Sinh bởi scripts/gen_address.py – không sửa tay. Nguồn và giấy phép: NGUON.md']
    for code, name, city in a['provinces']:
        out.append(f'={code}|{"C" if city else "I"}|{clean(name)}')
    for code, name, typ, prov in a['wards']:
        b = clean(new_b[code][1])
        n = clean(name)
        if key(n) != key(b) and re.sub('[\u0300-\u036f]', '', key(n)) != re.sub('[\u0300-\u036f]', '', key(b)):
            print('  tên mới lệch, lấy nguồn B:', n, '→', b)
            n = b
        out.append(f'+{code}|{WARD_A[typ]}|{n}|{prov}')

    # tỉnh cũ → tỉnh mới, suy từ xã phường
    new_prov = {r[0]: r[3] for r in a['wards']}
    wards = {}
    for code, w in old_a.items():
        t, n, d = old_b.get(code, (WARD_A[w[2]], w[1], w[3]))
        # B đứng trước: phương án đầu của B là nơi nhận phần lớn phường cũ (khớp nguồn thứ ba 442/445)
        to = list(dict.fromkeys(conv.get(code, []) + a['map'][code]))
        rows = wards.setdefault(w[3], {})
        rows.setdefault((WARD_A[w[2]], clean(n)), []).extend(to)
        for alias in [w[1]] + (w[5] if len(w) > 5 else []):
            if key(clean(alias)) != key(clean(n)):
                rows.setdefault((WARD_A[w[2]], clean(alias)), []).extend(to)
    for code in set(old_b) - set(old_a):
        t, n, d = old_b[code]
        wards.setdefault(d, {}).setdefault((t, clean(n)), []).extend(conv[code])
    names = {d: {key(n) for _, n in rows} for d, rows in wards.items()}
    kept = 0
    for code, full, d, succ in (r for r in table('legacy', 'RETIRED_WARDS') if len(r) == 4 and r[3]):
        t, n = split(full)
        d2 = old_b[succ][2] if succ in old_b else d
        if key(n) not in names.get(d2, set()) and succ in conv:
            wards[d2].setdefault((t, clean(n)), []).extend(conv[succ])
            kept += 1
    alias = {}
    for code, full, prov, succ in (r for r in table('legacy', 'RETIRED_DISTRICTS')):
        alias.setdefault(succ, []).append('|'.join(split(full)))
    for d, more in MORE_DISTRICTS.items():
        alias.setdefault(d, []).extend(more)
    for d in a['oldDistricts']:     # nguồn A từng xếp TP Tân An vào Tiền Giang; tỉnh lấy theo danh mục Cục Thống kê
        if d[3] != dist_b[d[0]][2]:
            print('  tỉnh của quận huyện lệch, lấy nguồn B:', d, '→', dist_b[d[0]][2])
            d[3] = dist_b[d[0]][2]
        if key(clean(d[1])) != key(dist_b[d[0]][1]):
            print('  tên quận huyện lệch:', d[1], '/', dist_b[d[0]][1])
    a['oldDistricts'] = list({d[0]: d for d in a['oldDistricts']}.values())   # nguồn A liệt kê trùng
    alone = {k[2:]: v for k, v in a['map'].items() if k.startswith('d:')}

    total = 0
    for pc, pn, city in a['oldProvinces']:
        ds = [d for d in a['oldDistricts'] if d[3] == pc]
        to = {new_prov[c] for d in ds for v in wards.get(d[0], {}).values() for c in v} | {new_prov[c] for d in ds for c in alone.get(d[0], [])}
        assert len(to) == 1, (pn, to)
        out.append(f'~{"C" if city else "I"}|{clean(pn)}|{to.pop()}')
        for dc, dn, _, _ in ds:
            t = dist_b[dc][0]
            rows = wards.get(dc, {})
            own = ' '.join(alone[dc]) if not rows else ''    # huyện đảo không có xã
            out.append('@' + ';'.join([f'{t}|{clean(dn)}'] + alias.get(dc, [])) + ('>' + own if own else ''))
            merged = {}
            for (wt, wn), codes in rows.items():
                merged.setdefault((wt, key(wn)), (wn, []))[1].extend(codes)
            for (wt, _), (wn, codes) in merged.items():
                out.append(f'{wt}|{wn}|{" ".join(dict.fromkeys(codes))}')
                total += 1
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    text = '\n'.join(out) + '\n'
    open(OUT, 'w', encoding='utf-8', newline='\n').write(text)
    print(f'{total} tên xã phường cũ (thêm {kept} tên đã bỏ trước 2025), {len(text.encode()) // 1024} KB')


if __name__ == '__main__':
    sys.exit(main())
