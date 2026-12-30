"""Build a temporary copy. Leave the real build outputs and signing config alone."""

import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ASSETS = Path(__file__).resolve().parents[1]
ROOT = ASSETS.parent
WORK = ROOT / 'build/play-tools'
APK = WORK / 'store-capture.apk'


def build():
    WORK.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=WORK, prefix='stage-') as tmp:
        base = Path(tmp)
        for path in ['pubspec.yaml', 'pubspec.lock', 'analysis_options.yaml']:
            shutil.copy2(ROOT / path, base / path)
        for directory in ['lib', 'assets', 'android']:
            shutil.copytree(
                ROOT / directory,
                base / directory,
                ignore=shutil.ignore_patterns(
                    '.gradle',
                    '.kotlin',
                    '.idea',
                    '.cxx',
                    'build',
                    'local.properties',
                    'key.properties',
                    '*.jks',
                    '*.keystore',
                    '*.iml',
                    '.DS_Store',
                    'GeneratedPluginRegistrant.java',
                ),
            )
        if (
            not (base / 'android/gradlew').exists()
            or not (base / 'android/gradle/wrapper/gradle-wrapper.jar').exists()
        ):
            wrapper = base / 'wrapper'
            subprocess.run(
                [
                    'flutter',
                    'create',
                    '--no-pub',
                    '--platforms=android',
                    '--project-name',
                    'wrapper',
                    wrapper,
                ],
                check=True,
            )
            for rel in ['gradlew', 'gradlew.bat', 'gradle/wrapper/gradle-wrapper.jar']:
                shutil.copy2(wrapper / 'android' / rel, base / 'android' / rel)
        gradle = base / 'android/app/build.gradle.kts'
        original = gradle.read_text()
        line = 'applicationId = "com.smartfamily.grocerylist"'
        if original.count(line) != 1:
            raise RuntimeError('Check the staged application ID')
        gradle.write_text(
            original.replace(line, 'applicationId = "com.smartfamily.grocerylist.playcapture"')
        )
        shutil.copy2(ASSETS / 'scripts/capture.dart', base / 'lib/store_capture.dart')
        env = dict(os.environ)
        env.pop('ORG_GRADLE_PROJECT_grocerySyncPair', None)
        for args in [
            ['pub', 'get', '--offline'],
            [
                'build',
                'apk',
                '--debug',
                '--no-pub',
                '--target-platform',
                'android-arm64',
                '--target=lib/store_capture.dart',
                '--dart-define=STORE_CAPTURE=true',
            ],
        ]:
            subprocess.run(['flutter', *args], check=True, cwd=base, env=env)
        shutil.copy2(base / 'build/app/outputs/flutter-apk/app-debug.apk', APK)


if __name__ == '__main__':
    build()
