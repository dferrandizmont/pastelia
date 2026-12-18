"""Regression tests. All repositories and output live in temporary directories."""


import importlib.util
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('exporter', HERE / 'export_public.py')
exporter = importlib.util.module_from_spec(spec)
spec.loader.exec_module(exporter)


class ScannerTest(unittest.TestCase):
    def test_personal_paths_and_identifiers(self):
        for value in [b'Z:/' + b'Users/example', b'C:' + b'\\Users\\example',
                      b'/' + b'Users/example', b'df' + b'err']:
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    exporter.scan_file('app/lib/a.dart', value)

    def test_escaped_windows_paths(self):
        for drive in (b'C:', b'F:'):
            value = b'{"path": "' + drive + b'\\' * 2 + b'Users' + b'\\' * 2 + b'example"}'
            with self.subTest(drive=drive), self.assertRaisesRegex(ValueError, 'Ruta o identificador personal'):
                exporter.scan_file('app/assets/settings.json', value)

    def test_decoded_utf16_text_is_scanned(self):
        encodings = [('utf-16-le', b'\xff\xfe'), ('utf-16-be', b'\xfe\xff'),
                     ('utf-16-le', b''), ('utf-16-be', b'')]
        for encoding, bom in encodings:
            name = 'app/assets/data.txt'
            value = 'Contact: person@' + 'gmail' + '.com'
            with self.subTest(encoding=encoding, bom=bom):
                with self.assertRaisesRegex(ValueError, 'Dominio de correo'):
                    exporter.scan_file(name, bom + value.encode(encoding))
                exporter.scan_file('app/test/fixture.txt', bom + 'Texto público'.encode(encoding))

    def test_public_github_account_is_allowed(self):
        exporter.scan_file('README.md', b'https://github.com/df' + b'errandizmont/pastelia')
        exporter.scan_file('README.md', b'https://github.com/df' + b'errandizmont/pastelia.git')
        exporter.scan_file('README.md', b'@' + b'df' + b'errandizmont')
        exporter.scan_file('README.md', b'public@example.org')

    def test_gmail_addresses_are_rejected(self):
        # The literals are split: the exporter scans this very file too.
        for value in [b'yo@' + b'gmail' + b'.com', b'YO@' + b'GMAIL' + b'.COM',
                      b'nombre.apellido@' + b'gmail' + b'.com']:
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    exporter.scan_file('app/lib/a.dart', value)
        exporter.scan_file('app/lib/a.dart', b'yo@example.com')

    def test_gmail_domain_boundary(self):
        # A longer domain with the same prefix is allowed.
        exporter.scan_file('app/lib/a.dart', b'person@' + b'gmail' + b'.com.example.org')
        exporter.scan_file('app/lib/a.dart', b'person@' + b'gmail' + b'.community')
        # A real mailbox is refused, also with a trailing dot or comma.
        for value in [b'person@' + b'gmail' + b'.com', b'person@' + b'gmail' + b'.com.',
                      b'person@' + b'gmail' + b'.com,']:
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    exporter.scan_file('app/lib/a.dart', value)

    def test_private_repository_email_is_rejected(self):
        # The email is read at runtime: the test provides its own value.
        saved = set(exporter.PRIVATE_EMAILS)
        original = exporter.read_config_email
        exporter.read_config_email = lambda: 'Privado@Example.ORG'
        try:
            exporter.load_private_emails()
            with self.assertRaises(ValueError):
                exporter.scan_file('README.md', b'contacto: privado@example.org')
            exporter.scan_file('README.md', b'contacto: public@example.org')
        finally:
            exporter.read_config_email = original
            exporter.PRIVATE_EMAILS.clear()
            exporter.PRIVATE_EMAILS.update(saved)

    def test_secrets_and_private_names(self):
        for value in [b'ghp' + b'_' + b'a' * 36, b'sk' + b'-' + b'a' * 32,
                      b'AK' + b'IA' + b'A' * 16,
                      b'-----BEGI' + b'N ' + b'RSA PRIVATE KEY-----']:
            with self.assertRaises(ValueError):
                exporter.scan_file('app/lib/a.dart', value)
        for name in ['.env', '.env.dev', 'key.properties',
                     'signing.jks', 'key.keystore', 'release.apk',
                     'CLAUDE.md', 'docs/SPEC.md', 'docs/qa/T01.md']:
            with self.subTest(name=name):
                with self.assertRaises(ValueError):
                    exporter.scan_file(name, b'innocent')

    def test_secret_markers_and_internal_references(self):
        for value in [b'ghp' + b'_', b'github_pat' + b'_', b'AI' + b'za',
                      b'iam.' + b'gserviceaccount.com', b'BEGI' + b'N ' + b'PRIVATE KEY',
                      b'gmail' + b'.com', b'clave' + b's', b'.ag' + b'ents',
                      b'dele' + b'gate feature export', b'heavy' + b'.sh']:
            with self.subTest(value=value), self.assertRaises(ValueError):
                exporter.scan_file('README.md', value)

    def test_app_framework_identifiers_are_allowed_in_context(self):
        exporter.scan_file('app/lib/ui/app.dart', b'AppL10n.' + b'dele' + b'gate,')
        exporter.scan_file('app/lib/l10n/app_localizations.dart',
                           b'/// Returns a list of localizations delegates containing this '
                           b'dele' + b'gate along with the default ones.')
        exporter.scan_file('app/ios/Runner/FavoritesBackupFiles.swift',
                           b'picker.presentationController?.' + b'dele' + b'gate = self')
        with self.assertRaises(ValueError):
            exporter.scan_file('app/lib/ui/app.dart', b'// run ' + b'dele' + b'gate now')
        with self.assertRaises(ValueError):
            exporter.scan_file('app/test/engine/a_test.dart', b'sk' + b'-' + b'a' * 40)

    def test_internal_script_names_are_rejected_after_an_underscore(self):
        # The literals are split: the exporter scans this very file too.
        for value in [b'sh tool/run_' + b'dele' + b'gate.sh', b'dele' + b'gate_out',
                      b'my_' + b'dele' + b'gate', b'/dele' + b'gate/', b'-dele' + b'gate.']:
            with self.subTest(value=value), self.assertRaisesRegex(ValueError, 'Referencia interna'):
                exporter.scan_file('app/lib/a.dart', value)
        with self.assertRaisesRegex(ValueError, 'Referencia interna'):
            exporter.scan_file('tool/run_' + 'dele' + 'gate.sh', b'innocent')
        # Longer words and the Flutter and UIKit uses stay allowed.
        exporter.scan_file('app/lib/a.dart', b'Slidingdele' + b'gates')
        exporter.scan_file('app/lib/ui/app.dart', b'GlobalMaterialLocalizations.' + b'dele' + b'gate,')
        exporter.scan_file('app/lib/ui/screens/favorites_screen.dart',
                           b'dele' + b'gate: SliverChildBuilderDelegate(')
        exporter.scan_file('app/ios/Runner/FavoritesBackupFiles.swift',
                           b'picker.' + b'dele' + b'gate = self')
        # The Flutter sliver builder is fine in any Dart screen, never outside Dart.
        exporter.scan_file('app/lib/ui/other.dart', b'dele' + b'gate: SliverChildBuilderDelegate(')
        with self.assertRaises(ValueError):
            exporter.scan_file('docs/other.md', b'dele' + b'gate: SliverChildBuilderDelegate(')

    def test_new_secret_patterns_are_rejected(self):
        # The literals are split: the exporter scans this very file too.
        for value in [b'AI' + b'za' + b'0' * 35, b'sk' + b'_live_' + b'a' * 24,
                      b'xox' + b'b-1234-5678-abcdef', b'appl' + b'_' + b'A' * 24,
                      b'goog' + b'_' + b'a' * 24,
                      b'eyJhbGciOiJIUzI1NiJ9' + b'.' + b'eyJzdWIiOiIxIn0' + b'.abc',
                      b'store' + b'Password = hunter2', b'key' + b'Password=hunter2']:
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    exporter.scan_file('app/lib/a.dart', value)

    def test_password_assignments_in_json_gradle_and_groovy(self):
        # The literals are split: the exporter scans this very file too.
        for value in [b'{"store' + b'Password": "synthetic"}',
                      b'{"key' + b'Password":"synthetic"}',
                      b'key' + b"Password 'synthetic'",
                      b'key' + b'Password = "synthetic"',
                      b'store' + b'Password=synthetic',
                      b'store' + b'Password: synthetic',
                      b'key' + b'Password("synthetic")']:
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    exporter.scan_file('app/lib/a.dart', value)
        # The name of the field on its own is not a password.
        exporter.scan_file('app/lib/a.dart', b'el campo store' + b'Password se guarda cifrado')
        exporter.scan_file('app/lib/a.dart', b'`store' + b'Password` y `key' + b'Password`')

    def test_password_with_properties_and_json_separators(self):
        # The literals are split: the exporter scans this very file too.
        for value in [b'store' + b'Password hunter2',
                      b'key' + b'Password\thunter2',
                      b'store' + b'Password   hunter2\n',
                      b'store' + b'Password \\\n    hunter2',
                      b'{"key' + b'Password"\n: "synthetic"}',
                      b'{"store' + b'Password"\r\n    :"synthetic"}',
                      b'{"key' + b'Password"  \n\t: 1}',
                      # An unquoted value may start with any character.
                      b'store' + b'Password ;example', b'key' + b'Password ,example',
                      b'store' + b'Password ]example', b'key' + b'Password }example',
                      b'store' + b'Password )example', b'  key' + b'Password\t;example\n']:
            with self.subTest(value=value), self.assertRaisesRegex(ValueError, 'Posible secreto'):
                exporter.scan_file('app/assets/signing.properties', value)
        # A name that is only mentioned, or read by key, is not a password.
        exporter.scan_file('app/lib/a.dart', b'getProperty("store' + b'Password")')
        exporter.scan_file('app/lib/a.dart', b'`store' + b'Password`, `key' + b'Password`.')
        exporter.scan_file('app/lib/a.dart', b'store' + b'Password\n')
        # In prose the field is only named, even when a word follows it.
        exporter.scan_file('app/lib/a.dart', b'the store' + b'Password value is read from a file')

    def test_gradle_exception_stays_limited_to_the_signing_block(self):
        name = 'app/android/app/build.gradle.kts'
        lookup = b'file(keyProps.getProperty("passwordFile")).readText().trim()'
        block = (
            b'create("upload") {\n    val pass = ' + lookup + b'\n'
            b'    storeFile = file(keyProps.getProperty("storeFile"))\n'
            b'    store' + b'Password = pass\n'
            b'    keyAlias = keyProps.getProperty("keyAlias")\n'
            b'    key' + b'Password = pass\n}\n'
        )
        exporter.scan_file(name, block)
        for extra in [b'store' + b'Password hunter2\n', b'key' + b'Password ;example\n', b'{"key' + b'Password"\n: "x"}\n']:
            with self.subTest(extra=extra), self.assertRaisesRegex(ValueError, 'Posible secreto'):
                exporter.scan_file(name, block + extra)

    def test_signing_requires_pastelia_password_file_lookup(self):
        name = 'app/android/app/build.gradle.kts'
        lookup = b'file(keyProps.getProperty("passwordFile")).readText().trim()'
        block = (
            b'create("upload") {\n    val pass = ' + lookup + b'\n'
            b'    storeFile = file(keyProps.getProperty("storeFile"))\n'
            b'    store' + b'Password = pass\n'
            b'    keyAlias = keyProps.getProperty("keyAlias")\n'
            b'    key' + b'Password = pass\n}\n'
        )
        exporter.scan_file(name, block)
        exporter.scan_file(name, block.replace(b'\n', b'\r\n'))
        with self.assertRaisesRegex(ValueError, 'Posible secreto'):
            exporter.scan_file('app/lib/a.dart', block)
        for value in [block.replace(lookup, b'"synthetic"'),
                      block.replace(b'pass\n}', b'pass\n        ?: "synthetic"\n}'),
                      b'store' + b'Password = pass',
                      b'store' + b'Password = keyProperties.getProperty("store' + b'Password")',
                      b'store' + b'Password = releaseStore' + b'Password',
                      b'key' + b'Password = releaseKey' + b'Password']:
            with self.subTest(value=value), self.assertRaisesRegex(ValueError, 'Posible secreto'):
                exporter.scan_file(name, value)

    def test_jwt_variants_are_rejected(self):
        # The literals are split: the exporter scans this very file too.
        for value in [b'eyJ' + b'hbGciOiJIUzI1NiJ9.e30.sig',
                      b'eyJ' + b'hbGciOiJIUzI1NiJ9.e30.',
                      b'eyJ' + b'hbGciOiJIUzI1NiJ9.e30']:
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    exporter.scan_file('app/lib/a.dart', value)
        # A dotted name or a bare fragment is not a token.
        exporter.scan_file('app/lib/a.dart', b'com.example.inklab')
        exporter.scan_file('app/lib/a.dart', b'eyJ')

    def test_forbidden_names_and_extensions(self):
        for name in ['keystore.p8', 'certificate.p12', 'private.pem',
                     'private.key', 'app.mobileprovision',
                     'google-services.json', 'GoogleService-Info.plist',
                     'local.properties', 'production.env',
                     'secrets.json', 'secrets.yaml']:
            with self.subTest(name=name):
                with self.assertRaises(ValueError):
                    exporter.scan_file(name, b'innocent')
        exporter.scan_file('lib/config.dart', b'innocent')

    def test_files_named_only_as_a_private_extension_are_forbidden(self):
        # `PurePosixPath('.pem').suffix` is empty: the name itself must match.
        for name in ['app/assets/.pem', 'app/assets/.PEM', 'app/.key', 'a/.p12/b.txt',
                     'app/android/.jks', 'x/.mobileprovision']:
            with self.subTest(name=name):
                self.assertTrue(exporter.forbidden(name))
                with self.assertRaisesRegex(ValueError, 'Fichero prohibido'):
                    exporter.scan_file(name, b'innocent')
        for name in ['app/assets/pem.txt', 'app/assets/my.pem.txt', 'docs/keys.md', 'lib/config.dart']:
            with self.subTest(name=name):
                self.assertFalse(exporter.forbidden(name))

    def test_binary_locations(self):
        png = b'\x89PNG\r\n\x1a\n\x00'
        zip_header = b'PK\x03\x04\x00\x00'
        for name in ['app/ios/Runner/Assets.xcassets/AppIcon.appiconset/i.png',
                     'app/android/app/src/main/res/mipmap-hdpi/ic_launcher.png',
                     'docs/readme/01.png']:
            exporter.scan_file(name, png)
        exporter.scan_file('app/assets/fonts/font.ttf', b'\x00\x01\x00\x00')
        exporter.scan_file('app/assets/fonts/font.otf', b'OTTO\x00')
        exporter.scan_file('app/test/fixture.jpg', b'\xff\xd8\xff\x00')
        exporter.scan_file('web/assets/example.webp', b'RIFF\x00\x00\x00\x00WEBP')
        for name, value in [('app/assets/archive.zip', zip_header),
                            ('app/test/fixture.png', zip_header),
                            ('app/test/fixture.bin', png),
                            ('app/android/app/src/main/res/raw/x.png', png),
                            ('fastlane/metadata/android/en-US/title.txt', png)]:
            with self.subTest(name=name), self.assertRaisesRegex(ValueError, 'Binario'):
                exporter.scan_file(name, value)

    def test_internal_documents_are_forbidden(self):
        for name in ['.handoff.md', 'AGENTS.md', 'CLAUDE.md', '.mcp.json',
                     '.impeccable/preferences', 'release.json', 'store/notes.md',
                     'qa/report.md', 'docs/QA/report.md', 'docs/revisiones/01.md',
                     'docs/investigacion/report.md', 'docs/PLAN-sample.md', 'docs/PLAN-sample.txt',
                     'docs/PLAN-sample/notes.txt', 'docs/spec.md',
                     'docs/prototipo/report.md', 'app/android/app-release.aab',
                     'tool/' + 'dele' + 'gate-out-test/log.txt']:
            with self.subTest(name=name), self.assertRaises(ValueError):
                exporter.scan_file(name, b'innocent')
        for name in ['docs/ARCHITECTURE.md', 'docs/RELEASING.md', 'docs/privacy.md',
                     'docs/legal/politica-privacidad.md']:
            exporter.scan_file(name, b'innocent')


