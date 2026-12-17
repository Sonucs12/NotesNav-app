import unittest
from release_signing_identity import keytool_fingerprint, verify_apk

SHA = "ab" * 32
OTHER = "cd" * 32


class IdentityTests(unittest.TestCase):
    def test_keytool_uses_leaf_certificate(self):
        output = ("Entry type: PrivateKeyEntry\nCertificate chain length: 2\n"
                  "Certificate[1]:\n    SHA256: " + ":".join(["AB"] * 32) +
                  "\nCertificate[2]:\n    SHA256: " + OTHER + "\n")
        self.assertEqual(keytool_fingerprint(output), SHA)

    def test_ambiguous_private_key_entries_rejected(self):
        with self.assertRaises(ValueError):
            keytool_fingerprint("Entry type: PrivateKeyEntry\nEntry type: PrivateKeyEntry\n")

    def test_apk_identity_must_match_single_signer(self):
        output = "Signer #1 certificate SHA-256 digest: " + SHA + "\n"
        verify_apk(output, SHA)
        with self.assertRaises(ValueError):
            verify_apk(output, OTHER)
        with self.assertRaises(ValueError):
            verify_apk(output + "Signer #2 certificate SHA-256 digest: " + OTHER, SHA)


    def test_modern_build_tools_signer_formats(self):
        for label in ("V1 Signer:", "V2 Signer:", "V3.0 Signer:", "V3.1 Signer:"):
            with self.subTest(label=label):
                output = label + " certificate SHA-256 digest: " + SHA + "\r\n"
                verify_apk(output, SHA)
                with self.assertRaisesRegex(ValueError, "mismatch"):
                    verify_apk(output, OTHER)

    def test_source_stamp_is_not_an_apk_signer(self):
        stamp = "Source Stamp Signer: certificate SHA-256 digest: " + OTHER
        verify_apk("V3.0 Signer: certificate SHA-256 digest: " + SHA + "\n" + stamp, SHA)
        with self.assertRaises(ValueError):
            verify_apk(stamp, OTHER)

    def test_unknown_missing_and_multiple_signer_records_rejected(self):
        good = "V3.0 Signer: certificate SHA-256 digest: " + SHA
        for output in ("", "Unknown Signer: certificate SHA-256 digest: " + SHA,
                       "V3.0 Signer: certificate SHA-256 digest: 1234",
                       good + "\nSigner #2 certificate SHA-256 digest: " + OTHER,
                       good + "\n" + good):
            with self.subTest(output=output), self.assertRaises(ValueError):
                verify_apk(output, SHA)


if __name__ == "__main__":
    unittest.main()
