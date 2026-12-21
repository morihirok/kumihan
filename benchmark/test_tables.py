import unittest
import pymupdf as pdf

from cases import cases
from expanded import expanded_cases
from tables import table_cases, compare_edges
from table_quality import check_page, check_safety, overlaps, owner


class TableTest(unittest.TestCase):
    def test_crossing_a_cell_boundary_is_not_a_valid_assignment(self):
        cells = {1: pdf.Rect(0, 0, 10, 20), 2: pdf.Rect(10, 0, 20, 20)}
        self.assertEqual(owner(cells, pdf.Rect(2, 1, 9, 8)), 1)
        with self.assertRaises(ValueError):
            owner(cells, pdf.Rect(9, 1, 12, 8))
        self.assertFalse(overlaps(cells.values()))
        self.assertTrue(overlaps([*cells.values(), pdf.Rect(9, 0, 12, 8)]))

    def test_interior_rule_and_missing_text_fail(self):
        cells = {1: pdf.Rect(0, 0, 100, 30)}
        with pdf.open() as document:
            page = document.new_page()
            with self.assertRaisesRegex(ValueError, "wrong text"):
                check_page(page, cells, {1: "A"})
            page.draw_rect(pdf.Rect(40, 0, 41, 30), color=None, fill=(0, 0, 0))
            with self.assertRaisesRegex(ValueError, "inside a cell"):
                check_page(page, cells, {1: ""})

    def test_safety_wrap_cannot_move_an_adjacent_column(self):
        expected = {(0, 1): [(0, 0, 10, 20)], (0, 2): [(10, 0, 25, 20)]}
        boxes = {(0, 1): [(0, 0, 10, 34)], (0, 2): [(10, 0, 25, 34)]}
        ref = (1, [("A", 0, 1, 9), ("B", 0, 11, 9), ("C", 0, 12, 9)])
        out = (1, [("A", 0, 1, 9), ("B", 0, 1, 23), ("C", 0, 12, 9)])
        check_safety(ref, out, boxes, expected)
        out[1][-1] = ("C", 0, 12, 23)
        with self.assertRaisesRegex(ValueError, "unrelated text"):
            check_safety(ref, out, boxes, expected)

    def test_new_inventory(self):
        tables = table_cases()
        self.assertEqual(tables, table_cases())
        self.assertEqual(100, len(tables))
        self.assertEqual(100, len(set(tables.values())))
        self.assertTrue(tables.keys().isdisjoint(cases() | expanded_cases()))
        for html in tables.values():
            self.assertEqual(1, html.count("<table"))
            self.assertNotIn("://", html)

    def test_missing_or_ambiguous_cells_cannot_pass(self):
        box = (0, 0, 10, 20)
        ref = {(0, 1): [box]}
        for out in ({}, {(1, 1): [box]}, {(0, 1): [box, box]}, {(0, 2): [box]}):
            self.assertIsNone(compare_edges(ref, out))
        self.assertIsNone(compare_edges({}, {}))

    def test_worst_edge_of_each_cell(self):
        ref = {(0, 1): [(0, 0, 10, 20)]}
        out = {(0, 1): [(1, 2, 10, 16)]}
        self.assertEqual(4, compare_edges(ref, out))
