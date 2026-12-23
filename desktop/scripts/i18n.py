#!/usr/bin/env python3
"""tVKey – luồng đa ngôn ngữ tự động (kiểu gettext).

Ngôn ngữ nguồn là tiếng Việt: mọi chuỗi hiển thị viết _('…') trong mã Pascal.

  python3 scripts/i18n.py            trích chuỗi → lang/tvkey.pot, cập nhật lang/*.po, sinh src/tvk_lang_data.inc
  python3 scripts/i18n.py --check    kiểm tra cho CI: chuỗi tiếng Việt chưa bọc _(), chuỗi chưa dịch,
                                     file .pot / .po / .inc chưa cập nhật → mã thoát 1
  python3 scripts/i18n.py --wrap     (một lần / khi cần) tự bọc _() quanh chuỗi tiếng Việt trong phần mã lệnh
  python3 scripts/i18n.py --todo en  liệt kê chuỗi chưa dịch của một ngôn ngữ

Thêm ngôn ngữ: tạo lang/<mã>.po (chép từ lang/tvkey.pot), dịch bằng Poedit / Weblate / Crowdin, chạy lại script.
Bỏ qua một dòng: thêm chú thích {noi18n} trên dòng đó (VD chuỗi là dữ liệu, không phải chữ hiển thị).
Chuỗi trong khai báo const được trích để dịch nhưng không bọc được – nơi dùng phải gọi _(Hằng).
"""
import os
import re
import sys
import glob

ROOT = os.path.normpath(os.path.join(os.path.dirname(__file__), '..'))
SRC = os.path.join(ROOT, 'src')
LANG = os.path.join(ROOT, 'lang')
POT = os.path.join(LANG, 'tvkey.pot')
INC = os.path.join(SRC, 'tvk_lang_data.inc')
VI = re.compile('[' + 'àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ' + 'ÀÁẢÃẠĂẰẮẲẴẶÂẦẤẨẪẬÈÉẺẼẸÊỀẾỂỄỆÌÍỈĨỊÒÓỎÕỌÔỒỐỔỖỘƠỜỚỞỠỢÙÚỦŨỤƯỪỨỬỮỰỲÝỶỸỴĐ' + ']')
SKIP_FILES = {'tvk_lang_data.inc', 'tvk_i18n.pas'}
SECTION_KW = {'const', 'type', 'var', 'resourcestring', 'threadvar'}
CODE_KW = {'begin', 'implementation', 'initialization', 'finalization', 'interface'}
HEADER_KW = {'procedure', 'function', 'constructor', 'destructor', 'operator'}


# ---------------------------------------------------------------- Pascal tokenizer
def tokenize(src):
    """Trả về danh sách token (kind, text, start, end, line). kind: str, ident, sym, comment."""
    toks = []
    i, n, line = 0, len(src), 1
    while i < n:
        c = src[i]
        if c == '\n':
            line += 1
            i += 1
            continue
        if c in ' \t\r':
            i += 1
            continue
        st = i
        if c == '{':
            j = src.find('}', i)
            j = n if j < 0 else j + 1
            toks.append(('comment', src[i:j], st, j, line))
            line += src.count('\n', i, j)
            i = j
            continue
        if src.startswith('(*', i):
            j = src.find('*)', i)
            j = n if j < 0 else j + 2
            toks.append(('comment', src[i:j], st, j, line))
            line += src.count('\n', i, j)
            i = j
            continue
        if src.startswith('//', i):
            j = src.find('\n', i)
            j = n if j < 0 else j
            toks.append(('comment', src[i:j], st, j, line))
            i = j
            continue
        if c == "'" or (c == '#' and i + 1 < n and (src[i + 1].isdigit() or src[i + 1] == '$')):
            # chuỗi ghép: 'abc'#13#10'def'
            j = i
            while j < n and (src[j] == "'" or (src[j] == '#' and j + 1 < n and (src[j + 1].isdigit() or src[j + 1] == '$'))):
                if src[j] == "'":
                    j += 1
                    while j < n:
                        if src[j] == "'":
                            if j + 1 < n and src[j + 1] == "'":
                                j += 2
                                continue
                            j += 1
                            break
                        j += 1
                else:
                    j += 1
                    if j < n and src[j] == '$':
                        j += 1
                        while j < n and src[j] in '0123456789abcdefABCDEF':
                            j += 1
                    else:
                        while j < n and src[j].isdigit():
                            j += 1
            toks.append(('str', src[i:j], st, j, line))
            i = j
            continue
        if c.isalpha() or c == '_':
            j = i
            while j < n and (src[j].isalnum() or src[j] == '_'):
                j += 1
            toks.append(('ident', src[i:j], st, j, line))
            i = j
            continue
        if src.startswith(':=', i) or src.startswith('<>', i) or src.startswith('<=', i) or src.startswith('>=', i):
            toks.append(('sym', src[i:i + 2], st, i + 2, line))
            i += 2
            continue
        toks.append(('sym', c, st, i + 1, line))
        i += 1
    return toks


