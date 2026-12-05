"""Regression checks for versioning, device selection and safe APK transfer."""

from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import android_update as update


class AndroidUpdateTest(unittest.TestCase):
    def test_version_exceeds_source_and_installed_app(self):
        self.assertEqual(update.next_version("1.0.37+39", "1.0.37", 39), ("1.0.38", 40))
        self.assertEqual(update.next_version("1.0.30+32", "1.2.9", 55), ("1.2.10", 56))
        self.assertEqual(update.next_version("2.0.0+80", "1.9.9", 81), ("2.0.1", 82))
        with self.assertRaises(update.UpdateError):
            update.next_version("broken", "1.0.37", 39)

    def test_device_selection_rejects_ambiguity_and_unavailable_serials(self):
        devices = "List of devices attached\none\tdevice model:Tablet\ntwo\tdevice model:Phone\nthree\tunauthorized\n"
        with patch.object(update, "run", return_value=devices):
            self.assertEqual(update.choose_device("adb", "one"), "one")
            with self.assertRaises(update.UpdateError):
                update.choose_device("adb", None)
            with self.assertRaises(update.UpdateError):
                update.choose_device("adb", "three")
        with patch.object(update, "run", return_value="List of devices attached\none\tdevice\n"):
            self.assertEqual(update.choose_device("adb", None), "one")

    def test_transfer_retries_disconnection_and_installs_only_verified_bytes(self):
        with tempfile.TemporaryDirectory() as folder:
            apk = Path(folder) / "карта с пробелами.apk"
            apk.write_bytes(b"0123456789")
            digest = update.sha256(apk)
            commands = []
            pushes = 0

            def adb(*args, timeout=60):
                nonlocal pushes
                commands.append(args)
                if args[:2] == ("shell", "mktemp"):
                    return "/data/local/tmp/sabyrmap-update.123abc"
                if args[0] == "push":
                    pushes += 1
                    if pushes == 1:
                        raise update.UpdateError("device offline")
                if args[:2] == ("shell", "sha256sum"):
                    return digest + "  app.apk"
                if args[:3] == ("shell", "pm", "install"):
                    return "Success"
                return ""

            with patch.object(update, "CHUNK_BYTES", 4), patch.object(update.time, "sleep"):
                update.transfer_and_install(adb, apk, digest, lambda _: None)
            self.assertEqual(pushes, 4)
            self.assertIn(("wait-for-device",), commands)
            install = next(args for args in commands if args[:3] == ("shell", "pm", "install"))
            self.assertEqual(install[3], "-r")
            self.assertEqual(commands[-1][:3], ("shell", "rm", "-rf"))

    def test_corrupted_transfer_prevents_install_and_cleans_temporary_files(self):
        with tempfile.TemporaryDirectory() as folder:
            apk = Path(folder) / "test.apk"
            apk.write_bytes(b"apk")
            commands = []

            def adb(*args, timeout=60):
                commands.append(args)
                if args[:2] == ("shell", "mktemp"):
                    return "/data/local/tmp/sabyrmap-update.abc123"
                if args[:2] == ("shell", "sha256sum"):
                    return "0" * 64 + "  app.apk"
                return ""

            with self.assertRaises(update.UpdateError):
                update.transfer_and_install(adb, apk, update.sha256(apk), lambda _: None)
            self.assertFalse(any(args[:3] == ("shell", "pm", "install") for args in commands))
            self.assertEqual(commands[-1][:3], ("shell", "rm", "-rf"))

    def test_signature_read_rejects_unverifiable_apk(self):
        with patch.object(update, "run", return_value=""):
            with self.assertRaises(update.UpdateError):
                update.certificate("apksigner", "app.apk")


if __name__ == "__main__":
    unittest.main()
