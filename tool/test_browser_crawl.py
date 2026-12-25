import datetime as dt
import json
import unittest
from weekly_browser_crawl import merge_index, due_sources, SOURCES
from classroom_browser_adapter import candidates, pdf_name
from sbte_browser_adapter import paper_rows, due_combo, combo_key, field_kind

class BrowserCrawlerTests(unittest.TestCase):
    def setUp(self):
        self.source={"url":"https://sbte.bihar.gov.in/question-answer-key","publisher":"SBTE Bihar"}
        self.selected={"year":"2026","branch":"Computer Science & Engineering","semester":"4th Semester"}
        self.url="https://sbte.bihar.gov.in/uploads/dbms.pdf"
        self.table={"headers":["Subject Name","Exam Year","Semester","Branch","Question Paper","Answer Key"],
                    "rows":[{"cells":["DBMS","2026","4","Computer Science & Engineering","PDF","PDF"],
                    "links":[{"column":4,"href":self.url,"label":"Download"},{"column":5,"href":"/uploads/answer.pdf","label":"Download"}]}]}

    def test_only_explicit_paper_with_correct_context(self):
        rows=paper_rows(self.source,[self.table],self.selected)
        self.assertEqual(list(rows),[self.url])
        self.assertIn("cse semester4 2026",rows[self.url]["tags"])
        self.table["rows"][0]["cells"][1]="2025"
        self.assertEqual(paper_rows(self.source,[self.table],self.selected),{})

    def test_reject_external_unknown_or_restricted_links(self):
        for url in ["https://example.org/uploads/paper.pdf","/login","/uploads/paper.pdf?token=x","/uploads/answer.html"]:
            self.table["rows"][0]["links"][0]["href"]=url
            self.assertEqual(paper_rows(self.source,[self.table],self.selected),{})
        self.assertEqual(field_kind("Search"),None)
        self.assertEqual(field_kind("Year and semester"),None)

    def test_existing_index_is_never_replaced_or_truncated(self):
        original={"version":1,"resources":[{"url":self.url,"title":"Existing title"},{"url":"https://example.org/other.pdf","title":"Other"}]}
        new={"url":"https://sbte.bihar.gov.in/uploads/new.pdf","title":"New"}
        encoded,count=merge_index(original,{self.url:{"url":self.url,"title":"Changed"},new["url"]:new})
        self.assertEqual(count,1)
        self.assertEqual(json.loads(encoded)["resources"][:2],original["resources"])
        self.assertEqual(merge_index(original,{new["url"]:new},max_items=2)[1],0)
        self.assertEqual(merge_index(original,{new["url"]:new},max_bytes=10)[1],0)
        self.assertEqual(merge_index(original,{})[1],0)
        with self.assertRaises(ValueError):
            merge_index({"version":1,"resources":[]},{new["url"]:new})

    def test_recent_and_old_combinations_are_rechecked_at_different_intervals(self):
        now=dt.datetime(2026,12,20,tzinfo=dt.timezone.utc).timestamp()
        old={**self.selected,"year":"2023"}
        history={combo_key(self.selected):now-8*86400,combo_key(old):now-8*86400}
        self.assertTrue(due_combo(history,self.selected,now))
        self.assertFalse(due_combo(history,old,now))
        self.assertTrue(due_combo(history,old,now+25*86400))

    def test_classroom_subject_links_are_bounded_and_public(self):
        source = {"url":"https://classroom.abhishekinfo.com/#subject",
                  "publisher":"AbhishekInfo Classroom"}
        rows, routes = candidates(source, source["url"], [
            {"href":"/notes/os.pdf","label":"Operating System Unit 1"},
            {"href":"/notes/paid.pdf","label":"Premium PDF"},
            {"href":"https://example.org/notes/a.pdf","label":"PDF"},
            {"href":"/notes/a.pdf?token=secret","label":"PDF"},
            {"href":"#subject/os","label":"Operating System"},
            {"href":"#home","label":"Home"},
        ])
        self.assertEqual(list(rows), ["https://classroom.abhishekinfo.com/notes/os.pdf"])
        self.assertEqual(rows[next(iter(rows))]["sourceUrl"], source["url"])
        self.assertEqual(routes, ["https://classroom.abhishekinfo.com/#subject/os"])

    def test_classroom_page_offsets_deduplicate_subject_pdf(self):
        source = {"url":"https://classroom.abhishekinfo.com/#subject",
                  "publisher":"AbhishekInfo Classroom"}
        rows, _ = candidates(source, source["url"], [
            {"href":"/notes/Artificial_Intelligence_Notes.pdf#page=2","label":"Notes · p.2"},
            {"href":"/notes/Artificial_Intelligence_Notes.pdf#page=9","label":"Notes · p.9"},
            {"href":"https://youtube.com/watch?v=a","label":"Find Lectures"},
        ], "Artificial Intelligence")
        self.assertEqual(len(rows), 1)
        self.assertEqual(next(iter(rows.values()))["title"], "Artificial Intelligence Notes")
        self.assertEqual(pdf_name("https://classroom.abhishekinfo.com/download", "Notes · p.2",
                                  "Artificial Neural Networks"), "Artificial Neural Networks Notes")

    def test_classroom_ai_open_notes_download_and_course_tags(self):
        source = {"url":"https://classroom.abhishekinfo.com/#subject",
                  "publisher":"AbhishekInfo Classroom"}
        page = "https://classroom.abhishekinfo.com/#subject-ai"
        rows, _ = candidates(source, page, [
            {"href":"/notes/Artificial_Intelligence_Notes.pdf","label":"Open Notes"},
            {"href":"/notes/Artificial_Intelligence_Notes.pdf#page=2","label":"Notes · p.2"},
        ], "Artificial Intelligence")
        self.assertEqual(len(rows), 1)
        row = next(iter(rows.values()))
        self.assertEqual(row["title"], "Artificial Intelligence Notes")
        self.assertEqual(row["sourceUrl"], page)
        self.assertTrue({"beu","cse","aiml","semester5"}.issubset(row["tags"].split()))
        self.assertFalse(row["official"])

    def test_classroom_is_monthly_and_selection_isolated(self):
        now = dt.datetime(2026, 12, 25, tzinfo=dt.timezone.utc).timestamp()
        prior = dt.datetime(2026, 12, 1, tzinfo=dt.timezone.utc).timestamp()
        state = {"sources": {source["url"]: {"lastAttempt": prior} for source in SOURCES}}
        shared = {"hosts": {}}
        self.assertEqual(due_sources(state, shared, now), [SOURCES[0]])
        self.assertEqual(due_sources(state, shared, now, "classroom"), [])
        january = dt.datetime(2027, 1, 25, tzinfo=dt.timezone.utc).timestamp()
        self.assertEqual(due_sources(state, shared, january, "classroom"), [SOURCES[1]])
        self.assertEqual(due_sources(state, shared, january, "sbte"), [SOURCES[0]])

    def test_browser_preflight_skips_recent_and_blocked_sources(self):
        now = 1800000000
        state = {"sources": {SOURCES[0]["url"]: {"lastAttempt":now-86400}}}
        shared = {"hosts": {"classroom.abhishekinfo.com": {"until":now+86400}}}
        self.assertEqual(due_sources(state, shared, now), [])
        self.assertEqual(due_sources(state, {"hosts":{}}, now), [SOURCES[1]])
        self.assertEqual(due_sources({"sources":{}}, {"hosts":{}}, now), SOURCES)
