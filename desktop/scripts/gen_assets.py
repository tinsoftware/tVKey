#!/usr/bin/env python3
"""tVKey – sinh tài nguyên nhúng vào exe: biểu tượng Lucide (PNG nhiều cỡ, nhiều màu), logo, icon khay V / E, phông.
Cách chạy: scripts/build-assets.sh (cần python3 + cairosvg + pillow, npm)."""
import io, os, re, struct, sys
import cairosvg
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, 'assets')
OUT = os.path.join(ASSETS, 'gen')
LUCIDE = sys.argv[1]
os.makedirs(OUT, exist_ok=True)

COLORS = {'W': '#FFFFFF', 'D': '#334155', 'M': '#64748B', 'B': '#2563EB'}
SIZES = [16, 20, 24, 32, 40]
ICONS = {
    'W': 'languages check power',
    'D': 'folder-open copy clipboard-paste external-link',
    'M': 'chevron-down chevron-up minus plus keyboard zap languages brush-cleaning map-pin info',
    'B': 'check keyboard zap languages brush-cleaning map-pin info',
}
entries = []

for ckey, names in ICONS.items():
    for n in names.split():
        for s in SIZES:
            svg = open(os.path.join(LUCIDE, n + '.svg'), encoding='utf-8').read()
            svg = svg.replace('stroke="currentColor"', 'stroke="%s"' % COLORS[ckey])
            if s <= 16:
                svg = re.sub(r'stroke-width="[\d.]+"', 'stroke-width="2.25"', svg)
            res = 'I_%s_%s_%d' % (n.upper().replace('-', '_'), ckey, s)
            fn = os.path.join(OUT, res.lower() + '.png')
            cairosvg.svg2png(bytestring=svg.encode(), write_to=fn, output_width=s, output_height=s)
            entries.append((fn, res))


def write_ico(path, svg, sizes):
    """Cỡ nhỏ dạng BMP 32-bit (mọi bộ đọc đều hiểu), 256 dạng PNG."""
    frames = []
    for s in sizes:
        png = cairosvg.svg2png(bytestring=svg, output_width=s, output_height=s)
        if s >= 256:
            frames.append((s, png))
            continue
        px = Image.open(io.BytesIO(png)).convert('RGBA').load()
        xor = bytearray()
        for y in range(s - 1, -1, -1):
            for x in range(s):
                r, g, b, a = px[x, y]
                xor += bytes((b, g, r, a))
        andm = bytes(((s + 31) // 32) * 4 * s)
        frames.append((s, struct.pack('<IiiHHIIiiII', 40, s, s * 2, 1, 32, 0, len(xor) + len(andm), 0, 0, 0, 0) + bytes(xor) + andm))
    out, body, off = struct.pack('<HHH', 0, 1, len(frames)), b'', 6 + 16 * len(frames)
    for s, data in frames:
        out += struct.pack('<BBBBHHII', s % 256, s % 256, 0, 0, 1, 32, len(data), off)
        off += len(data)
        body += data
    open(path, 'wb').write(out + body)


logo = open(os.path.join(ASSETS, 'brand', 'tvkey-logo.svg'), 'rb').read()
fn = os.path.join(OUT, 'logo_64.png')
cairosvg.svg2png(bytestring=logo, write_to=fn, output_width=64, output_height=64)
entries.append((fn, 'TVK_LOGO_64'))
write_ico(os.path.join(ROOT, 'tvkey.ico'), logo, [16, 20, 24, 32, 40, 48, 64, 128, 256])   # icon exe: Lazarus lấy cạnh tvkey.lpi

# icon khay: V nền đỏ = đang gõ tiếng Việt, E nền xanh đậm = đang tắt
TRAY = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32"><rect width="32" height="32" rx="7" fill="%s"/><path d="%s" fill="none" stroke="#fff" stroke-width="4.6" stroke-linejoin="round" stroke-linecap="round"/></svg>'
for name, bg, d in (('ICO_V', '#DC2626', 'M8.5 8.5L16 23.5L23.5 8.5'), ('ICO_E', '#334155', 'M22 8.5H10.5V23.5H22M10.5 16H20')):
    fn = os.path.join(OUT, name.lower() + '.ico')
    write_ico(fn, (TRAY % (bg, d)).encode(), [16, 20, 24, 32, 48])
    entries.append((fn, name))

for f, r in (('Exo2-Regular.ttf', 'FONT_EXO2_R'), ('Exo2-Bold.ttf', 'FONT_EXO2_B'),
             ('ChakraPetch-SemiBold.ttf', 'FONT_CHAKRA_SB'), ('ChakraPetch-Bold.ttf', 'FONT_CHAKRA_B')):
    entries.append((os.path.join(ASSETS, 'fonts', f), r))

with open(os.path.join(OUT, 'reslist.txt'), 'w') as fh:
    fh.writelines('%s=%s\n' % e for e in entries)
print(len(entries), 'tài nguyên')
