"""Regression tests for offline engine extraction without network access."""
import hashlib
import importlib.util
import io
import json
import os
from pathlib import Path
import unittest
from unittest.mock import patch
import zipfile

spec = importlib.util.spec_from_file_location("fetch_pdf_engine",
    Path(__file__).with_name("fetch_pdf_engine.py"))
engine = importlib.util.module_from_spec(spec)
spec.loader.exec_module(engine)

class EngineBundleTests(unittest.TestCase):
    def bundle(self, revision=None):
        payload = {name: ("fixture:" + name).encode() for name in engine.FILES}
        raw = json.dumps({"protocol": 1, "revision": revision or engine.EXPECTED_REVISION,
            "files": {name: {"size": len(data), "sha256": hashlib.sha256(data).hexdigest()}
                      for name, data in payload.items()}}).encode()
        stream = io.BytesIO()
        with zipfile.ZipFile(stream, "w") as archive:
            for name, data in payload.items():
                archive.writestr(engine.APK_PREFIX + name, data)
            archive.writestr(engine.APK_PREFIX + "manifest.json", raw)
        return stream.getvalue(), payload

    def setUp(self):
        env = patch.dict(os.environ, {'GH_TOKEN': ''})
        env.start()
        self.addCleanup(env.stop)

    def test_authenticated_private_release_uses_cli_and_checks_digest(self):
        apk, expected = self.bundle()
        def fetch(args, **kwargs):
            self.assertIn('build-85', args)
            self.assertIn('Sonucs12/NotesNav-app', args)
            self.assertNotIn('test-token', args)
            folder = Path(args[args.index('--dir') + 1])
            (folder / 'NotesNav-armv7.apk').write_bytes(apk)
        with patch.dict(os.environ, {'GH_TOKEN': 'test-token'}), \
             patch.object(engine, 'RELEASE_SHA256', hashlib.sha256(apk).hexdigest()), \
             patch.object(engine.subprocess, 'run', side_effect=fetch):
            _, payload = engine.from_release()
            self.assertEqual(payload, expected)

    def test_verified_release_is_independent_of_web_deployment(self):
        apk, expected = self.bundle()
        with patch.object(engine, "RELEASE_SHA256", hashlib.sha256(apk).hexdigest()), \
             patch.object(engine, "download", return_value=apk) as download:
            _, payload = engine.from_release()
            self.assertEqual(payload, expected)
            download.assert_called_once_with(engine.RELEASE_APK, 64 * 1024 * 1024)

    def test_modified_apk_rejected(self):
        apk, _ = self.bundle()
        with patch.object(engine, "download", return_value=apk):
            with self.assertRaisesRegex(ValueError, "SHA-256 mismatch"):
                engine.from_release()

    def test_wrong_revision_rejected_even_with_valid_apk_digest(self):
        apk, _ = self.bundle("unrelated-web-commit")
        with patch.object(engine, "RELEASE_SHA256", hashlib.sha256(apk).hexdigest()), \
             patch.object(engine, "download", return_value=apk):
            with self.assertRaisesRegex(ValueError, "revision"):
                engine.from_release()

if __name__ == "__main__":
    unittest.main()
