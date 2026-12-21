import json
import unittest
from unittest.mock import patch
from tempfile import TemporaryDirectory
from pathlib import Path
from contextlib import redirect_stdout
from io import StringIO

import beu_notices as service
from notice_sources import URLS, parse_public, update, date_of


class Listings(unittest.TestCase):
    def rows(self, source, html):
        return parse_public(source, URLS[source][0], html.encode())

    def test_gate_same_link_distinct_notices(self):
        rows = self.rows("gate", "<table>" + "".join(
            f"<tr><td>{i}<sup>th</sup> December 2026</td><td>Activity {i}</td></tr>"
            for i in range(1, 8)) + "</table>")
        feed, alerts = update({}, rows, "2026-12-20")
        self.assertFalse(alerts)
        self.assertEqual([i["title"] for i in feed["items"]], [f"Activity {i}" for i in range(7, 2, -1)])
        self.assertEqual(update(feed, rows, "2026-12-21"), (feed, []))

    def test_sbte_public_letters(self):
        row = dict(date="07-11-2026", id=1, title="Letter", description="Exam",
                   attachment="/uploads/Test file.pdf")
        parsed = self.rows("sbte", json.dumps({"body": [row]}))[0]
        self.assertEqual(parsed["date"], "2026-11-07")
        self.assertTrue(parsed["url"].endswith("Test%20file.pdf"))
        self.assertEqual(date_of("2026-07-09T18:30:00.000Z"), "2026-07-10")
        row["attachment"] = "https://example.com/uploads/test.pdf"
        with self.assertRaises(ValueError):
            self.rows("sbte", json.dumps({"body": [row]}))

    def test_public_recruitment_sources(self):
        data = {
            "isro": '<span class="post">Engineer</span><span class="opendate">Jan 2, 2026</span>'
                    '<span class="Details"><a href="job.html">More</a></span>',
            "drdo": '<div id="offcanvas157"><table><tr><td>Exam published - 15 Dec, 2026</td></tr></table></div>',
            "bhel": '<table><tr><td><a href="file.pdf">Recruitment of trainees</a></td></tr></table>',
            "barc": '<table><tr><td>A</td><td>Training</td><td>12-Jan-2027</td>'
                    '<td><a href="a.pdf">Apply</a></td></tr></table>',
        }
        for key, raw in data.items():
            with self.subTest(key):
                row = self.rows(key, raw)[0]
                self.assertTrue(row["id"].startswith(key + "-"))
                if key == "barc":
                    self.assertEqual(row["deadline"], "2027-01-12")
                    self.assertEqual(row["kind"], "First seen")

    def test_scholarship_first_seen_is_stable(self):
        rows = self.rows("scholarships", "".join(
            f"<li><span><p>Student scholarship application notice {i}</p></span></li>" for i in range(8)))
        feed, _ = update({}, rows, "2026-12-19")
        self.assertEqual(update(feed, rows, "2026-12-20"), (feed, []))
        revised, changes = update(feed, [dict(rows[0], revision="new"), *rows[1:]], "2026-12-21")
        self.assertEqual(len(changes), 1)
        self.assertTrue(changes[0]["revised"])
        self.assertEqual(revised["version"], 2)

    def test_failed_sources_preserve_cache_and_skip_push(self):
        with TemporaryDirectory() as tmp:
            path = Path(tmp) / "feed.json"
            feed = {"items": [{"id":"board-1", "version":1}], "version":1,
                    "sources":{"gate":{"items":[{"id":"gate-1"}],"version":1}}}
            path.write_text(json.dumps(feed))
            with patch.object(service, "FILE", path), patch.object(service, "crawl_allowed", return_value=True), \
                    patch.object(service, "fetch", side_effect=TimeoutError), \
                    patch.object(service, "check_extended", return_value=([], 1)), \
                    patch.dict(service.os.environ, {"EXTENDED":"true","RUNNER_TEMP":tmp}):
                with redirect_stdout(StringIO()):
                    service.refresh()
                output = json.loads(path.read_text())
                self.assertEqual(output["sources"], feed["sources"])
                self.assertFalse(output["health"]["gate"]["ok"])
                self.assertEqual(json.loads((Path(tmp)/"notice-alerts.json").read_text()), {})
