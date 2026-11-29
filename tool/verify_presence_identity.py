"""Compile/run the native identity contract with cached Kotlin; no device/network."""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import uuid

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output-root', type=Path, default=Path('F:/retail-platform-build-cache/native-presence-tests'))
    args = parser.parse_args()
    if not args.output_root.is_absolute() or args.output_root.resolve().is_relative_to(ROOT):
        raise ValueError('Isolated absolute output required')
    cache = Path.home()/'.gradle/caches/modules-2/files-2.1'
    coordinates = [
        ('org.jetbrains.kotlin', 'kotlin-compiler-embeddable', '2.2.20'),
        ('org.jetbrains.kotlin', 'kotlin-stdlib', '2.2.20'),
        ('org.jetbrains.kotlin', 'kotlin-script-runtime', '2.2.20'),
        ('org.jetbrains.kotlin', 'kotlin-reflect', '1.6.10'),
        ('org.jetbrains.kotlinx', 'kotlinx-coroutines-core-jvm', '1.8.0'),
        ('org.jetbrains', 'annotations', '13.0'),
    ]
    jars = []
    for group, name, version in coordinates:
        candidates = list((cache/group/name/version).glob('*/*.jar'))
        if len(candidates) != 1:
            raise ValueError('Required cached compiler dependency missing: '+name)
        jars.append(str(candidates[0]))
    java = shutil.which('java')
    if not java:
        raise ValueError('Java required')
    output = args.output_root/str(uuid.uuid4())
    output.mkdir(parents=True)
    subprocess.run([java, '-Xmx1g', '-cp', os.pathsep.join(jars), 'org.jetbrains.kotlin.cli.jvm.K2JVMCompiler',
                    '-no-stdlib', '-no-reflect', '-jvm-target', '17', '-classpath', os.pathsep.join(jars), '-d', str(output),
                    str(ROOT/'android/app/src/main/kotlin/com/nofal/doctorbike/TenantPresenceIdentity.kt'),
                    str(ROOT/'test/native/TenantPresenceIdentityCheck.kt')], check=True)
    subprocess.run([java, '-cp', os.pathsep.join([str(output), *jars]),
                    'com.application.doctorbike.TenantPresenceIdentityCheckKt'], check=True)


if __name__ == '__main__':
    main()
