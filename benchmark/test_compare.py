import unittest
from suite import classify
from compare import compare, difference, pdf


class MetricsTest(unittest.TestCase):
    def test_matching_requires_order_and_page(self):
        chars = [("1", 0, 0, 0), ("2", 0, 10, 0)]
        reordered = compare((1, chars), (1, chars[::-1]))
        self.assertFalse(reordered["text_match"])
        self.assertIsNone(reordered["p95_pt"])
        split = compare((1, chars), (2, [chars[0], ("2", 1, 10, 0)]))
        self.assertFalse(split["breaks_match"])
        self.assertEqual(split["compared_chars"], 1)

    def test_counts_and_positions(self):
        source = (1, [("1", 0, 0, 0)])
        self.assertEqual(compare(source, (0, []))["missing"], 1)
        self.assertEqual(compare(source, (1, source[1] * 2))["extra"], 1)
        self.assertEqual(compare(source, (1, [("1", 0, 3, 4)]))["p95_pt"], 5)

    def test_diff_does_not_hide_a_regression_behind_a_better_position(self):
        source = (1, [("1", 0, 0, 0)])
        before = compare(source, (1, [("1", 0, 3, 4)]))
        after = compare(source, source)
        self.assertEqual(classify(before, after), "improved")
        self.assertEqual(classify(after, before), "regressed")
        self.assertEqual(classify(before, dict(after, page_match=False)), "review")

    def test_visual_difference(self):
        a = pdf.Pixmap(pdf.csGRAY, 2, 1, bytes([0, 255]), False)
        b = pdf.Pixmap(pdf.csGRAY, 2, 1, bytes([0, 0]), False)
        self.assertEqual(difference(a, b).samples, bytes([255, 0]))


if __name__ == "__main__":
    unittest.main()