def decode(lit):
    """'a''b'#9'c' → giá trị chuỗi"""
    out, i, n = [], 0, len(lit)
    while i < n:
        if lit[i] == "'":
            i += 1
            while i < n:
                if lit[i] == "'":
                    if i + 1 < n and lit[i + 1] == "'":
                        out.append("'")
                        i += 2
                        continue
                    i += 1
                    break
                out.append(lit[i])
                i += 1
        elif lit[i] == '#':
            i += 1
            if i < n and lit[i] == '$':
                j = i + 1
                while j < n and lit[j] in '0123456789abcdefABCDEF':
                    j += 1
                out.append(chr(int(lit[i + 1:j], 16)))
            else:
                j = i
                while j < n and lit[j].isdigit():
                    j += 1
                out.append(chr(int(lit[i:j])))
            i = j
        else:
            i += 1
    return ''.join(out)


def scan_file(path):
    """Liệt kê chuỗi: dict(value, start, end, line, ctx) – ctx: 'wrapped' | 'code' | 'decl' | 'skip'."""
    src = open(path, encoding='utf-8').read()
    toks = tokenize(src)
    res = []
    section = 'code'      # 'decl' khi trong khối const/type/var cấp ngoài
    header = False        # đang trong khai báo procedure/function (tham số mặc định)
    depth = 0
    noi18n_lines = {t[4] for t in toks if t[0] == 'comment' and 'noi18n' in t[1]}
    prev_line_last = {}
    for k, t in enumerate(toks):
        kind, text, st, en, line = t
        if kind == 'comment':
            continue
        low = text.lower() if kind == 'ident' else ''
        # đầu dòng?
        first_on_line = prev_line_last.get(line) is None
        prev_line_last[line] = k
        if kind == 'sym':
            if text == '(' or text == '[':
                depth += 1
            elif text == ')' or text == ']':
                depth = max(0, depth - 1)
            elif text == ';' and depth == 0 and header:
                header = False
        if kind == 'ident' and depth == 0:
            if low in HEADER_KW:
                header = True
            elif low in SECTION_KW and first_on_line:
                section = 'decl'
            elif low in CODE_KW:
                section = 'code'
        if kind != 'str':
            continue
        val = decode(text)
        prev = [x for x in toks[max(0, k - 3):k] if x[0] != 'comment']
        wrapped = len(prev) >= 2 and prev[-1][1] == '(' and prev[-2][1] == '_'
        if wrapped:
            ctx = 'wrapped'
        elif line in noi18n_lines:
            ctx = 'skip'
        elif header or section == 'decl':
            ctx = 'decl'
        else:
            ctx = 'code'
        res.append(dict(value=val, start=st, end=en, line=line, ctx=ctx, text=text))
    return src, res


def source_files():
    fs = sorted(glob.glob(os.path.join(SRC, '*.pas')) + [f for f in glob.glob(os.path.join(SRC, '*.inc')) if os.path.basename(f) not in SKIP_FILES]) + [os.path.join(ROOT, 'tvkey.lpr')]
    return [f for f in fs if os.path.basename(f) not in SKIP_FILES and os.path.exists(f)]


def rel(p):
    return os.path.relpath(p, ROOT).replace('\\', '/')


