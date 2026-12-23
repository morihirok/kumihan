import tempfile
import unittest
from pathlib import Path

import pymupdf as pdf

from migration import cases
from migration_audit import audit


def columns(path, *, reverse=False, price="12", offset=0, duplicate=False):
    with pdf.open() as doc:
        page = doc.new_page()
        items = [(10, "Item"), (200 + offset, price)]
        for x, value in (reversed(items) if reverse else items):
            rect = pdf.Rect(x, 10, x + 80, 35)
            page.draw_rect(rect, color=None, fill=(0.9, 0.9, 0.9))
            page.insert_text((x + 3, 25), value)
            if duplicate:
                page.insert_text((x + 4, 25), value)
        doc.save(path)
    return path


class MigrationTest(unittest.TestCase):
    def test_all_layouts_have_both_languages_and_papers(self):
        names = {name for name, _ in cases()}
        self.assertEqual(names, {f"{paper}-{lang}-{kind}"
                                 for paper in ["a4", "roll"] for lang in ["ja", "en"]
                                 for kind in ["rule", "list", "single", "wrap", "auto", "date"]})

    def test_ignore_paint_order_but_not_wrong_amount_or_displacement(self):
        with tempfile.TemporaryDirectory() as work:
            root = Path(work)
            ref = columns(root / "ref.pdf")
            result = audit("test-wrap", ref, columns(root / "reverse.pdf", reverse=True))
            self.assertTrue(result["passed"])
            self.assertEqual(result["identified_chars"], 6)
            with self.assertRaisesRegex(ValueError, "region text"):
                audit("test-wrap", ref, columns(root / "changed.pdf", price="13"))
            with self.assertRaisesRegex(ValueError, "right column"):
                audit("test-wrap", ref, columns(root / "moved.pdf", offset=4))
            with self.assertRaisesRegex(ValueError, "overlapping"):
                audit("test-wrap", ref, columns(root / "duplicate.pdf", duplicate=True))
