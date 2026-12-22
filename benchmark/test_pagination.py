import unittest
from pagination import pagination_cases


class PaginationTest(unittest.TestCase):
    def test_inventory(self):
        cases = pagination_cases()
        self.assertEqual(len(cases), 100)
        self.assertEqual(len(set(cases.values())), 100)
        for html in cases.values():
            self.assertLessEqual(html.count("background:#dc"), 255)
            self.assertNotIn("://", html)