# ---------------------------------------------------------------- wrap
def do_wrap():
    total = 0
    for f in source_files():
        src, items = scan_file(f)
        todo = [x for x in items if x['ctx'] == 'code' and VI.search(x['value'])]
        if not todo:
            continue
        out, pos = [], 0
        for x in todo:
            out.append(src[pos:x['start']])
            out.append('_(' + x['text'] + ')')
            pos = x['end']
        out.append(src[pos:])
        open(f, 'w', encoding='utf-8', newline='').write(''.join(out))
        total += len(todo)
        print(f'  {rel(f)}: bọc {len(todo)} chuỗi')
    print(f'Đã bọc {total} chuỗi.')


# ---------------------------------------------------------------- extract
def collect():
    """msgid → danh sách tham chiếu file:dòng; và danh sách chuỗi tiếng Việt chưa bọc"""
    ids, unwrapped = {}, []
    for f in source_files():
        _, items = scan_file(f)
        for x in items:
            v = x['value']
            if x['ctx'] == 'wrapped' or (x['ctx'] == 'decl' and VI.search(v)):
                if v.strip() == '':
                    continue
                ids.setdefault(v, []).append(f'{rel(f)}:{x["line"]}')
            elif x['ctx'] == 'code' and VI.search(v):
                unwrapped.append(f'{rel(f)}:{x["line"]}: {x["text"][:90]}')
    return ids, unwrapped


def po_quote(s):
    s = s.replace('\\', '\\\\').replace('"', '\\"').replace('\t', '\\t').replace('\r', '\\r')
    if '\n' in s:
        parts = s.split('\n')
        lines = ['""'] + ['"' + p + '\\n"' for p in parts[:-1]] + (['"' + parts[-1] + '"'] if parts[-1] else [])
        return '\n'.join(lines)
    return '"' + s + '"'


def po_unquote(s):
    s = s.strip()
    if len(s) < 2:
        return ''
    s = s[1:-1]
    out, i = [], 0
    while i < len(s):
        if s[i] == '\\' and i + 1 < len(s):
            c = s[i + 1]
            out.append({'n': '\n', 't': '\t', 'r': '\r'}.get(c, c))
            i += 2
        else:
            out.append(s[i])
            i += 1
    return ''.join(out)


def read_po(path):
    """→ (header_str, entries: dict msgid → dict(str, fuzzy, comments, obsolete))"""
    entries, header = {}, ''
    if not os.path.exists(path):
        return header, entries
    cur = dict(id=None, str='', fuzzy=False, tcomments=[], mode=None, obsolete=False)

    def flush():
        nonlocal header
        if cur['id'] is not None:
            if cur['id'] == '' and not cur['obsolete']:
                header = cur['str']
            elif cur['id'] != '':
                entries[cur['id']] = dict(str=cur['str'], fuzzy=cur['fuzzy'], tcomments=cur['tcomments'][:],
                                          obsolete=cur['obsolete'])
        cur.update(id=None, str='', fuzzy=False, tcomments=[], mode=None, obsolete=False)

    for raw in open(path, encoding='utf-8-sig').read().split('\n'):
        t = raw.strip()
        obs = False
        if t.startswith('#~'):
            obs = True
            t = t[2:].strip()
        if not t:
            flush()
            continue
        if t.startswith('#,'):
            if cur['mode'] == 'str':
                flush()
            cur['fuzzy'] = 'fuzzy' in t
        elif t.startswith('# ') or t == '#':
            if cur['mode'] == 'str':
                flush()
            cur['tcomments'].append(t[2:] if len(t) > 1 else '')
        elif t.startswith('#'):
            continue
        elif t.startswith('msgid '):
            if cur['mode'] == 'str':
                flush()
            cur['id'] = po_unquote(t[6:])
            cur['mode'] = 'id'
            cur['obsolete'] = obs
        elif t.startswith('msgstr '):
            cur['str'] = po_unquote(t[7:])
            cur['mode'] = 'str'
        elif t.startswith('"'):
            if cur['mode'] == 'id':
                cur['id'] += po_unquote(t)
            elif cur['mode'] == 'str':
                cur['str'] += po_unquote(t)
    flush()
    return header, entries


POT_HEADER = ('Project-Id-Version: tVKey\\n"\n"Report-Msgid-Bugs-To: tinsoftware89@gmail.com\\n"\n'
              '"MIME-Version: 1.0\\n"\n"Content-Type: text/plain; charset=UTF-8\\n"\n"Content-Transfer-Encoding: 8bit\\n"\n'
              '"X-Source-Language: vi\\n')


