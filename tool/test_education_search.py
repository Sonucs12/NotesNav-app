import unittest
from crawl_education_search import Links, allowed, canonical, title_for

class CrawlerTest(unittest.TestCase):
    def test_scope(self):
        src = {"url": "https://example.edu/start", "paths": ["/start", "/pdf"]}
        self.assertTrue(allowed(src, "https://example.edu/pdf/a.pdf"))
        self.assertFalse(allowed(src, "https://example.edu/pdf-ads/a.pdf"))
        self.assertFalse(allowed(src, "https://other.edu/pdf/a.pdf"))
        self.assertIsNone(canonical(src["url"], "javascript:alert(1)"))
        self.assertIsNone(canonical(src["url"], "https://user@example.edu/pdf/a.pdf"))

    def test_links(self):
        parser = Links()
        parser.feed('<a href="/pdf/CS.pdf"><b>Computer Science</b></a><iframe src="/pdf/b.pdf"></iframe>')
        self.assertEqual(parser.links[0], ("/pdf/CS.pdf", "Computer Science"))
        self.assertEqual(parser.links[1][0], "/pdf/b.pdf")
        self.assertEqual(title_for("https://example.edu/pdf/CS_Syllabus.pdf", "Download"), "CS Syllabus")

if __name__ == "__main__":
    unittest.main()
