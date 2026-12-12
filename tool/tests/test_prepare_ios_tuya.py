import base64
import io
from pathlib import Path
import sys
import tempfile
import unittest
import zipfile

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from prepare_ios_tuya import prepare


class PrepareTuyaTests(unittest.TestCase):
    def environment(self, entries):
        content = io.BytesIO()
        with zipfile.ZipFile(content, 'w') as archive:
            for name, value in entries.items():
                archive.writestr(name, value)
        encoded = base64.b64encode(content.getvalue()).decode()
        midpoint = len(encoded) // 2
        return {'TUYA_IOS_APP_KEY': 'syntheticKey', 'TUYA_IOS_APP_SECRET': 'syntheticSecret',
                'TUYA_IOS_SECURITY_1': encoded[:midpoint], 'TUYA_IOS_SECURITY_2': encoded[midpoint:]}

    def test_reconstructs_private_package_and_writes_credentials(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'ios/Flutter').mkdir(parents=True)
            prepare(root, self.environment({'ThingSmartCryption.podspec': 'synthetic'}))
            self.assertTrue((root / 'ios/ios_core_sdk/ThingSmartCryption.podspec').is_file())
            self.assertIn('TUYA_IOS_APP_SECRET=syntheticSecret', (root / 'ios/Flutter/TuyaSecrets.xcconfig').read_text())

    def test_rejects_archive_path_outside_package(self):
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaises(ValueError):
                prepare(Path(directory), self.environment({'../../outside': 'synthetic'}))
            self.assertFalse((Path(directory) / 'outside').exists())

    def test_missing_inputs_fail_before_build(self):
        with tempfile.TemporaryDirectory() as directory:
            with self.assertRaises(ValueError):
                prepare(Path(directory), {})


if __name__ == '__main__':
    unittest.main()