def write_pot(ids):
    out = ['# tVKey – mẫu bản dịch (sinh tự động bởi scripts/i18n.py – không sửa tay).',
           '# Ngôn ngữ nguồn: tiếng Việt. Thuật ngữ: docs/thuat-ngu.md',
           '# msgid "@ngữ cảnh|chữ": cùng chữ nguồn nhưng nghĩa khác – chỉ dịch phần sau dấu |.', 'msgid ""', 'msgstr ""', '"' + POT_HEADER + '"', '']
    for k in sorted(ids, key=lambda s: (ids[s][0].split(':')[0], int(ids[s][0].split(':')[1]))):
        out.append('#: ' + ' '.join(ids[k][:4]))
        out.append('msgid ' + po_quote(k))
        out.append('msgstr ""')
        out.append('')
    return '\n'.join(out)


def write_po(code, header, ids, old):
    out = []
    if not header:
        header = POT_HEADER.replace('\\n"\n"', '\n').replace('\\n', '\n') + f'Language: {code}\n'
    out.append(f'# tVKey – bản dịch "{code}". Sửa msgstr; mục mới do scripts/i18n.py thêm vào.')
    out.append('# Thuật ngữ: docs/thuat-ngu.md · msgid "@ngữ cảnh|chữ": chỉ dịch phần sau dấu |.')
    out.append('msgid ""')
    out.append('msgstr ' + po_quote(header))
    out.append('')
    order = sorted(ids, key=lambda s: (ids[s][0].split(':')[0], int(ids[s][0].split(':')[1])))
    for k in order:
        e = old.get(k)
        for c in (e['tcomments'] if e else []):
            out.append('# ' + c if c else '#')
        out.append('#: ' + ' '.join(ids[k][:4]))
        if e and e['fuzzy']:
            out.append('#, fuzzy')
        out.append('msgid ' + po_quote(k))
        out.append('msgstr ' + po_quote(e['str'] if e else ''))
        out.append('')
    # giữ bản dịch cũ không còn dùng (để tái sử dụng khi chuỗi quay lại)
    for k, e in sorted(old.items()):
        if k not in ids and e['str']:
            out.append('#~ msgid ' + po_quote(k).replace('\n', '\n#~ '))
            out.append('#~ msgstr ' + po_quote(e['str']).replace('\n', '\n#~ '))
            out.append('')
    return '\n'.join(out)


def pas_lit(s):
    """chuỗi Python → hằng chuỗi Pascal (chia đoạn ≤ 200 ký tự)"""
    if s == '':
        return "''"
    parts, buf = [], ''
    for ch in s:
        if ord(ch) < 32:
            if buf:
                parts.append("'" + buf.replace("'", "''") + "'")
                buf = ''
            parts.append('#' + str(ord(ch)))
        else:
            buf += ch
            if len(buf) >= 200:
                parts.append("'" + buf.replace("'", "''") + "'")
                buf = ''
    if buf:
        parts.append("'" + buf.replace("'", "''") + "'")
    # ghép: các đoạn liền nhau, xuống dòng mỗi ~3 đoạn
    out, line = [], ''
    for p in parts:
        if len(line) + len(p) > 220 and line:
            out.append(line)
            line = ''
        line += p
    out.append(line)
    return ' +\n    '.join(out)