class GitEnvironmentTest(unittest.TestCase):
    """Git may not use the network, not even to fetch an object that is missing."""

    def test_environment_blocks_every_transport(self):
        env = exporter.GIT_ENV
        self.assertEqual(env['GIT_ALLOW_PROTOCOL'], '')
        self.assertEqual(env['GIT_NO_LAZY_FETCH'], '1')
        self.assertEqual(env['GIT_TERMINAL_PROMPT'], '0')
        pairs = {env[f'GIT_CONFIG_KEY_{i}']: env[f'GIT_CONFIG_VALUE_{i}']
                 for i in range(int(env['GIT_CONFIG_COUNT']))}
        self.assertEqual(pairs['protocol.allow'], 'never')
        self.assertEqual(len(pairs), int(env['GIT_CONFIG_COUNT']))

    def test_a_missing_object_is_an_error_and_is_not_downloaded(self):
        with tempfile.TemporaryDirectory(prefix='pastelia-partial-test-') as temporary:
            base = Path(temporary)
            plain = {k: v for k, v in os.environ.items() if not k.startswith('GIT_')}
            plain.update(GIT_CONFIG_NOSYSTEM='1', GIT_CONFIG_GLOBAL=os.devnull,
                         GIT_AUTHOR_NAME='Test', GIT_AUTHOR_EMAIL='test@example.org',
                         GIT_COMMITTER_NAME='Test', GIT_COMMITTER_EMAIL='test@example.org')

            def git(*args, cwd, env=plain):
                return subprocess.check_output(['git', *args], cwd=cwd, env=env, stderr=subprocess.PIPE)

            origin = base / 'origin'
            origin.mkdir()
            git('init', '--quiet', '--initial-branch=main', cwd=origin)
            git('config', 'uploadpack.allowFilter', 'true', cwd=origin)
            git('config', 'uploadpack.allowAnySHA1InWant', 'true', cwd=origin)
            (origin / 'lib.txt').write_text('only in the remote\n', encoding='utf-8')
            git('add', '--all', cwd=origin)
            git('-c', 'commit.gpgSign=false', 'commit', '--quiet', '-m', 'One', cwd=origin)
            blob = git('rev-parse', 'HEAD:lib.txt', cwd=origin).decode().strip()
            partial = base / 'partial'
            git('clone', '--quiet', '--no-checkout', '--filter=blob:none', origin.as_uri(),
                str(partial), cwd=base)
            absent = dict(plain, GIT_NO_LAZY_FETCH='1')

            def present():
                return subprocess.run(['git', 'cat-file', '-e', blob], cwd=partial, env=absent,
                                      capture_output=True).returncode == 0

            self.assertFalse(present())
            guarded = dict(exporter.GIT_ENV)
            count = int(guarded['GIT_CONFIG_COUNT'])
            guarded.update(GIT_CONFIG_COUNT=str(count + 1),
                           **{f'GIT_CONFIG_KEY_{count}': 'safe.directory',
                              f'GIT_CONFIG_VALUE_{count}': str(partial)})
            with self.assertRaises(subprocess.CalledProcessError):
                exporter.git('cat-file', '-p', blob, cwd=partial, env=guarded)
            self.assertFalse(present())
            # Sanity check: the same environment without the three guards downloads it.
            open_env = {k: v for k, v in guarded.items()
                        if k not in ('GIT_ALLOW_PROTOCOL', 'GIT_NO_LAZY_FETCH')}
            open_env['GIT_CONFIG_VALUE_6'] = 'always'
            self.assertEqual(git('cat-file', '-p', blob, cwd=partial, env=open_env).strip(),
                             b'only in the remote')
            self.assertTrue(present())


class ExportTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='pastelia-publish-test-')
        self.addCleanup(self.temporary.cleanup)
        self.base = Path(self.temporary.name)
        self.source = self.base / 'source with spaces'
        (self.source / 'tool/publish').mkdir(parents=True)
        for name in ['export_public.sh', 'export_public.py']:
            shutil.copyfile(HERE / name, self.source / 'tool/publish' / name)
        self.policy = self.source / 'tool/publish/allowlist.txt'
        self.policy.write_text('lib/*\napp/pubspec.yaml\nREADME.md\n.gitattributes\n', encoding='utf-8')
        (self.source / 'lib').mkdir()
        (self.source / 'app').mkdir()
        (self.source / 'lib/notes.txt').write_text('public notes\n', encoding='utf-8')
        (self.source / 'app/pubspec.yaml').write_text('name: fixture\n', encoding='utf-8')
        (self.source / 'README.md').write_text('Public text\n', encoding='utf-8')
        (self.source / 'private.md').write_text('Excluded research\n', encoding='utf-8')
        self.env = dict(exporter.GIT_ENV, GIT_AUTHOR_NAME='Test', GIT_AUTHOR_EMAIL='test@example.org',
                        GIT_COMMITTER_NAME='Test', GIT_COMMITTER_EMAIL='test@example.org',
                        PUBLIC_AUTHOR_NAME='Other Author', PUBLIC_AUTHOR_EMAIL='other@example.org')
        self.git('init', '--quiet', '--initial-branch=main', '--template=')
        # The exporter reads the author email from Git at runtime: fix it here.
        self.git('config', 'user.email', 'autor@example.org')
        self.commit()
        self.destination = self.base / 'public with spaces'

    def git(self, *args, cwd=None):
        return subprocess.check_output(['git', *args], cwd=cwd or self.source,
                                       env=self.env, stderr=subprocess.PIPE)

    def commit(self):
        self.git('add', '--all')
        self.git('-c', 'commit.gpgSign=false', 'commit', '--quiet', '-m', 'Private development')

    def run_export(self, revision='HEAD', shell=False):
        entry = self.source / 'tool/publish' / ('export_public.sh' if shell else 'export_public.py')
        command = ['sh'] if shell else [sys.executable, '-B']
        return subprocess.run([*command, str(entry), revision, str(self.destination)],
                              env=dict(self.env, PUBLIC_PYTHON=sys.executable), capture_output=True)

    def test_committed_bytes_only_single_commit_no_remote(self):
        (self.source / 'README.md').write_text('Uncommitted private text', encoding='utf-8')
        result = self.run_export(shell=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual((self.destination / 'README.md').read_text(), 'Public text\n')
        self.assertFalse((self.destination / 'private.md').exists())
        self.assertEqual(self.git('rev-list', '--count', 'HEAD', cwd=self.destination).strip(), b'1')
        self.assertEqual(self.git('remote', cwd=self.destination), b'')
        self.assertEqual(self.git('show', '-s', '--format=%an <%ae>|%cn <%ce>', cwd=self.destination).strip(),
                         b'Daniel Mont Ferrandiz <dev@mainshai.com>|Daniel Mont Ferrandiz <dev@mainshai.com>')
        self.assertEqual(self.git('status', '--porcelain', cwd=self.destination), b'')

    def test_nonempty_destination_is_untouched(self):
        self.destination.mkdir()
        marker = self.destination / '.hidden'
        marker.write_text('keep', encoding='utf-8')
        result = self.run_export()
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(list(self.destination.iterdir()), [marker])
        self.assertEqual(marker.read_text(), 'keep')

    def test_identity_title_and_existing_empty_destination(self):
        self.env.pop('PUBLIC_AUTHOR_NAME')
        self.env.pop('PUBLIC_AUTHOR_EMAIL')
        self.destination.mkdir()
        result = self.run_export()
        self.assertEqual(result.returncode, 0, result.stderr)
        identity = self.git('show', '-s', '--format=%an <%ae>|%cn <%ce>|%s', cwd=self.destination)
        self.assertEqual(identity.decode('utf-8').strip(),
                         'Daniel Mont Ferrandiz <dev@mainshai.com>|'
                         'Daniel Mont Ferrandiz <dev@mainshai.com>|Initial public release of Pastelia')

    def test_failure_leaves_empty_destination(self):
        (self.source / 'lib/leak.dart').write_text('sk' + '-' + 'a' * 32, encoding='utf-8')
        self.commit()
        result = self.run_export()
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn(b'a' * 32, result.stderr)
        self.assertEqual(list(self.destination.iterdir()), [])

    def test_forbidden_path_cannot_be_enabled_by_allowlist(self):
        (self.source / 'docs').mkdir()
        (self.source / 'docs/PLAN-sample.txt').write_text('private', encoding='utf-8')
        self.commit()
        self.policy.write_text('app/*\ndocs/*\n', encoding='utf-8')
        self.assertNotEqual(self.run_export().returncode, 0)
        self.assertFalse(self.destination.exists())

    def test_public_allowlist_keeps_only_the_requested_assets(self):
        shutil.copyfile(HERE / 'allowlist.txt', self.policy)
        included = [
            'docs/readme/header.png', 'docs/readme/01-d-example.png', 'docs/legal/privacy.md',
            'docs/store/brand/icon.svg', 'docs/store/brand/icon-mono.svg',
            'docs/store/brand/build.py', 'docs/store/brand/render_brand_test.dart',
            'fastlane/metadata/android/en-US/changelogs/1.txt', 'fastlane/metadata/ios/review_notes.txt',
            'web/index.html', '.maestro/flow.yaml', 'tool/publish/helper.txt',
        ]
        excluded = [
            'docs/store/brand/renders/card-01.png', 'docs/store/ios/screenshot.png',
            'docs/diseno/sketch.png', 'fastlane/metadata/android/shots-manifest.json',
            'fastlane/metadata/android/en-US/images/notes.txt', 'fastlane/metadata/ios/asset.jpg',
        ]
        for name in included + excluded:
            path = self.source / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text('fixture\n', encoding='utf-8')
        self.commit()
        result = self.run_export()
        self.assertEqual(result.returncode, 0, result.stderr)
        tracked = set(self.git('ls-files', cwd=self.destination).decode().splitlines())
        self.assertTrue(set(included) <= tracked)
        self.assertTrue(tracked.isdisjoint(excluded))

    def test_no_old_history_is_inherited(self):
        (self.source / 'README.md').write_text('Second version\n', encoding='utf-8')
        self.commit()
        result = self.run_export()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.git('rev-list', '--count', 'HEAD', cwd=self.source).strip(), b'2')
        self.assertEqual(self.git('rev-list', '--count', '--all', cwd=self.destination).strip(), b'1')

    def test_the_author_email_is_read_from_git_at_runtime(self):
        # The exporter takes the email from the repository, never from the code.
        (self.source / 'lib/contacto.dart').write_text(
            'const correo = "autor@example.org";\n', encoding='utf-8')
        self.commit()
        result = self.run_export()
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(list(self.destination.iterdir()), [])

    def test_export_attributes_are_rejected(self):
        # Only an attribute that is active on an exported file is refused.
        for attribute in ['export-subst', 'export-ignore']:
            with self.subTest(attribute=attribute):
                (self.source / '.gitattributes').write_text(
                    f'app/pubspec.yaml {attribute}\n', encoding='utf-8')
                self.commit()
                result = self.run_export()
                self.assertNotEqual(result.returncode, 0)
                self.assertFalse(self.destination.exists())
                (self.source / '.gitattributes').unlink()
                self.commit()

    def test_disabled_and_commented_export_attributes_are_allowed(self):
        # A disabled attribute and a commented line change nothing.
        for index, line in enumerate(['app/pubspec.yaml -export-ignore\n',
                                      '# app/pubspec.yaml export-ignore\n',
                                      '*.dart export-subst\n']):
            with self.subTest(line=line):
                (self.source / '.gitattributes').write_text(line, encoding='utf-8')
                self.commit()
                # A new destination for every case: the exported one is a
                # repository with read-only objects.
                self.destination = self.base / f'public {index}'
                result = self.run_export()
                self.assertEqual(result.returncode, 0, result.stderr)

    def test_repository_attributes_are_applied(self):
        # `$GIT_DIR/info/attributes` is not versioned, but Git applies it.
        info = self.source / '.git' / 'info'
        info.mkdir(parents=True, exist_ok=True)
        (info / 'attributes').write_text(
            'app/pubspec.yaml export-subst\n', encoding='utf-8')
        result = self.run_export()
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(self.destination.exists())

    def test_exported_bytes_are_the_bytes_of_the_commit(self):
        result = self.run_export()
        self.assertEqual(result.returncode, 0, result.stderr)
        commit = self.git('rev-parse', 'HEAD').decode().strip()
        saved = exporter.ROOT
        exporter.ROOT = self.source
        try:
            exporter.verify_committed_bytes(commit, self.destination, ['README.md'])
            # A copy that does not match the blob is refused.
            (self.destination / 'README.md').write_text('Changed\n', encoding='utf-8')
            with self.assertRaises(ValueError):
                exporter.verify_committed_bytes(commit, self.destination, ['README.md'])
        finally:
            exporter.ROOT = saved

    def test_line_ending_conversion_is_allowed(self):
        # `git archive` converts the line endings of a batch file: the exported
        # bytes differ from the blob and that difference is allowed.
        (self.source / '.gitattributes').write_text(
            '*.bat text eol=crlf\n', encoding='utf-8')
        (self.source / 'lib' / 'run.bat').write_text('echo hola\n', encoding='utf-8')
        self.commit()
        result = self.run_export()
        self.assertEqual(result.returncode, 0, result.stderr)
        exported = (self.destination / 'lib' / 'run.bat').read_bytes()
        self.assertIn(b'\r\n', exported)
        self.assertNotEqual(exported, self.git('cat-file', 'blob', 'HEAD:lib/run.bat'))

    def test_index_blob_must_match_source_even_when_git_normalizes_text(self):
        (self.source / '.gitattributes').write_text('lib/notes.txt text\n', encoding='utf-8')
        self.commit()
        process = subprocess.run(['git', 'hash-object', '-w', '--no-filters', '--stdin'],
                                 input=b'non-normalized notes\r\n', cwd=self.source, env=self.env,
                                 capture_output=True, check=True)
        self.git('update-index', '--cacheinfo', '100644', process.stdout.decode().strip(), 'lib/notes.txt')
        self.git('-c', 'commit.gpgSign=false', 'commit', '--quiet', '-m', 'Non-normalized text')
        result = self.run_export()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b'blob o modo del', result.stderr)
        self.assertEqual(list(self.destination.iterdir()), [])

    def test_symlink_mode_is_rejected_before_archive(self):
        # Build a Git symlink without requiring Windows symlink privileges.
        process = subprocess.run(['git', 'hash-object', '-w', '--stdin'], input=b'../private.md',
                                 cwd=self.source, env=self.env, capture_output=True, check=True)
        self.git('update-index', '--add', '--cacheinfo', '120000', process.stdout.decode().strip(), 'lib/link')
        self.git('-c', 'commit.gpgSign=false', 'commit', '--quiet', '-m', 'Link')
        result = self.run_export()
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse(self.destination.exists())

    def test_invalid_revision_and_source_destination(self):
        self.assertNotEqual(self.run_export('--all').returncode, 0)
        self.destination = self.source / 'export'
        self.assertNotEqual(self.run_export().returncode, 0)


if __name__ == '__main__':
    unittest.main()
