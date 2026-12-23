#!/usr/bin/env python3
"""tVKey – ghi file tài nguyên Windows (.res, định dạng 32-bit) từ danh sách "đường_dẫn=TÊN" (assets/gen/reslist.txt).
Thay cho lazres khi máy không có Lazarus (VD job dựng tài nguyên trên CI). Mọi mục là RT_RCDATA (10) – tvk_assets đọc
bằng FindResource(HInstance, TÊN, RT_RCDATA). FPC nhúng .res này vào exe trên mọi hệ điều hành ({$R assets/tvk_assets.res}).
Dùng: python3 scripts/make_res.py assets/gen/reslist.txt assets/tvk_assets.res"""
import struct
import sys

RT_RCDATA = 10


def pad4(b):
    return b + b'\0' * ((4 - len(b) % 4) % 4)


def entry(name, data, type_id=RT_RCDATA):
    # TYPE dạng số (0xFFFF + id), NAME dạng chuỗi UTF-16 viết hoa kết thúc bằng 0
    typ = struct.pack('<HH', 0xFFFF, type_id)
    nam = (name.upper() + '\0').encode('utf-16-le')
    head_tail = struct.pack('<IHHII', 0, 0x1010, 0, 0, 0)   # như lazres – DataVersion, MemoryFlags, LanguageId, Version, Characteristics
    names = pad4(typ + nam)
    header_size = 8 + len(names) + len(head_tail)
    head = struct.pack('<II', len(data), header_size) + names + head_tail
    return pad4(head + data)


def main():
    src, dst = sys.argv[1], sys.argv[2]
    # mục đầu rỗng đánh dấu file .res 32-bit
    out = bytearray(struct.pack('<IIHHHHIHHII', 0, 32, 0xFFFF, 0, 0xFFFF, 0, 0, 0, 0, 0, 0))
    n = 0
    seen = set()
    for line in open(src, encoding='utf-8'):
        line = line.strip()
        if not line or '=' not in line:
            continue
        path, name = line.rsplit('=', 1)
        if name.upper() in seen:
            continue
        seen.add(name.upper())
        out += entry(name, open(path, 'rb').read())
        n += 1
    open(dst, 'wb').write(bytes(out))
    print('%d tài nguyên → %s (%d KB)' % (n, dst, len(out) // 1024))


if __name__ == '__main__':
    main()
