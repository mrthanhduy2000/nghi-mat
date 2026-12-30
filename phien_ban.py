"""Đánh số các đợt phát hành liên tiếp, tách khỏi mã tương thích của ứng dụng."""
from pathlib import Path
from html import escape
import argparse
import json
import re

BASE = Path(__file__).resolve().parent


def label(number):
    if type(number) is not int or number < 1:
        raise ValueError("Thứ tự phát hành bắt đầu từ 1")
    major, minor = divmod(number, 10)
    return f"{major}.{minor}"


def releases(path=BASE / "Shared/releases.json"):
    rows = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(rows, list) or not rows:
        raise ValueError("Thiếu lịch sử phiên bản")
    previous = ()
    result = []
    for index, row in enumerate(rows, 1):
        if not isinstance(row, dict) or not all(
            isinstance(row.get(key), str) and row[key].strip()
            for key in ("build", "title", "detail", "source")
        ):
            raise ValueError(f"Thiếu thông tin tại mốc {index}")
        if not re.fullmatch(r"(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)\.(?:0|[1-9][0-9]*)", row["build"]):
            raise ValueError("Mã cài đặt phải có ba thành phần số")
        build = tuple(map(int, row["build"].split(".")))
        if build <= previous:
            raise ValueError("Mã cài đặt bị trùng hoặc sai thứ tự")
        previous = build
        result.append(dict(row, version=label(index)))
    return result


def verify_project(root=BASE):
    items = releases(root / "Shared/releases.json")
    build, public = items[-1]["build"], items[-1]["version"]
    checks = {
        "NghiMat-Mac-LuuChayNgay.sh": [f"\nversion={build}\n"],
        "Cap-nhat-Nghi-Mat.command": [f"Nghỉ Mắt {public} (mã {build})"],
        "Mac/build.sh": [f"<key>CFBundleShortVersionString</key><string>{build}</string>",
                         f"<key>NghiMatRelease</key><string>{public}</string>"],
        "Mac/test-install.sh": [f"== {build} ]]", "'^" + build.replace(".", "[.]") + " '"],
        "Windows/src/NghiMat.csproj": [f"<Version>{build}</Version>"],
        "Windows/src/Desktop.cs": [f"Nghỉ Mắt {build} ·"],
        "HUONG-DAN-MAC.md": [f"Nghỉ Mắt {public} · Mac", f"mã {build}"],
        "Windows/README.md": [f"Nghỉ Mắt {public} · Windows", f"mã {build}"],
        "Windows/Huong-dan.html": [f"Nghỉ Mắt {public} ·", f"mã {build}"],
    }
    for name, needles in checks.items():
        source = (root / name).read_text(encoding="utf-8")
        if not all(fragment in source for fragment in needles):
            raise ValueError(f"{name} chưa khớp bản {public} (mã {build})")
    return items


def history_html(items):
    template = (BASE / "Shared/releases.html").read_text(encoding="utf-8")
    current = items[-1]
    cards = []
    for row in reversed(items):
        version = row["version"]
        slug = "v" + version.replace(".", "-")
        kind = ' class="current"' if row == current else ""
        cards.append(
            f'<article id="{slug}"{kind}><div><a href="#{slug}">{version}</a>'
            f'<small>Mã {row["build"]}</small></div><div>'
            f'<h2>{escape(row["title"])}</h2><p>{escape(row["detail"])}</p>'
            f'<small>{escape(row["source"])}</small></div></article>'
        )
    return (template.replace("@VERSION@", current["version"])
            .replace("@BUILD@", current["build"]).replace("@CARDS@", "\n".join(cards)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--next", action="store_true", help="Xem số kế tiếp, không sửa tệp")
    parser.add_argument("--check", action="store_true", help="Đối chiếu bộ cài, Mac và Windows")
    args = parser.parse_args()
    rows = verify_project() if args.check else releases()
    if args.next:
        print(label(len(rows)+1))
    else:
        for item in rows:
            print(item["version"], "·", item["build"], "·", item["title"])
