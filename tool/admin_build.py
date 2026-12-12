"""Isolated Android admin builds on F:, with optional verified Firebase client.

Direct-install release builds use the existing development certificate only in the F: copy.
Run mode launches Flutter on the requested device from that isolated copy.
No publication, upload or source native configuration writes.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import uuid
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = 'com.application.doctorbike'
APP_LABEL = 'DRB'


def configure_development_release(checkout):
    """Keep updates compatible with previews without copying private key files."""
    if (checkout/'android/key.properties').exists():
        raise ValueError('Isolated development build must not contain release credentials')
    gradle = checkout/'android/app/build.gradle.kts'
    source = gradle.read_text(encoding='utf-8-sig')
    marker = 'if (keystorePropertiesFile.exists()) signingConfig = signingConfigs.getByName("release")'
    if source.count(marker) != 1:
        raise ValueError('Review the release signing configuration before building')
    gradle.write_text(source.replace(marker, 'signingConfig = signingConfigs.getByName("debug")'), encoding='utf-8')


def set_build_version(checkout, name, number):
    path = checkout/'pubspec.yaml'
    text = path.read_text(encoding='utf-8-sig')
    updated, count = re.subn(r'(?m)^version:[^\r\n]*', f'version: {name}+{number}', text)
    if count != 1:
        raise ValueError('Exactly one pubspec version required')
    path.write_text(updated, encoding='utf-8')


def run_arguments(args):
    command = ['run', '-d', args.device, '--dart-define=RETAIL_PLATFORM_URL='+args.endpoint]
    if args.android_skip_build_dependency_validation:
        command.append('--android-skip-build-dependency-validation')
    if args.verbose:
        command.append('-v')
    return command


def build_arguments(args):
    command = ['build', 'apk', '--release' if args.build_release else '--debug',
               '--target-platform=android-arm64', '--build-number='+str(args.build_number),
               '--build-name='+args.build_name, '--dart-define=RETAIL_PLATFORM_URL='+args.endpoint]
    if args.android_skip_build_dependency_validation:
        command.append('--android-skip-build-dependency-validation')
    if args.verbose:
        command.append('-v')
    return command


def verify_signature(artifact):
    sdk = Path(os.environ.get('ANDROID_SDK_ROOT') or os.environ.get('ANDROID_HOME') or
               str(Path(os.environ['LOCALAPPDATA'])/'Android/Sdk'))
    binaries = sorted((sdk/'build-tools').glob('*/apksigner.bat'), reverse=True)
    if not binaries:
        raise ValueError('Android apksigner required for signature verification')
    report = subprocess.check_output([str(binaries[0]), 'verify', '--verbose', '--print-certs', str(artifact)], encoding='utf-8')
    match = re.search(r'Signer #1 certificate SHA-256 digest: ([a-f0-9]{64})', report)
    if not match or 'Verified using v2 scheme (APK Signature Scheme v2): true' not in report:
        raise ValueError('APK v2 signature verification failed')
    return dict(signing_certificate_sha256=match.group(1), signature_v2_verified=True)


def firebase_client(config_path, project):
    config = json.loads(config_path.read_text(encoding='utf-8-sig'))
    if config.get('type') == 'service_account' or 'private_key' in config:
        raise ValueError('Server credentials cannot enter an Android build')
    info = config['project_info']
    if not re.fullmatch(r'[a-z][a-z0-9-]{4,61}[a-z0-9]', project) or info['project_id'] != project:
        raise ValueError('Firebase project mismatch')
    clients = [c for c in config['client'] if c['client_info']['android_client_info']['package_name'] == PACKAGE]
    if len(clients) != 1:
        raise ValueError('Exactly one admin Firebase client required')
    client = clients[0]
    public = dict(schema=1, application_id=PACKAGE, project_id=project,
                  app_id=client['client_info']['mobilesdk_app_id'],
                  sender_id=info['project_number'], api_key=client['api_key'][0]['current_key'])
    if any(not isinstance(v, str) or not v for k, v in public.items() if k != 'schema'):
        raise ValueError('Malformed Firebase client')
    return dict(project_info=info, client=[client], configuration_version='1'), public


def verify_artifact(artifact, build_number, public=None):
    sdk = Path(os.environ.get('ANDROID_SDK_ROOT') or os.environ.get('ANDROID_HOME') or
               str(Path(os.environ['LOCALAPPDATA'])/'Android/Sdk'))
    binaries = sorted((sdk/'build-tools').glob('*/aapt2.exe'), reverse=True)
    if not binaries:
        raise ValueError('Android aapt2 required for native verification')
    badging = subprocess.check_output([str(binaries[0]), 'dump', 'badging', str(artifact)], encoding='utf-8')
    if "package: name='"+PACKAGE+"'" not in badging or "versionCode='"+str(build_number)+"'" not in badging:
        raise ValueError('Packaged admin identity mismatch')
    if "application-label:'"+APP_LABEL+"'" not in badging:
        raise ValueError('Packaged admin display name mismatch')
    with zipfile.ZipFile(artifact) as archive:
        for resource in ['drb_icon_foreground.png', 'drb_launcher.xml', 'ic_launcher.png']:
            if not any(name.startswith('res/') and name.endswith('/'+resource) for name in archive.namelist()):
                raise ValueError('Packaged master icon missing')
    if public:
        with zipfile.ZipFile(artifact) as archive:
            if json.loads(archive.read('assets/flutter_assets/assets/store_build/push.json')) != public:
                raise ValueError('Packaged Firebase client mismatch')
    return dict(native_identity_verified=True, firebase_client_verified=bool(public), app_label=APP_LABEL, master_icon_verified=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output-root', type=Path, default=Path('F:/retail-platform-build-cache'))
    parser.add_argument('--firebase-config', type=Path)
    parser.add_argument('--firebase-project', default='')
    parser.add_argument('--firebase-environment', default='staging', choices=['staging', 'production'])
    parser.add_argument('--endpoint', default='https://retail-platform.dr-bike.shop/')
    parser.add_argument('--build-name', default='1.0.1', help='Android version name (major.minor.patch)')
    parser.add_argument('--build-number', type=int, default=1)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--build-preview', action='store_true')
    mode.add_argument('--build-release', action='store_true', help='Release APK signed with the existing development certificate; not a Play publication')
    mode.add_argument('--run', action='store_true', help='Run Flutter on the device from the isolated F: copy; debug mode with hot reload')
    parser.add_argument('--device', help='ADB device identifier, required with --run')
    parser.add_argument('--android-skip-build-dependency-validation', action='store_true')
    parser.add_argument('-v', '--verbose', action='store_true')
    args = parser.parse_args()
    if args.run and (not args.device or not re.fullmatch(r'[A-Za-z0-9_.:-]+', args.device)):
        parser.error('--run requires a valid --device')
    if args.device and not args.run:
        parser.error('--device is only valid with --run')
    if not re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', args.build_name):
        parser.error('--build-name must have the form major.minor.patch')
    from urllib.parse import urlsplit
    endpoint = urlsplit(args.endpoint)
    if endpoint.scheme != 'https' or not endpoint.hostname or endpoint.username or endpoint.query or endpoint.fragment:
        raise ValueError('Explicit HTTPS platform endpoint required')
    if args.build_number < 1 or not args.output_root.is_absolute() or args.output_root.resolve().is_relative_to(ROOT):
        raise ValueError('Isolated absolute build output required')
    configs = firebase_client(args.firebase_config, args.firebase_project) if args.firebase_config else None
    files = subprocess.check_output(['git', 'ls-files', '-z', '--cached', '--others', '--exclude-standard'], cwd=ROOT).decode().split('\0')
    output = args.output_root/('admin-run' if args.run else 'admin-release' if args.build_release else 'admin-preview')/str(uuid.uuid4())
    checkout = output/'source'
    checkout.mkdir(parents=True)
    for name in sorted(set(files)):
        source = ROOT/name
        if not name or not source.is_file():
            continue
        if source.is_symlink() or not source.resolve().is_relative_to(ROOT):
            raise ValueError('Source symlinks forbidden')
        if (source.name.startswith('.env') or source.suffix.lower() in {'.sql', '.jks', '.keystore', '.p12', '.pem'}
                or source.name in {'key.properties', 'local.properties', 'google-services.json', 'GoogleService-Info.plist'}
                or 'adminsdk' in source.name or 'service-account' in source.name or 'service_account' in source.name):
            continue
        target = checkout/name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(source, target)
    for name in ['android/local.properties', 'android/gradle.properties']:
        source = ROOT/name
        if source.is_file():
            shutil.copyfile(source, checkout/name)
    manifest = dict(application_id=PACKAGE, endpoint=args.endpoint, version_name=args.build_name, version_code=args.build_number,
                    source_commit=subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT).decode().strip(),
                    source_dirty=bool(subprocess.check_output(['git', 'status', '--porcelain'], cwd=ROOT)),
                    firebase_enabled=bool(configs), installed_or_device_verified=False)
    if configs:
        native, public = configs
        public['environment'] = args.firebase_environment
        assets = checkout/'assets/store_build'
        assets.mkdir(parents=True)
        (assets/'push.json').write_text(json.dumps(public), encoding='utf-8')
        (checkout/'android/app/google-services.json').write_text(json.dumps(native), encoding='utf-8')
        gradle = checkout/'android/app/build.gradle.kts'
        gradle.write_text(gradle.read_text(encoding='utf-8-sig').replace('id("com.google.gms.google-services") apply false', 'id("com.google.gms.google-services")'), encoding='utf-8')
        pubspec = checkout/'pubspec.yaml'
        pubspec.write_text(pubspec.read_text(encoding='utf-8-sig').replace('  assets:\n', '  assets:\n    - assets/store_build/\n', 1), encoding='utf-8')
        manifest.update(firebase_project_id=args.firebase_project, firebase_environment=args.firebase_environment)
    set_build_version(checkout, args.build_name, args.build_number)
    if args.build_release:
        configure_development_release(checkout)
    manifest.update(build_mode='release' if args.build_release else 'debug',
                    signing_mode='development-certificate', published=False)
    if args.run:
        (output/'manifest.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
        print('Prepared isolated output: '+str(output), flush=True)
    if args.run or args.build_preview or args.build_release:
        dart = 'C:/src/flutter/bin/cache/dart-sdk/bin/dart.exe'
        flutter = [dart, 'C:/src/flutter/bin/cache/flutter_tools.snapshot']
        subprocess.run(flutter+['pub', 'get', '--offline', '--enforce-lockfile'], cwd=checkout, check=True)
        if args.run:
            subprocess.run(flutter+run_arguments(args), cwd=checkout, check=True)
            return
        subprocess.run(flutter+build_arguments(args), cwd=checkout, check=True)
        artifact = output/f'admin_DRB_{args.build_name}+{args.build_number}.apk'
        apk_name = 'app-release.apk' if args.build_release else 'app-debug.apk'
        shutil.copyfile(checkout/'build/app/outputs/flutter-apk'/apk_name, artifact)
        manifest.update(artifact=str(artifact), sha256=hashlib.sha256(artifact.read_bytes()).hexdigest(), bytes=artifact.stat().st_size,
                        **verify_artifact(artifact, args.build_number, public if configs else None),
                        **verify_signature(artifact))
    (output/'manifest.json').write_text(json.dumps(manifest, indent=2), encoding='utf-8')
    print('Prepared isolated output: '+str(output))
    if args.build_preview or args.build_release:
        print('APK: '+str(artifact))


if __name__ == '__main__':
    try:
        main()
    except (ValueError, KeyError, OSError, subprocess.CalledProcessError) as error:
        print('Build refused: '+type(error).__name__)
        raise SystemExit(1)
