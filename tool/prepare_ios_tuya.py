"""Prepare private Tuya iOS inputs without printing credential values."""
import base64
import binascii
import io
import os
from pathlib import Path
import re
import zipfile


def prepare(root: Path, environment=os.environ):
    ios = root / 'ios'
    package = ios / 'ios_core_sdk'
    encoded = ''.join(environment.get(f'TUYA_IOS_SECURITY_{i}', '') for i in range(1, 9))
    encoded = re.sub(r'\s+', '', encoded)
    if encoded:
        try:
            decoded = base64.b64decode(encoded, validate=True)
        except binascii.Error:
            lengths = [len(environment.get(f'TUYA_IOS_SECURITY_{i}', '')) for i in range(1, 9)]
            raise ValueError(f'Invalid security package encoding; chunk lengths: {lengths}') from None
        archive = zipfile.ZipFile(io.BytesIO(decoded))
        for member in archive.infolist():
            target = (package / member.filename).resolve()
            if not target.is_relative_to(package.resolve()) or (member.external_attr >> 16) & 0o170000 == 0o120000:
                raise ValueError('Invalid SDK archive path')
        package.mkdir(parents=True, exist_ok=True)
        archive.extractall(package)
    if not (package / 'ThingSmartCryption.podspec').is_file():
        raise ValueError('Private Tuya iOS security SDK is missing')
    config = ios / 'Flutter/TuyaSecrets.xcconfig'
    key, secret = environment.get('TUYA_IOS_APP_KEY'), environment.get('TUYA_IOS_APP_SECRET')
    if key or secret:
        if not all(re.fullmatch(r'[A-Za-z0-9]+', value or '') for value in (key, secret)):
            raise ValueError('Invalid or incomplete Tuya iOS credentials')
        config.write_text(f'TUYA_IOS_APP_KEY={key}\nTUYA_IOS_APP_SECRET={secret}\n', encoding='utf-8')
        config.chmod(0o600)
    if not config.is_file():
        raise ValueError('Private Tuya iOS credentials are missing')


if __name__ == '__main__':
    try:
        prepare(Path(__file__).resolve().parents[1])
        print('Private Tuya iOS inputs prepared')
    except Exception as error:
        message = str(error) if isinstance(error, ValueError) else type(error).__name__
        print(f'Tuya iOS preparation failed: {message}')
        raise SystemExit(1)
