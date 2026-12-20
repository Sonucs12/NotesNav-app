import time
import unittest
from crawl_education_search import Links, allowed, canonical, crawl, title_for, study_resource, resource

class CrawlerTest(unittest.TestCase):
    def test_pyqdeck_public_links_and_pdf_verification(self):
        import json
        import pathlib
        sources = json.loads(pathlib.Path(__file__).with_name("education_search_sources.json").read_text(encoding="utf-8"))
        source = next(s for s in sources if s.get("pyqDeck"))
        base = "https://www.pyqdeck.in"
        subject = "/sem5/sem5_artificial_intelligence"
        paper = subject + "/2025"
        pages = {
            "/subjects": f'<a href="{subject}">Artificial Intelligence</a><a href="/login">Login</a>',
            subject: f'<a href="{paper}">2025 28 questions</a><a href="{subject}?chapter=AI">Module</a>',
            paper: '<a href="/files/ai.pdf">PDF</a><a href="/download/invalid">Download</a>'
                   '<a href="https://other.org/paper.pdf">PDF</a><a href="/files/locked.pdf">PDF</a>',
        }

        class Fetch:
            deadline = time.monotonic() + 30
            def permitted(self, url):
                return not url.endswith("locked.pdf")
            def request(self, url, limit, extra_headers=None):
                assert url.startswith(base + "/")
                path = url[len(base):]
                if path in pages:
                    return pages[path].encode(), "text/html"
                assert extra_headers["Range"] == "bytes=0-7"
                if path == "/files/ai.pdf":
                    return b"%PDF-1.7", "application/pdf"
                assert path == "/download/invalid"
                return b"<html>", "text/html"

        found = crawl(source, Fetch(), {})
        self.assertEqual(set(found), {base + subject, base + paper, base + "/files/ai.pdf"})
        row = found[base + paper]
        self.assertEqual(row["format"], "page")
        self.assertIn("Artificial Intelligence", row["title"])
        self.assertIn("2025", row["title"])
        self.assertFalse(row["official"])
        self.assertIn("semester5", row["tags"])
        pdf = found[base + "/files/ai.pdf"]
        self.assertEqual(pdf["sourceUrl"], base + paper)
        self.assertEqual(pdf["format"], "pdf")
        self.assertIn("verifiedpdf", pdf["tags"])

    def test_latest_changes_preserve_removed_and_show_before_and_after(self):
        from index_report import make_report
        old = dict(url="https://example.edu/a", title="Old", format="page")
        removed = dict(old, url="https://example.edu/b", title="Gone")
        added = dict(old, url="https://example.edu/c", title="New")
        changed = dict(old, title="Fixed", checkedAt="today")
        report = make_report([old, removed], [changed, added], {}, {}, {}, 10, "scheduled", [])
        details = report["changes"]
        self.assertEqual(details["added"], [added])
        self.assertEqual(details["removed"], [removed])
        self.assertEqual(details["updated"][0]["diff"], {"title": ["Old", "Fixed"]})
        self.assertNotIn("changes", report["history"][0])
        repeat = make_report([changed, added], [changed, added], {}, {}, report, 11, "scheduled", [])
        self.assertEqual(repeat["changes"], {"added": [], "updated": [], "removed": []})

    def test_approved_drive_folder_listing_and_download_permission(self):
        import drive_folder_adapter as d
        import public_resource_adapter as public
        import json
        import time
        entry = dict(approved=True, permission=True, type="pyq",
                     url="https://drive.google.com/drive/folders/abcdefghijk",
                     tags="beu electrical")
        self.assertIsNone(d.config_folder(dict(entry, permission=False)))
        self.assertIsNone(d.config_folder(dict(entry, url="https://example.edu/folders/abcdefghijk")))
        class F:
            deadline = time.monotonic() + 20
            state = {"sources": {}, "hosts": {}, "pages": {}}
            def request(self, url, limit, extra_headers=None):
                assert extra_headers["X-Goog-Api-Key"] == "test-key"
                assert url.startswith(d.API)
                return json.dumps({"files":[
                    {"id":"abcdefghijl","name":"Machine 1.pdf","mimeType":"application/pdf","capabilities":{"canDownload":True}},
                    {"id":"abcdefghijm","name":"Machine 2.pdf","mimeType":"application/pdf","capabilities":{"canDownload":False}},
                    {"id":"abcdefghijn","name":"Shortcut","mimeType":"application/vnd.google-apps.shortcut"}]}).encode(), "application/json"
        rows, complete = d.scan(entry, "test-key", F())
        self.assertTrue(complete)
        self.assertEqual(len(rows), 2)
        self.assertIsNotNone(rows["abcdefghijl"][1])
        self.assertIsNone(rows["abcdefghijm"][1])
        existing = {}
        d.refresh([entry], existing, F(), "test-key", lambda row, fetcher: True, public.drive_identity)
        self.assertEqual(sorted(r["format"] for r in existing.values()), ["page","pdf"])
        d.refresh([], existing, F(), "test-key", lambda row, fetcher: True, public.drive_identity)
        self.assertFalse(existing)

    def test_index_report_tracks_real_changes_and_host_blocks(self):
        from index_report import make_report
        old = dict(url="https://example.edu/old.pdf", title="Old", format="pdf")
        added = dict(url="https://example.edu/new.png", title="New", format="image")
        state = {"sources": {"pyq|https://example.edu/papers": {"lastCrawled": 9, "failureCount": 1}},
                 "hosts": {"example.edu": {"status": 403, "until": 100}}}
        report = make_report([old], [dict(old, checkedAt="today"), added], state, {}, {}, 10, "scheduled", [])
        self.assertEqual(report["latest"]["added"], 1)
        self.assertEqual(report["latest"]["updated"], 0)
        self.assertEqual(report["hosts"][0]["status"], 403)
        self.assertEqual(report["recent"][0]["indexedAt"], 10)
        next_report = make_report([old, added], [old, added], state, {}, report, 101, "scheduled", [])
        self.assertEqual(next_report["latest"]["added"], 0)
        self.assertIsNone(next_report["hosts"][0]["status"])
        self.assertEqual(len(next_report["recent"]), 1)

    def test_direct_pdf_probe_and_redirect_scope(self):
        import direct_pdf_discovery as discovery
        import urllib.error
        source = {"url":"https://example.edu/start", "paths":["/download", "/files"]}
        permit = lambda url: allowed(source, url)
        start = source["url"]
        url = discovery.candidate(start, "/download?id=123", "Download PDF", canonical, permit)
        self.assertEqual(url, "https://example.edu/download?id=123")
        self.assertIsNone(discovery.candidate(start, "/download?token=abc", "PDF", canonical, permit))
        self.assertIsNone(discovery.candidate(start, "/download?id=123", "Premium PDF", canonical, permit))
        self.assertEqual(discovery.candidate(start, "/viewer.html?file=%2Ffiles%2Fbook.pdf",
            "View PDF", canonical, permit), "https://example.edu/files/book.pdf")
        class F:
            def permitted(self, url): return True
            def request(self, url, limit, extra_headers=None):
                assert limit == 7 and extra_headers == {"Range":"bytes=0-7"}
                if "/download" in url:
                    raise urllib.error.HTTPError(url, 302, "Redirect", {"Location":"/files/book.pdf"}, None)
                return b"%PDF-1.7", "application/pdf"
        self.assertEqual(discovery.verify(url, F(), canonical, permit), ("pdf", "https://example.edu/files/book.pdf"))
        class Html(F):
            def request(self, *a, **kw): return b"<html>", "text/html"
        self.assertEqual(discovery.verify(url, Html(), canonical, permit), ("not_pdf", None))
        class Outside(F):
            def request(self, url, *a, **kw):
                if "/download" not in url: raise AssertionError("outside scope")
                raise urllib.error.HTTPError(url, 302, "Redirect", {"Location":"https://other.edu/a.pdf"}, None)
        self.assertEqual(discovery.verify(url, Outside(), canonical, permit), ("unknown", None))

    def test_single_book_resolution_never_labels_a_sample_as_the_book(self):
        source = {"url":"https://example.edu/book", "paths":["/book","/files"],
                  "publisher":"Author", "official":False,"type":"book","tags":"verifiedbook",
                  "title":"Open Engineering Textbook","resolveBook":["/files/full.pdf"],"archiveOnly":True}
        class F:
            deadline = time.monotonic() + 10
            def permitted(self, url): return True
            def request(self, url, limit, extra_headers=None):
                if url == source["url"]:
                    return (b'<a href="/files/sample.pdf">Sample chapter</a>'
                            b'<a href="/files/full.pdf">Download PDF</a>', "text/html")
                assert url == "https://example.edu/files/full.pdf" and limit == 7
                return b"%PDF-1.7", "application/pdf"
        result = crawl(source, F(), {})
        self.assertEqual(set(result), {source["url"], "https://example.edu/files/full.pdf"})
        self.assertEqual(result[source["url"]]["format"], "page")
        row = result["https://example.edu/files/full.pdf"]
        self.assertEqual(row["title"], source["title"])
        self.assertEqual(row["sourceUrl"], source["url"])
        self.assertIn("verifiedpdf", row["tags"].split())

    def test_crawl_resolves_public_extensionless_pdf(self):
        source = {"url":"https://example.edu/start", "paths":["/start","/download"],
                  "publisher":"Example", "official":True, "type":"pyq", "tags":"cse"}
        class F:
            deadline = time.monotonic() + 10
            def permitted(self, url): return True
            def request(self, url, limit, extra_headers=None):
                if url == source["url"]:
                    return b'<a href="/download?id=42">CSE 2025 PDF</a>', "text/html"
                assert extra_headers == {"Range":"bytes=0-7"} and limit == 7
                return b"%PDF-1.7", "application/pdf"
        result = crawl(source, F(), {})
        row = result["https://example.edu/download?id=42"]
        self.assertEqual(row["format"], "pdf")
        self.assertIn("verifiedpdf", row["tags"].split())


    def test_adaptive_schedule_and_persistent_host_backoff(self):
        import crawl_policy as p
        import tempfile
        import pathlib
        now = 1000000
        state = {"version": 1, "sources": {}, "pages": {}, "hosts": {}}
        book = {"url": "https://example.edu/book", "type": "book"}
        paper = {"url": "https://example.edu/pyq", "type": "pyq"}
        self.assertTrue(p.due(state, book, now))
        p.finish_source(state, book, now, changed=True)
        self.assertFalse(p.due(state, book, now + p.DAY))
        self.assertFalse(p.due(state, book, now + 15*p.DAY))
        self.assertTrue(p.due(state, book, now + 30*p.DAY))
        p.finish_source(state, paper, now, changed=False)
        self.assertTrue(p.due(state, paper, now + p.DAY))
        self.assertTrue(p.due(state, paper, (now // p.DAY + 1) * p.DAY + 5400))
        p.block(state, "example.edu", 429, "172800", now)
        self.assertFalse(p.due(state, paper, now + p.DAY))
        p.block(state, "example.edu", 403, None, now)
        self.assertFalse(p.due(state, paper, now + 6*p.DAY))
        with tempfile.TemporaryDirectory() as tmp:
            path = pathlib.Path(tmp) / "state.json"
            p.write_state(path, state, now)
            self.assertEqual(p.read_state(path), state)

    def test_cost_aware_intervals(self):
        import crawl_policy as p
        self.assertEqual(p.interval({"type":"pyq"}, True, 0), p.DAY)
        self.assertEqual(p.interval({"type":"pyq"}, False, 1), p.DAY)
        self.assertEqual(p.interval({"type":"pyq"}, False, 4), 7*p.DAY)
        self.assertEqual(p.interval({"type":"pyq", "archiveOnly":True}, False, 10), 15*p.DAY)
        self.assertEqual(p.interval({"type":"notes","generalNotes":True}, True, 0), 15*p.DAY)
        self.assertEqual(p.interval({"type":"syllabus"}, True, 0), 7*p.DAY)
        self.assertEqual(p.interval({"type":"book"}, False, 3), 30*p.DAY)
        self.assertEqual(p.interval({"type":"notification"}, False, 20), p.DAY)

    def test_conditional_headers_and_304_keep_existing_links(self):
        import crawl_policy as p
        from crawl_education_search import Fetcher
        import urllib.error
        from unittest.mock import Mock
        source = {"url": "https://example.edu/start", "paths": ["/start", "/pdf"],
                  "publisher": "Example", "official": False, "type": "pyq", "tags": "cse"}
        state = {"version": 1, "sources": {}, "pages": {}, "hosts": {}}
        p.checked_page(state, source["url"], {"ETag": '"abc"', "Last-Modified": "Yesterday"}, 1)
        f = Fetcher(state=state)
        f.rules["example.edu"] = (True, 0)
        f.opener = Mock()
        f.opener.open.side_effect = urllib.error.HTTPError(source["url"], 304,
            "Not Modified", {}, None)
        pdf = "https://example.edu/pdf/old.pdf"
        existing = {pdf: {"url": pdf, "format": "pdf", "type": "pyq"}}
        self.assertEqual(crawl(source, f, existing), {})
        self.assertIn(pdf, existing)
        request = f.opener.open.call_args.args[0]
        self.assertEqual(request.get_header("If-none-match"), '"abc"')
        self.assertEqual(request.get_header("If-modified-since"), "Yesterday")
        self.assertEqual(p.page_headers(state, source["url"])["If-None-Match"], '"abc"')

    def test_general_notes_only_public_pages_and_seed_pdfs(self):
        source = {"url": "https://example.edu/cs/notes.php", "paths": ["/cs"],
                  "publisher": "Example", "official": False, "type": "notes",
                  "tags": "generalnotes dbms", "title": "DBMS notes", "generalNotes": True,
                  "pageOnly": True}
        class Fetcher:
            deadline = time.monotonic() + 10
            def permitted(self, url): return True
            def request(self, url, limit):
                if url == source["url"]:
                    return (b'<a href="/cs/normalization.php">Normalization</a>'
                            b'<a href="/cs/buy.php">Paid notes</a>'
                            b'<a href="/cs/locked.pdf">PDF</a>', "text/html")
                if url.endswith("normalization.php"):
                    return b'<title>Normalization</title>', "text/html"
                raise AssertionError(url)
        found = crawl(source, Fetcher(), {})
        self.assertEqual(set(found), {source["url"], "https://example.edu/cs/normalization.php"})
        self.assertEqual(found[source["url"]]["title"], "DBMS notes")
        self.assertTrue(all(r["format"] == "page" for r in found.values()))

    def test_public_drive_normalization_and_download_validation(self):
        import public_resource_adapter as a
        link = a.drive_link("https://drive.google.com/file/d/abcDEF123456/view?usp=sharing&resourcekey=xyzKEY1234")
        self.assertEqual(link, "https://drive.google.com/uc?export=download&id=abcDEF123456&resourcekey=xyzKEY1234")
        self.assertIsNone(a.drive_link("https://drive.google.com/drive/folders/abcDEF123456"))
        self.assertIsNone(a.drive_link("https://other.edu/file/d/abcDEF123456/view"))
        self.assertIsNone(a.drive_link("https://drive.google.com/file/d/abcDEF123456/view?token=secret"))
        source = {"publisher":"Example","type":"notes","tags":"generalnotes python","generalNotes":True}
        row = a.candidate(source, "https://example.edu/notes", link, "Python notes")
        self.assertEqual(row["url"], link)
        self.assertIsNone(a.candidate(source, "https://example.edu/notes", link, "Premium PDF"))
        class F:
            def permitted(self, url): return True
            def request(self, url, limit, extra_headers=None):
                assert limit == 7 and extra_headers == {"Range":"bytes=0-7"}
                return b"%PDF-1.7", "application/pdf"
        self.assertTrue(a.verify_drive(row, F()))
        class Html(F):
            def request(self, *args, **kwargs): return b"<html>", "text/html"
        self.assertFalse(a.verify_drive(row, Html()))
        class Denied(F):
            def permitted(self, url): return False
            def request(self, *args, **kwargs): raise AssertionError("must not request")
        self.assertFalse(a.verify_drive(row, Denied()))

    def test_reviewed_image_requires_permission_and_real_signature(self):
        import public_resource_adapter as a
        row = dict(approved=True, permission=True, imageAuthorized=True, directDownload=True,
            type="pyq", title="Electrical paper scan", publisher="College",
            url="https://example.edu/papers/scan.png", sourceUrl="https://example.edu/papers/")
        self.assertIsNone(a.approved_submission(dict(row, permission=False)))
        self.assertIsNone(a.approved_submission(dict(row, imageAuthorized=False)))
        self.assertIsNone(a.approved_submission(dict(row, url="https://www.scribd.com/scan.png",
            sourceUrl="https://www.scribd.com/document/123")))
        resource = a.approved_submission(row)
        self.assertEqual(resource["format"], "image")
        class F:
            def permitted(self, url): return True
            def request(self, url, limit, extra_headers=None):
                assert limit == 15 and extra_headers == {"Range":"bytes=0-15"}
                return b"\x89PNG\r\n\x1a\n", "image/png"
        self.assertTrue(a.verify_image(resource, F()))
        class HTML(F):
            def request(self, *args, **kwargs): return b"<html>", "text/html"
        self.assertFalse(a.verify_image(resource, HTML()))

    def test_github_public_pdf_tree_and_submissions(self):
        import public_resource_adapter as a
        config = {"repository":"author/notes","publisher":"GitHub · Author",
                  "prefixes":["DBMS/"],"tags":"student notes"}
        meta = {"private":False,"full_name":"author/notes","default_branch":"main"}
        tree = {"tree":[{"type":"blob","mode":"100644","size":10000,"path":"DBMS/Unit 1.pdf"},
                        {"type":"blob","mode":"100644","size":10000,"path":"DBMS/paid.pdf"},
                        {"type":"blob","mode":"100644","size":10000,"path":"Other/file.pdf"},
                        {"type":"blob","mode":"100644","size":10000,"path":"DBMS/notes.txt"}]}
        rows = a.github_rows(config, meta, tree)
        self.assertEqual(list(rows), ["https://raw.githubusercontent.com/author/notes/main/DBMS/Unit%201.pdf"])
        self.assertEqual(next(iter(rows.values()))["title"], "DBMS — Unit 1")
        self.assertEqual(a.github_rows(config, dict(meta, private=True), tree), {})
        self.assertEqual(a.github_rows(config, meta, dict(tree,truncated=True)), {})
        post = dict(approved=True, permission=True, type="notes", title="DBMS notes",
                    publisher="Student", url="https://www.linkedin.com/posts/example", sourceUrl="https://www.linkedin.com/posts/example")
        self.assertIsNone(a.approved_submission(post))
        self.assertEqual(a.approved_submission(dict(post,linkedinLinkAuthorized=True))["format"], "page")
        self.assertIsNone(a.approved_submission(dict(post,approved=False)))

    def test_college_paper_metadata(self):
        import college_paper_adapter as a
        from crawl_education_search import canonical, allowed, resource
        source = {"url":"https://gpkaimur.ac.in/pyq.php", "publisher":"GP Kaimur",
                  "official":True,"type":"pyq","tags":"sbte diploma",
                  "paths":["/pyq.php","/uploads/pyqs/"],"collegePapers":"kaimur"}
        text = '<tr><td>2024</td><td>Computer Science &amp; Engg.</td><td>Semester 4</td><td>Database management system</td><td><a href="/uploads/pyqs/dbms.pdf">View</a><a href="/uploads/pyqs/dbms.pdf">PDF</a></td></tr>'
        rows = a.extract(source,text,canonical,allowed,resource)
        self.assertEqual(len(rows),1)
        row = next(iter(rows.values()))
        self.assertIn("2024 Semester 4",row["title"])
        self.assertIn("cse semester4 2024",row["tags"])
        source.update(url="https://www.lnjpitchapra.ac.in/question-bank/",paths=["/wp-content/uploads/"],
                      tags="btech cse",collegePapers="lnjpit")
        text = '<p>BEU Question – 5th Semester – 2024</p><p><a href="/wp-content/uploads/2024/08/AI-2023.pdf">CSE_AI(105501)-2024</a></p><p><a href="/wp-content/uploads/2024/08/DBMS-2024.pdf">CSE_DBMS(105502)-2024</a></p>'
        rows = a.extract(source,text,canonical,allowed,resource)
        self.assertEqual(len(rows),1)
        self.assertIn("beu semester5 2024",next(iter(rows.values()))["tags"])

    def test_scope(self):
        src = {"url": "https://example.edu/start", "paths": ["/start", "/pdf"]}
        self.assertTrue(allowed(src, "https://example.edu/pdf/a.pdf"))
        self.assertFalse(allowed(src, "https://example.edu/pdf-ads/a.pdf"))
        self.assertFalse(allowed(src, "https://other.edu/pdf/a.pdf"))
        self.assertIsNone(canonical(src["url"], "javascript:alert(1)"))
        self.assertIsNone(canonical(src["url"], "https://user@example.edu/pdf/a.pdf"))

    def test_pdf_links_are_indexed_without_fetching(self):
        source = {"url": "https://example.edu/start", "paths": ["/start", "/pdf"],
                  "publisher": "Example", "official": False, "type": "pyq", "tags": "cse"}
        class Fetcher:
            deadline = time.monotonic() + 10
            def permitted(self, url):
                return not url.endswith("blocked.pdf")
            def request(self, url, limit):
                if url != source["url"]:
                    raise AssertionError("Unexpected PDF request")
                return (b'<a href="/pdf/a.pdf">CSE question paper</a>'
                        b'<a href="/pdf/blocked.pdf">Blocked</a>', "text/html")
        result = crawl(source, Fetcher(), {})
        self.assertEqual(set(result), {"https://example.edu/pdf/a.pdf"})
        row = result["https://example.edu/pdf/a.pdf"]
        self.assertEqual(row["format"], "pdf")
        self.assertNotIn("checkedAt", row)

    def test_direct_endpoint_checks_signature_and_scoped_redirect(self):
        import direct_pdf_discovery as direct_pdf
        import urllib.error
        source = {"url":"https://example.edu/start", "paths":["/start","/download","/pdf"],
                  "publisher":"Example","official":True,"type":"pyq","tags":"cse"}
        class F:
            deadline = time.monotonic() + 10
            def permitted(self, url): return True
            def request(self, url, limit, extra_headers=None):
                if url == source["url"]:
                    return (b'<a href="/download?id=42">CSE paper PDF</a>'
                            b'<a href="/download?id=43">HTML PDF</a>'
                            b'<a href="/download?id=44&amp;token=secret">Secret PDF</a>'
                            b'<a href="/download?id=45">Premium PDF</a>'
                            b'<a href="/download?id=46">Other PDF</a>', "text/html")
                assert extra_headers == {"Range":"bytes=0-7"}
                if url.endswith("id=42"):
                    raise urllib.error.HTTPError(url,302,"Redirect",{"Location":"/pdf/paper.pdf"},None)
                if url.endswith("id=43"): return b"<html>", "text/html"
                if url.endswith("id=46"):
                    raise urllib.error.HTTPError(url,302,"Redirect",{"Location":"https://other.edu/pdf/a.pdf"},None)
                if url.endswith("paper.pdf"): return b"%PDF-1.7", "application/octet-stream"
                raise AssertionError(url)
        result = crawl(source, F(), {})
        row = result["https://example.edu/pdf/paper.pdf"]
        self.assertEqual(row["format"], "pdf")
        self.assertIn("verifiedpdf", row["tags"])
        self.assertEqual(row["sourceUrl"], source["url"])
        self.assertEqual(len(result), 1)
        self.assertIsNone(direct_pdf.candidate(source["url"], "/download?token=secret", "PDF", canonical,
            lambda link: allowed(source, link)))
        self.assertIsNone(direct_pdf.candidate(source["url"], "/pdf/a.pdf", "PDF", canonical,
            lambda link: allowed(dict(source,pageOnly=True), link)))

    def test_many_pdfs_do_not_consume_page_budget(self):
        source = {"url": "https://example.edu/start", "paths": ["/start", "/pdf", "/paper"],
                  "publisher": "Example", "official": False, "type": "pyq", "tags": "cse"}
        class Fetcher:
            deadline = time.monotonic() + 10
            def permitted(self, url):
                return True
            def request(self, url, limit):
                if url == source["url"]:
                    links = ''.join(f'<a href="/pdf/{i}.pdf">Paper {i}</a>' for i in range(150))
                    return (links + '<a href="/paper/a.html">Subject</a>').encode(), "text/html"
                if url.endswith("a.html"):
                    return b'<a href="/pdf/extra.pdf">Download</a>', "text/html"
                raise AssertionError("Unexpected PDF fetch")
        result = crawl(source, Fetcher(), {})
        self.assertEqual(sum(r["format"] == "pdf" for r in result.values()), 151)
        self.assertIn("https://example.edu/paper/a.html", result)
        self.assertIn("checkedAt", result["https://example.edu/paper/a.html"])

    def test_study_public_notes_and_pyq_are_distinct(self):
        source = {"publisher": "NotesNav", "tags": "beu cse"}
        page = "https://notesnav.vercel.app/study/bihar-engineering-university/cse"
        parser = Links()
        parser.feed('<h2>5th semester</h2><h3>Artificial Intelligence</h3>'
                    '<a href="https://drive.google.com/file/d/abc123/view">PDF AI Unit1</a>'
                    '<a href="https://drive.google.com/file/d/xyz/view">PYQ AI 2024</a>'
                    '<a href="https://drive.google.com/file/d/paid/view">PDF Unit2 ₹19</a>')
        rows = [study_resource(source, page, *link) for link in parser.study_links]
        self.assertEqual(rows[0]["type"], "notes")
        self.assertEqual(rows[1]["type"], "pyq")
        self.assertIn("semester5 Artificial Intelligence", rows[0]["tags"])
        self.assertIsNone(rows[2])

    def test_alpha_branch_metadata(self):
        source = {"url": "https://www.alpharesult.in/pyq/download", "publisher": "Alpha Result",
                  "official": False, "type": "pyq", "tags": "beu",
                  "branches": {"101": "civil"}}
        url = source["url"] + "/101/sem-1"
        row = resource(source, url, source["url"], "Civil PYQs", "page")
        self.assertIn("civil semester1", row["tags"])

    def test_alpha_sitemap_discovery_does_not_invent_subject_codes(self):
        from alpha_result_adapter import sitemap_entries
        routes, children = sitemap_entries(b'<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">'
            b'<url><loc>https://www.alpharesult.in/pyq/download/105/sem-4</loc></url>'
            b'<url><loc>https://www.alpharesult.in/pyq/download/999/sem-7</loc></url>'
            b'<url><loc>https://example.edu/pyq/download/105/sem-4</loc></url></urlset>')
        self.assertEqual([(r[1], r[2]) for r in routes], [("105", 4), ("999", 7)])
        self.assertEqual(children, [])

    def test_alpha_feed_preserves_changed_codes_and_rejects_restricted_links(self):
        from alpha_result_adapter import feed_rows
        base = dict(subject="Computer Organization and Architecture", subjectCode="105401",
            branch="cse", semester=4, year=2026, public=True,
            sourceUrl="https://www.alpharesult.in/pyq/download/105/sem-4",
            pdfUrl="https://www.alpharesult.in/published/one.pdf")
        changed = dict(base, subjectCode="NEW-421", year=2027,
            pdfUrl="https://www.alpharesult.in/published/two.pdf")
        private = dict(base, public=False, pdfUrl="https://www.alpharesult.in/private/three.pdf")
        mismatched = dict(base, semester=3, pdfUrl="https://www.alpharesult.in/published/four.pdf")
        signed = dict(base, pdfUrl="https://www.alpharesult.in/published/five.pdf?token=secret")
        other = dict(base, pdfUrl="https://example.edu/paper.pdf")
        rows = feed_rows({"version": 1, "papers": [base, changed, private, mismatched, signed, other]},
            {"www.alpharesult.in"})
        self.assertEqual(len(rows), 2)
        self.assertIn("105401", rows[base["pdfUrl"]]["tags"])
        self.assertIn("NEW-421", rows[changed["pdfUrl"]]["tags"])
        self.assertIn("semester4", rows[changed["pdfUrl"]]["tags"])
        self.assertEqual(rows[changed["pdfUrl"]]["sourceUrl"], base["sourceUrl"])

    def test_open_catalog_classifies_only_real_pdf_links(self):
        from crawl_education_search import catalog_book_rows
        record = {"title": "Engineering Statics", "language": "eng",
                  "license": "Attribution", "url": "https://open.umn.edu/opentextbooks/textbooks/statics",
                  "contributors": [{"first_name": "Jane", "last_name": "Author"}],
                  "subjects": [{"name": "Civil Engineering"}],
                  "formats": [{"type": "PDF", "url": "https://example.edu/landing"},
                              {"type": "PDF", "url": "https://example.edu/book.pdf"}]}
        rows = catalog_book_rows(record)
        self.assertEqual([r["format"] for r in rows], ["page", "pdf"])
        self.assertIn("Jane Author", rows[1]["title"])
        self.assertIn("Civil Engineering", rows[1]["tags"])
        record["license"] = "All rights reserved"
        self.assertEqual(catalog_book_rows(record), [])

    def test_links(self):
        parser = Links()
        parser.feed('<a href="/pdf/CS.pdf"><b>Computer Science</b></a><iframe src="/pdf/b.pdf"></iframe>')
        self.assertEqual(parser.links[0], ("/pdf/CS.pdf", "Computer Science"))
        self.assertEqual(parser.links[1][0], "/pdf/b.pdf")
        self.assertEqual(title_for("https://example.edu/pdf/CS_Syllabus.pdf", "Download"), "CS Syllabus")

if __name__ == "__main__":
    unittest.main()
