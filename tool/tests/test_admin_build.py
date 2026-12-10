import json
import sys
import tempfile
import unittest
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


if __name__ == '__main__': unittest.main()
