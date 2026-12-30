"""Check the published Windows app's own version resource without running it."""
from mmap import ACCESS_READ, mmap
from pathlib import Path
import re
from struct import error as StructError, unpack_from


def _require(ok, what):
    if not ok:
        raise ValueError("Gói Windows không hợp lệ: " + what)


def _version_resource(pe):
    # A .NET single-file app also contains version records for bundled DLLs.
    # Follow the outer PE32+ resource directory instead of searching the file.
    header, = unpack_from("<I", pe, 60)
    _require(pe[:2] == b"MZ" and header >= 64 and pe[header:header+4] == b"PE\0\0", "PE")
    machine, count, size, flags = unpack_from("<HH12xHH", pe, header + 4)
    _require(machine == 0x8664 and flags & 0x2002 == 2, "cần ứng dụng x64")
    opt = header + 24
    magic, directories, rva, span = unpack_from("<H106xI16xII", pe, opt)
    _require(magic == 0x20B and size >= 136 and directories >= 3 and rva, "PE32+")
    base = None
    for i in range(count):
        va, raw, offset = unpack_from("<III", pe, opt + size + i*40 + 12)
        _require(not raw or offset + raw <= len(pe), "thiếu dữ liệu phân đoạn")
        if va <= rva and rva + span <= va + raw:
            _require(base is None, "phân đoạn tài nguyên trùng")
            base = offset + rva - va
    _require(base is not None, "không có tài nguyên")

    def entry(pos, key=None):
        _require(pos + 16 <= span, "thư mục tài nguyên")
        n = sum(unpack_from("<HH", pe, base + pos + 12))
        _require(pos + 16 + n*8 <= span, "bảng tài nguyên")
        items = (unpack_from("<II", pe, base + pos + 16 + i*8) for i in range(n))
        matches = [v for k, v in items if key is None or k == key]
        _require(len(matches) == 1, "cần một bản ghi phiên bản")
        return matches[0]

    # RT_VERSION -> resource name -> language -> IMAGE_RESOURCE_DATA_ENTRY.
    pos = 0
    for key in (16, None):
        child = entry(pos, key)
        _require(child & 0x80000000, "nhánh phiên bản")
        pos = child & 0x7FFFFFFF
    leaf = entry(pos)
    _require(leaf + 16 <= span and not leaf & 0x80000000, "vị trí phiên bản")
    address, length = unpack_from("<II", pe, base + leaf)
    start = address - rva
    _require(0 <= start and length <= 65535 and start + length <= span, "độ dài phiên bản")
    return pe[base+start:base+start+length]


def _check_metadata(data, expected):
    def align(n):
        return (n + 3) & ~3

    def blocks(pos, limit):
        while pos < limit:
            size, length, kind = unpack_from("<HHH", data, pos)
            end = pos + size
            key = pos + 6
            stop = key
            _require(end <= limit and kind in (0, 1), "khối phiên bản")
            while stop + 2 <= end and data[stop:stop+2] != b"\0\0":
                stop += 2
            value = align(stop + 2)
            after = value + length * (2 if kind else 1)
            _require(after <= end, "trường phiên bản")
            yield data[key:stop].decode("utf-16le"), data[value:after], align(after), end
            pos = align(end)

    roots = list(blocks(0, len(data)))
    _require(len(roots) == 1 and roots[0][0] == "VS_VERSION_INFO", "VS_VERSION_INFO")
    _, fixed, children, end = roots[0]
    major, minor, patch = map(int, expected.split("."))
    version = (major << 16 | minor, patch << 16)
    fields = unpack_from("<13I", fixed)
    _require(fields[0] == 0xFEEF04BD and fields[2:6] == version*2, "cần bản " + expected)
    strings = {}
    for key, _, table, stop in blocks(children, end):
        if key == "StringFileInfo":
            for _, _, first, last in blocks(table, stop):
                for name, raw, _, _ in blocks(first, last):
                    _require(name not in strings, "trường trùng " + name)
                    strings[name] = raw.decode("utf-16le").rstrip("\0")
    for name, wanted in {"ProductName": "Nghỉ Mắt", "OriginalFilename": "NghiMat.dll",
                         "InternalName": "NghiMat.dll", "Assembly Version": expected + ".0",
                         "ProductVersion": expected, "FileVersion": expected + ".0"}.items():
        _require(strings.get(name) == wanted, name + " phải là " + wanted)


def verify_release(exe: Path, expected: str):
    """Raise ValueError for a missing, malformed or mismatched Nghỉ Mắt x64 app."""
    _require(re.fullmatch(r"[0-9]{1,5}(?:\.[0-9]{1,5}){2}", expected)
             and all(int(n) <= 65535 for n in expected.split(".")), "số phiên bản")
    try:
        with exe.open("rb") as stream, mmap(stream.fileno(), 0, access=ACCESS_READ) as pe:
            _check_metadata(_version_resource(pe), expected)
    except (OSError, StructError, UnicodeError, OverflowError) as exc:
        raise ValueError("Không đọc được phiên bản ứng dụng Windows x64") from exc
