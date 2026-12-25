import unittest
from resource_alerts import additions
class AlertsTest(unittest.TestCase):
    def test_new_verified_only(self):
        a = dict(url="https://example.org/a.pdf",format="pdf",type="pyq",tags="verifiedpdf")
        b = dict(a,url="https://example.org/b.pdf")
        self.assertEqual(additions([a],[a,b,b,dict(b,url="https://example.org/c.pdf",tags="")]),[b])
        self.assertEqual(additions([a],[dict(a,checkedAt="2026-12-25")]),[])
        self.assertEqual(additions([], [dict(a,format="page"),dict(a,type="other")]),[])
    def test_drive_alias(self):
        a = dict(url="https://drive.google.com/file/d/abcdefgh/view",format="pdf",type="notes",tags="verifiedpdf")
        self.assertEqual(additions([a],[dict(a,url="https://drive.usercontent.google.com/download?id=abcdefgh")]),[])
