import unittest

from audit import assess, table_boundaries
from cases import table


def document(*pages):
    return len(pages), [(ch, i, 0, 0) for i, page in enumerate(pages) for ch in page]


class AuditTest(unittest.TestCase):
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
