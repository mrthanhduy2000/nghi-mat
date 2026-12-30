"""Regression coverage for release numbers, history and Windows package selection."""
import json
import tempfile
import unittest
from pathlib import Path

from phien_ban import history_html, label, releases, verify_project
from Windows.verify_release import verify_release


class Releases(unittest.TestCase):
    def test_first_cycle(self):
        self.assertEqual([label(n) for n in range(1, 11)],
                         ["0.1", "0.2", "0.3", "0.4", "0.5", "0.6", "0.7", "0.8", "0.9", "1.0"])

    def test_following_cycles(self):
        for major in range(1, 101):
            self.assertEqual(label(10*major+1), f"{major}.1")
            self.assertEqual(label(10*major+9), f"{major}.9")
            self.assertEqual(label(10*major+10), f"{major+1}.0")

    def test_invalid_numbers(self):
        for number in [0, -1, True, "9", 1.1]:
            with self.assertRaises(ValueError):
                label(number)

    def test_original_milestones(self):
        items = verify_project()
        self.assertEqual([item["build"] for item in items[:10]],
                         "3.1.1 3.2.0 3.3.0 4.0.0 4.1.0 4.1.1 5.0.0 5.0.1 5.0.2 6.0.0".split())

    def test_bad_manifest(self):
        items = releases()
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "data.json"
            for bad in [[], [{}], [items[2], items[2]], list(reversed(items)), [dict(items[0], build="1.0")]]:
                path.write_text(json.dumps(bad))
                with self.assertRaises(ValueError):
                    releases(path)

    def test_page_has_all_milestones(self):
        items = releases()
        page = history_html(items)
        self.assertEqual(page.count("<article "), len(items))
        self.assertEqual(page.count('class="current"'), 1)
        self.assertNotIn("@VERSION@",page)
        self.assertNotIn("@BUILD@",page)
        self.assertNotIn("@CARDS@",page)
        self.assertLess(page.index("6.0.0"),page.index("3.1.1"))

    def test_history_escapes_titles(self):
        page = history_html([dict(releases()[0], title="<b>Example</b>")])
        self.assertIn("&lt;b&gt;Example&lt;/b&gt;", page)

    def test_history_links_stay_on_original_edition(self):
        import os
        import runpy
        publish = runpy.run_path(str(Path(__file__).with_name("Dong-goi.py")))["publish_history"]
        with tempfile.TemporaryDirectory() as root:
            dst, archived, src = (Path(root) / name for name in ["Lich-su.html", "old.html", "next.html"])
            dst.write_text("1.0")
            os.link(dst, archived)
            src.write_text("1.1")
            publish(src, dst)
            self.assertEqual(dst.read_text(), "1.1")
            self.assertEqual(archived.read_text(), "1.0")
            self.assertFalse(archived.samefile(dst))
            stamp = dst.stat().st_ino
            publish(src, dst)
            self.assertEqual(dst.stat().st_ino, stamp)

    def test_invalid_windows_bundles(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "NghiMat.exe"
            for data in [b"", b"MZ", b"MZ"+b"\0"*256, b"bad"]:
                path.write_bytes(data)
                with self.assertRaises(ValueError):
                    verify_release(path, "6.0.0")


if __name__ == "__main__":
    unittest.main()
