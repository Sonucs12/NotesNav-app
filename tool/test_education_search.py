import time
import unittest
from crawl_education_search import Links, allowed, canonical, crawl, title_for

class CrawlerTest(unittest.TestCase):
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

    def test_links(self):
        parser = Links()
        parser.feed('<a href="/pdf/CS.pdf"><b>Computer Science</b></a><iframe src="/pdf/b.pdf"></iframe>')
        self.assertEqual(parser.links[0], ("/pdf/CS.pdf", "Computer Science"))
        self.assertEqual(parser.links[1][0], "/pdf/b.pdf")
        self.assertEqual(title_for("https://example.edu/pdf/CS_Syllabus.pdf", "Download"), "CS Syllabus")

if __name__ == "__main__":
    unittest.main()
