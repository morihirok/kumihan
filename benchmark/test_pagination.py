import unittest
from pagination import pagination_cases


class PaginationTest(unittest.TestCase):
    def test_missing_pdf_is_unmeasured(self):
        from pagination_audit import assess_fragments
        result = assess_fragments("<table/>", "no-such-ref.pdf", "no-such-output.pdf", {})
        self.assertFalse(result["complete"])
        self.assertIsNone(result["wrap_delta"])
        self.assertIsNone(result["edge_p95_pt"])
        self.assertIn("fragment_error", result)

    def test_reference_attribution_does_not_relax_output_containment(self):
        from pagination_audit import pdf, reference_owner
        from table_quality import owner
        cells = {1: pdf.Rect(0, 0, 20, 20)}
        glyph = pdf.Rect(1, 13, 10, 24)
        self.assertEqual(reference_owner(cells, glyph, (1, 22)), 1)
        with self.assertRaises(ValueError):
            owner(cells, glyph)
        cells[2] = pdf.Rect(0, 20, 20, 40)
        with self.assertRaises(ValueError):
            reference_owner(cells, glyph, (1, 22))

    def test_inventory(self):
        cases = pagination_cases()
        self.assertEqual(len(cases), 100)
        self.assertEqual(len(set(cases.values())), 100)
        for html in cases.values():
            self.assertLessEqual(html.count("background:#dc"), 255)
            self.assertNotIn("://", html)

    def test_split_cells_and_repeated_headers_have_distinct_ownership(self):
        from pagination_audit import verify_source
        html = '<table><thead><tr><th>H</th></tr></thead><tbody><tr><td>AB</td></tr></tbody></table>'
        contents = {(0, 1): "H", (0, 2): "A", (1, 1): "H", (1, 2): "B"}
        verify_source(html, contents, 2)
        for bad in ({(1, 1): ""}, {(1, 2): "AB"}, {(0, 2): "B", (1, 2): "A"}):
            with self.assertRaises(ValueError):
                verify_source(html, contents | bad, 2)

    def test_an_image_must_not_move_to_another_page_or_be_cut(self):
        from pagination_audit import verify_images
        ref = {(0, 2): [(10, 10, 30, 20)]}
        verify_images(ref, {(0, 2): [(11, 11, 31, 21)]})
        for bad in ({}, {(1, 2): [(10, 10, 30, 20)]}, {(0, 2): [(10, 10, 30, 15)]}):
            with self.assertRaises(ValueError):
                verify_images(ref, bad)
