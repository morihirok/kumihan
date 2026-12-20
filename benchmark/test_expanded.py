import unittest

from cases import cases
from expanded import expanded_cases
from suite import category_counts


class ExpandedTest(unittest.TestCase):
    def test_failures_are_separate_from_partial_measurements(self):
        rows = {"a-1": {"error": "unsupported"}, "a-2": {"page_match": False},
                "b-1": {"page_match": True}}
        audits = {"a-2": {"complete": False, "p95_pt": 6},
                  "b-1": {"complete": True, "p95_pt": 5}}
        self.assertEqual(list(category_counts(rows, audits, 5)),
                         [("a", 2, 1, 1, 1, 1), ("b", 1, 0, 0, 0, 0)])

    def test_inventory_is_stable_and_disjoint(self):
        extra = expanded_cases()
        self.assertEqual(extra, expanded_cases())
        self.assertEqual(180, len(extra))
        self.assertEqual(20, sum(k.startswith("reports-") for k in extra))
        self.assertTrue(extra.keys().isdisjoint(cases()))
        self.assertEqual(240, len(set(extra.values()) | set(cases().values())))
        for key, fragment in extra.items():
            self.assertRegex(key, r"^[a-z]+-[a-z0-9-]+$")
            self.assertNotIn("://", fragment)
