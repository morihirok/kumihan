import unittest

from cases import cases
from expanded import expanded_cases
from tables import table_cases, compare_edges


class TableTest(unittest.TestCase):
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