def write_inc(langs):
    out = ['{ tVKey – bản dịch nhúng vào exe. SINH TỰ ĐỘNG bởi scripts/i18n.py từ lang/*.po – không sửa tay. }', '']
    codes = sorted(langs)
    out.append("const\n  EMB_LANGS = '" + ';'.join(codes) + "';\n")
    for c in codes:
        pairs = [(k, v) for k, v in sorted(langs[c].items())]
        if not pairs:
            out.append(f'  EMB_{c.upper()}: array[0..1] of string = (\'\', \'\');\n')
            continue
        out.append(f'  EMB_{c.upper()}: array[0..{2 * len(pairs) - 1}] of string = (')
        items = []
        for k, v in pairs:
            items.append('    ' + pas_lit(k) + ',\n    ' + pas_lit(v))
        out.append(',\n'.join(items) + ');\n')
    out.append('procedure LoadEmbedded(const Code: string; Tbl: TFPStringHashTable);')
    out.append('var\n  i: Integer;\nbegin')
    for c in codes:
        out.append(f"  if Code = '{c}' then\n    for i := 0 to High(EMB_{c.upper()}) div 2 do\n"
                   f"      if EMB_{c.upper()}[2 * i] <> '' then\n        Tbl.Items[EMB_{c.upper()}[2 * i]] := EMB_{c.upper()}[2 * i + 1];")
    if not codes:
        out.append('  if (Code = \'\') or (Tbl = nil) then\n    Exit;')
    out.append('end;\n')
    return '\n'.join(out)


def build():
    ids, unwrapped = collect()
    os.makedirs(LANG, exist_ok=True)
    files = {POT: write_pot(ids) + '\n'}
    langs, stats = {}, []
    for po in sorted(glob.glob(os.path.join(LANG, '*.po'))):
        code = os.path.splitext(os.path.basename(po))[0]
        header, old = read_po(po)
        files[po] = write_po(code, header, ids, old) + '\n'
        tr = {k: old[k]['str'] for k in ids if k in old and old[k]['str'] and not old[k]['fuzzy']}
        langs[code] = tr
        stats.append((code, len(tr), len(ids)))
    files[INC] = write_inc(langs)
    return ids, unwrapped, files, stats


def main():
    for st in (sys.stdout, sys.stderr):   # console Windows (cp1252) không in được tiếng Việt
        if hasattr(st, 'reconfigure'):
            st.reconfigure(encoding='utf-8', errors='replace')
    args = sys.argv[1:]
    if '--wrap' in args:
        do_wrap()
        return 0
    if '--todo' in args:
        code = args[args.index('--todo') + 1]
        ids, _ = collect()
        _, old = read_po(os.path.join(LANG, code + '.po'))
        for k in ids:
            if k not in old or not old[k]['str'] or old[k]['fuzzy']:
                print(po_quote(k), '  #', ids[k][0])
        return 0
    ids, unwrapped, files, stats = build()
    if '--check' in args:
        bad = 0
        if unwrapped:
            print(f'Lỗi: {len(unwrapped)} chuỗi tiếng Việt chưa bọc _() (thêm {{noi18n}} nếu là dữ liệu):')
            for u in unwrapped[:50]:
                print('  ' + u)
            bad = 1
        # hằng chuỗi Pascal > 255 byte làm hỏng bảng dịch nhúng (không tra được) → bắt chia câu
        long = [k for k in ids if len(k.encode('utf-8')) > 255]
        if long:
            print(f'Lỗi: {len(long)} chuỗi dài quá 255 byte – chia thành 2 chuỗi _() ngắn hơn:')
            for k in long:
                print('  ' + ids[k][0] + ': ' + k[:70] + '…')
            bad = 1
        for code, n, tot in stats:
            if n < tot:
                print(f'Lỗi: lang/{code}.po còn {tot - n}/{tot} chuỗi chưa dịch – chạy: python3 scripts/i18n.py --todo {code}')
                bad = 1
        for p, content in files.items():
            cur = open(p, encoding='utf-8').read() if os.path.exists(p) else ''
            if cur != content:
                print(f'Lỗi: {rel(p)} chưa cập nhật – chạy: python3 scripts/i18n.py')
                bad = 1
        if not bad:
            print(f'i18n OK: {len(ids)} chuỗi; ' + ', '.join(f'{c} {n}/{t}' for c, n, t in stats))
        return bad
    for p, content in files.items():
        cur = open(p, encoding='utf-8').read() if os.path.exists(p) else ''
        if cur != content:
            open(p, 'w', encoding='utf-8', newline='\n').write(content)
            print('  ghi', rel(p))
    print(f'{len(ids)} chuỗi; ' + ', '.join(f'{c}: đã dịch {n}/{t}' for c, n, t in stats))
    if unwrapped:
        print(f'Cảnh báo: {len(unwrapped)} chuỗi tiếng Việt chưa bọc _() – xem --check')
    return 0


if __name__ == '__main__':
    sys.exit(main())
