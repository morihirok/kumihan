import unittest

from audit import assess, table_boundaries
from cases import table
from suite import verdict


def document(*pages):
    return len(pages), [(ch, i, 0, 0) for i, page in enumerate(pages) for ch in page]


class AuditTest(unittest.TestCase):
    def test_footer_copies_are_verified_and_measured(self):
        html = ("<table><thead><tr><th>H</th></tr></thead><tbody><tr><td>A</td></tr>"
                "<tr><td>B</td></tr></tbody><tfoot><tr><td>F</td></tr></tfoot></table>")
        ref = document("HAF", "HBF")
        out = document("HAF", "HBF")
        out[1][2] = ("F", 0, 9, 0)
        result = assess(html, ref, out)
        self.assertTrue(result["complete"])
        self.assertEqual(result["compared_chars"], 6)
        self.assertEqual(result["p95_pt"], 9)
        self.assertEqual(result["wrap_delta"], 0)
        for first in ("HA", "HAFF", "HAX", "HFA"):
            self.assertFalse(assess(html, ref, document(first, "HBF"))["complete"])

    def test_cell_boundaries_are_not_wraps_but_intra_cell_breaks_are(self):
        html = "<table><tr><td>AB</td><td>CD</td></tr></table>"
        ref = document("ABCD")
        out = document("ABCD")
        out[1][2:] = [(ch, 0, 50, 3) for ch in "CD"]
        self.assertEqual(assess(html, ref, out)["wrap_delta"], 0)
        out[1][-1] = ("D", 0, 50, 15)
        self.assertIsNone(assess(html, ref, out)["wrap_delta"])
        ref[1][1] = ("B", 0, 0, 15)
        self.assertIsNone(assess(html, ref, out)["wrap_delta"])

    def test_gate_includes_thresholds_and_keeps_unknown_results_open(self):
        self.assertEqual(verdict(5, 5, maximum=True), "PASS")
        self.assertEqual(verdict(5.01, 5, maximum=True), "FAIL")
        self.assertEqual(verdict(0.98, 0.98), "PASS")
        self.assertEqual(verdict(0.98, 0.98, unresolved=True), "REVIEW")
        self.assertEqual(verdict(None, 5, maximum=True), "UNMEASURED")

    def setUp(self):
        self.html = table(6)
        self.header = "項目合計"
        self.rows = [f"商品{i}{120 * i}" for i in range(1, 7)]

    def pages(self, *ends):
        return document(*(self.header + "".join(self.rows[start:end])
                          for start, end in zip((0, *ends), (*ends, 6))))

    def test_each_boundary_is_checked_not_just_the_first(self):
        ref = self.pages(1, 3)
        self.assertEqual(assess(self.html, ref, self.pages(2, 4))["row_deltas"], [1, 1])
        self.assertEqual(assess(self.html, ref, self.pages(2, 5))["row_deltas"], [1, 2])

    def test_after_table_page_is_body_not_a_header_copy(self):
        html = self.html + "<p>合計123</p>"
        page = self.header + "".join(self.rows)
        ref = document(page, "合計123")
        result = assess(html, ref, ref)
        self.assertEqual(result["row_deltas"], [])
        self.assertTrue(result["complete"])
        self.assertEqual(result["wrap_delta"], 0)
        for bad in ["合計12", "合計123合計123", self.header + "合計123"]:
            self.assertIsNone(table_boundaries(html, document(page, bad)))
        self.assertFalse(assess(html, ref, document(page + "合計", "123"))["complete"])

    def test_verified_headers_keep_same_page_coordinates_without_hiding_page_moves(self):
        ref = self.pages(2)
        result = assess(self.html, ref, self.pages(3))
        self.assertEqual(result["compared_chars"], len(ref[1]) - len(self.rows[2]))
        self.assertEqual(result["p95_pt"], 0)
        self.assertFalse(result["complete"])
        self.assertTrue(assess(self.html, ref, ref)["complete"])

    def test_incomplete_or_reordered_text_cannot_pass_position_checks(self):
        ref = self.pages(2)
        for out in [self.pages(3, 4), document("bad"), (0, [])]:
            result = assess(self.html, ref, out)
            self.assertFalse(result["complete"])
            self.assertIsNone(result["p95_pt"])

    def test_malformed_output_is_not_a_tolerated_offset(self):
        page = self.header + "".join(self.rows)
        for bad in [page + self.rows[-1], page[:-1], page.replace("120", "121"),
                    page.replace(self.header, ""), page.replace(self.rows[0], "")]:
            self.assertIsNone(table_boundaries(self.html, document(bad)))
        self.assertIsNone(table_boundaries(self.html, document(self.header, page)))

    def test_line_break_offsets_preserve_explicit_breaks(self):
        ref = document("abcd")
        ref[1][2:] = [(ch, 0, 0, 12) for ch in "cd"]
        shifted = document("abcd")
        shifted[1][-1] = ("d", 0, 0, 12)
        self.assertEqual(assess("<p>abcd</p>", ref, shifted)["wrap_delta"], 1)
        self.assertFalse(assess("<p>ab<br>cd</p>", ref, shifted)["explicit_match"])
        self.assertIsNone(assess("<p>abcd</p>", ref, document("ab"))["wrap_delta"])


if __name__ == "__main__":
    unittest.main()
