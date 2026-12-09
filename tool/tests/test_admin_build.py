import json
import sys
import tempfile
import unittest
from types import SimpleNamespace
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import admin_build


class ReleaseBuildTests(unittest.TestCase):
    def test_release_command_keeps_identity_and_requested_flags(self):
        args = SimpleNamespace(build_release=True, build_number=85, build_name='1.0.0',
                               endpoint='https://platform.example/', verbose=True,
                               android_skip_build_dependency_validation=True)
        command = admin_build.build_arguments(args)
        self.assertIn('--release', command)
        self.assertNotIn('--debug', command)
        self.assertIn('--build-number=85', command)
        self.assertIn('--dart-define=RETAIL_PLATFORM_URL=https://platform.example/', command)
        self.assertIn('--android-skip-build-dependency-validation', command)
        self.assertEqual('-v', command[-1])
        args.build_release = False
        self.assertIn('--debug', admin_build.build_arguments(args))

    def test_isolated_release_signing_requires_reviewed_gradle_and_no_private_keys(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            gradle = root/'android/app/build.gradle.kts'
            gradle.parent.mkdir(parents=True)
            marker = 'if (keystorePropertiesFile.exists()) signingConfig = signingConfigs.getByName("release")'
            gradle.write_text('release {\n'+marker+'\n}')
            admin_build.configure_development_release(root)
            self.assertIn('signingConfig = signingConfigs.getByName("debug")', gradle.read_text())
            with self.assertRaises(ValueError):
                admin_build.configure_development_release(root)
            gradle.write_text(marker)
            (root/'android/key.properties').write_text('synthetic-private-settings')
            with self.assertRaises(ValueError):
                admin_build.configure_development_release(root)
            self.assertEqual(marker, gradle.read_text())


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


if __name__ == '__main__': unittest.main()
