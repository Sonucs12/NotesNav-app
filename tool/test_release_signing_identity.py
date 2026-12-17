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


if __name__ == "__main__":
    unittest.main()
