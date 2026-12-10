import json
import sys
import tempfile
import unittest
from types import SimpleNamespace
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import admin_build


class FirebaseClientTests(unittest.TestCase):
    def test_private_credentials_wrong_project_and_foreign_app_are_rejected(self):
        data = dict(project_info=dict(project_id='project-testing', project_number='123'), client=[
            dict(client_info=dict(mobilesdk_app_id='1:123:android:abc', android_client_info=dict(package_name=admin_build.PACKAGE)),
                 api_key=[dict(current_key='public-client-key')])])
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary)/'client.json'
            path.write_text(json.dumps(data))
            native, public = admin_build.firebase_client(path, 'project-testing')
            self.assertEqual(admin_build.PACKAGE, public['application_id'])
            self.assertEqual(1, len(native['client']))
            with self.assertRaises(ValueError): admin_build.firebase_client(path, 'other-project')
            data['client'][0]['client_info']['android_client_info']['package_name'] = 'com.example.foreign'
            path.write_text(json.dumps(data))
            with self.assertRaises(ValueError): admin_build.firebase_client(path, 'project-testing')
            path.write_text(json.dumps(dict(type='service_account', private_key='must-never-copy')))
            with self.assertRaises(ValueError): admin_build.firebase_client(path, 'project-testing')


class BuildModeTests(unittest.TestCase):
    def arguments(self, **replace):
        return SimpleNamespace(**(dict(build_release=True, build_name='1.0.1', build_number=1,
            endpoint='https://retail-platform.dr-bike.shop/', device='ZD4DMV5L7TEUQ45H',
            android_skip_build_dependency_validation=True, verbose=True) | replace))

    def test_release_command_contains_native_version_and_requested_flags(self):
        command = admin_build.build_arguments(self.arguments())
        self.assertEqual(['build', 'apk', '--release'], command[:3])
        self.assertIn('--build-name=1.0.1', command)
        self.assertIn('--build-number=1', command)
        self.assertIn('--android-skip-build-dependency-validation', command)
        self.assertEqual('-v', command[-1])

    def test_run_passes_device_and_endpoint_without_unsupported_version_flags(self):
        command = admin_build.run_arguments(self.arguments())
        self.assertEqual(['run', '-d', 'ZD4DMV5L7TEUQ45H'], command[:3])
        self.assertIn('--dart-define=RETAIL_PLATFORM_URL=https://retail-platform.dr-bike.shop/', command)
        self.assertFalse(any(value.startswith(('--build-name', '--build-number')) for value in command))

    def test_isolated_version_changes_without_changing_source_or_assets(self):
        with tempfile.TemporaryDirectory() as temporary:
            checkout = Path(temporary)
            pubspec = checkout/'pubspec.yaml'
            pubspec.write_text('name: doctorbike\nversion: 1.0.1+88\nflutter:\n  assets:\n    - assets/\n')
            admin_build.set_build_version(checkout, '1.0.1', 1)
            self.assertIn('version: 1.0.1+1\n', pubspec.read_text())
            self.assertIn('    - assets/\n', pubspec.read_text())

    def test_development_signing_is_scoped_and_rejects_private_release_configuration(self):
        with tempfile.TemporaryDirectory() as temporary:
            checkout = Path(temporary)
            gradle = checkout/'android/app/build.gradle.kts'
            gradle.parent.mkdir(parents=True)
            gradle.write_text('if (keystorePropertiesFile.exists()) signingConfig = signingConfigs.getByName("release")')
            admin_build.configure_development_release(checkout)
            self.assertEqual('signingConfig = signingConfigs.getByName("debug")', gradle.read_text())
            with self.assertRaises(ValueError): admin_build.configure_development_release(checkout)
            (checkout/'android/key.properties').write_text('not-a-real-private-key')
            with self.assertRaises(ValueError): admin_build.configure_development_release(checkout)


if __name__ == '__main__': unittest.main()
