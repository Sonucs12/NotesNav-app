import unittest
from datetime import datetime
from beu_notices import crawl_allowed, merge, notice, parse


class NoticeTests(unittest.TestCase):
    def test_quiet_hours_in_india(self):
        for utc, allowed in [('02:29', False), ('02:30', True), ('17:29', True),
                             ('17:30', False), ('20:00', False), ('01:00', False)]:
            self.assertEqual(crawl_allowed(datetime.fromisoformat('2026-12-21T' + utc + '+00:00')), allowed)

    def test_first_run_is_silent_and_a_revision_preserves_history(self):
        a = notice("a", "Notice A", "a file.pdf", "2026-01-01", "1")
        b = notice("b", "Notice B", "b.pdf", "2026-01-02", "2")
        seed, changes = merge({}, [a, b], "today")
        self.assertEqual(changes, [])
        self.assertEqual(merge(seed, [b, a], "later"), (seed, []))
        a2 = notice("a", "Revised A", "a file.pdf", "2026-01-01", "3")
        new, changes = merge(seed, [a2], "tomorrow")
        self.assertEqual(new["version"], 2)
        self.assertEqual(len(new["items"]), 2)
        self.assertTrue(changes[0]["revised"])
        self.assertIn("a%20file.pdf", changes[0]["url"])
        self.assertEqual(merge(new, [a2], "later")[1], [])
        self.assertEqual(len(merge(new, [notice("c", "New", "c.pdf", "date", "4")], "next")[1]), 1)

    def test_homepage_duplicate_during_partial_outage(self):
        a = notice("board-1", "Notice", "a.pdf", "2026-01-01", "1")
        seed, _ = merge({}, [a], "today")
        mirror = dict(a, id="get-notice-1")
        self.assertEqual(merge(seed, [mirror], "later"), (seed, []))

    def test_html_links_and_validation(self):
        rows = parse("get-notice", {"data": [{"id": 1, "updatedAt": "2026-12-21",
            "notice": '<a href="test.pdf">Schedule &amp; dates</a>'}]})
        self.assertEqual(rows[0]["title"], "Schedule & dates")
        with self.assertRaises(ValueError):
            merge({}, [], "now")
        with self.assertRaises(ValueError):
            notice("x", "Title", "https://example.com/x.pdf", "date", "1")
