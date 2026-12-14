"""Tests for the update mode. All repositories live in temporary directories; no network."""


import importlib.util
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest


HERE = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location('pastelia_updater', HERE / 'update_public.py')
updater = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(updater)
PUBLIC_URL = 'https://github.com/dferrandizmont/pastelia.git'
CHANGELOG = (
    '# Changelog\n\n## Unreleased\n\n- Pending thing.\n\n'
    '## 0.4.0 · 2026-11-01\n\nIntro paragraph that is not a bullet.\n\n'
    '- First change that is long\n  and wraps onto a second line.\n- Second change.\n\n'
    '## 0.3.1 · 2026-10-29\n\n- Old change.\n'
)
CHANGELOG_ES = '# Registro de cambios\n\n## 0.4.0 · 2026-11-01\n\n- Primer cambio, en español.\n'


class UpdateTest(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='pastelia-update-test-')
        self.addCleanup(self.temporary.cleanup)
        self.base = Path(self.temporary.name)
        self.source = self.base / 'source with spaces'
        (self.source / 'tool/publish').mkdir(parents=True)
        for name in ['export_public.py', 'update_public.py', 'update_public.sh']:
            shutil.copyfile(HERE / name, self.source / 'tool/publish' / name)
        (self.source / 'tool/publish/allowlist.txt').write_text(
            'lib/*\napp/pubspec.yaml\nREADME.md\nCHANGELOG.md\nCHANGELOG.es.md\n.gitattributes\n', encoding='utf-8')
        (self.source / 'lib').mkdir()
        (self.source / 'app').mkdir()
        (self.source / 'lib/a.txt').write_text('alpha\n', encoding='utf-8')
        (self.source / 'lib/old.txt').write_text('to be removed\n', encoding='utf-8')
        (self.source / 'app/pubspec.yaml').write_text('name: fixture\n', encoding='utf-8')
        (self.source / 'README.md').write_text('Public text\n', encoding='utf-8')
        (self.source / 'CHANGELOG.md').write_text(CHANGELOG, encoding='utf-8')
        (self.source / 'CHANGELOG.es.md').write_text(CHANGELOG_ES, encoding='utf-8')
        (self.source / 'private.md').write_text('Excluded research\n', encoding='utf-8')
        self.env = dict(
            {k: v for k, v in os.environ.items() if not k.startswith('GIT_')},
            GIT_CONFIG_NOSYSTEM='1', GIT_CONFIG_GLOBAL=os.devnull,
            GIT_AUTHOR_NAME='Test', GIT_AUTHOR_EMAIL='test@example.org',
            GIT_COMMITTER_NAME='Test', GIT_COMMITTER_EMAIL='test@example.org')
        self.git('init', '--quiet', '--initial-branch=main', '--template=')
        self.git('config', 'user.email', 'autor@example.org')
        self.commit_source()
        # The public repository: first release exported with the exporter, then cloned.
        first = self.base / 'public-first'
        result = subprocess.run(
            [sys.executable, '-B', str(self.source / 'tool/publish/export_public.py'), 'HEAD', str(first)],
            env=self.env, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.clone = self.base / 'public clone'
        self.git('clone', '--quiet', '--template=', str(first), str(self.clone), cwd=self.base)
        self.git('remote', 'set-url', 'origin', PUBLIC_URL, cwd=self.clone)
        self.git('config', 'user.email', 'clon@example.org', cwd=self.clone)

    def git(self, *args, cwd=None):
        return subprocess.check_output(['git', *args], cwd=cwd or self.source,
                                       env=self.env, stderr=subprocess.PIPE)

    def commit_source(self):
        self.git('add', '--all')
        self.git('-c', 'commit.gpgSign=false', 'commit', '--quiet', '-m', 'Private development')

    def change_source(self):
        (self.source / 'lib/a.txt').write_text('alpha two\n', encoding='utf-8')
        (self.source / 'lib/new.txt').write_text('brand new\n', encoding='utf-8')
        (self.source / 'lib/old.txt').unlink()
        self.commit_source()

    def run_update(self, version='0.4.0', revision='HEAD', clone=None, shell=False, **env):
        entry = self.source / 'tool/publish' / ('update_public.sh' if shell else 'update_public.py')
        command = ['sh'] if shell else [sys.executable, '-B']
        return subprocess.run(
            [*command, str(entry), revision, str(clone or self.clone), version],
            env=dict(self.env, PUBLIC_PYTHON=sys.executable, **env), capture_output=True)

    def head(self, cwd=None):
        return self.git('rev-parse', 'HEAD', cwd=cwd or self.clone).strip()

    def test_adds_one_commit_with_changelog_body_and_public_identity(self):
        self.change_source()
        before = self.head()
        (self.source / 'README.md').write_text('Uncommitted private edit\n', encoding='utf-8')
        result = self.run_update(shell=True, PUBLIC_AUTHOR_NAME='Other Author',
                                 PUBLIC_AUTHOR_EMAIL='other@example.org')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.git('rev-list', '--count', f'{before.decode()}..HEAD', cwd=self.clone).strip(), b'1')
        self.assertEqual(self.git('rev-list', '--count', 'HEAD', cwd=self.clone).strip(), b'2')
        self.assertEqual(self.git('rev-parse', 'HEAD^', cwd=self.clone).strip(), before)
        message = self.git('log', '-1', '--format=%B', cwd=self.clone).decode()
        self.assertEqual(
            message.strip(),
            'Pastelia 0.4.0\n\n- First change that is long\n  and wraps onto a second line.\n- Second change.')
        identity = self.git('show', '-s', '--format=%an <%ae>|%cn <%ce>', cwd=self.clone).decode().strip()
        self.assertEqual(identity, 'Daniel Mont Ferrandiz <dev@mainshai.com>|Daniel Mont Ferrandiz <dev@mainshai.com>')
        tag = self.git('for-each-ref', 'refs/tags/v0.4.0',
                       '--format=%(objecttype)|%(taggername) %(taggeremail)|%(contents:subject)|%(*objectname)',
                       cwd=self.clone).decode().strip()
        self.assertEqual(tag, f'tag|Daniel Mont Ferrandiz <dev@mainshai.com>|Pastelia 0.4.0|{self.head().decode()}')
        self.assertEqual((self.clone / 'lib/a.txt').read_text(), 'alpha two\n')
        self.assertEqual((self.clone / 'lib/new.txt').read_text(), 'brand new\n')
        self.assertFalse((self.clone / 'lib/old.txt').exists())
        self.assertFalse((self.clone / 'private.md').exists())
        self.assertEqual((self.clone / 'README.md').read_text(), 'Public text\n')
        self.assertEqual(self.git('status', '--porcelain', '--ignored', cwd=self.clone), b'')
        self.assertEqual(self.git('remote', cwd=self.clone).strip(), b'origin')
        self.assertIn(b'lib/new.txt', self.git('ls-files', cwd=self.clone))

    def test_an_existing_tag_is_not_moved(self):
        self.git('tag', 'v0.4.0', cwd=self.clone)
        tagged = self.git('rev-parse', 'v0.4.0', cwd=self.clone)
        self.change_source()
        result = self.run_update()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn(b'ya exist', result.stdout)
        self.assertEqual(self.git('rev-parse', 'v0.4.0', cwd=self.clone), tagged)

    def private_commit(self, parent=True):
        """A commit in the clone whose author is the private identity, on no branch."""
        args = ['commit-tree', 'HEAD^{tree}', '-m', 'Private work']
        if parent:
            args[2:2] = ['-p', 'HEAD']
        env = dict(self.env, GIT_AUTHOR_EMAIL='autor@example.org', GIT_COMMITTER_EMAIL='autor@example.org')
        return subprocess.check_output(['git', *args], cwd=self.clone, env=env).decode().strip()

    def assert_clone_untouched(self, before, files=('lib/a.txt', 'lib/old.txt')):
        self.assertEqual(self.head(), before)
        self.assertEqual((self.clone / 'lib/a.txt').read_text(), 'alpha\n')
        self.assertEqual((self.clone / 'lib/old.txt').read_text(), 'to be removed\n')
        self.assertFalse((self.clone / 'lib/new.txt').exists())
        self.assertEqual(list(self.base.glob('.pastelia-update-*')), [])

    def test_pending_git_operations_are_refused(self):
        # A pending cherry-pick would make `git commit` keep the original author.
        self.change_source()
        before = self.head()
        private = self.private_commit()
        git_dir = self.clone / '.git'
        for name in ['CHERRY_PICK_HEAD', 'MERGE_HEAD', 'REVERT_HEAD', 'REBASE_HEAD']:
            with self.subTest(name=name):
                (git_dir / name).write_text(private + '\n', encoding='utf-8')
                result = self.run_update()
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(b'pendiente', result.stderr)
                self.assertIn(name.encode(), result.stderr)
                self.assertTrue((git_dir / name).exists())
                self.assert_clone_untouched(before)
                self.assertEqual(self.git('tag', '--list', cwd=self.clone), b'')
                (git_dir / name).unlink()
        for name in ['rebase-merge', 'rebase-apply', 'sequencer']:
            with self.subTest(name=name):
                (git_dir / name).mkdir()
                result = self.run_update()
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(b'pendiente', result.stderr)
                self.assert_clone_untouched(before)
                (git_dir / name).rmdir()
        self.assertEqual(self.run_update().returncode, 0)

    def test_the_new_commit_must_carry_the_public_identity(self):
        env = updater.clone_env(self.clone)
        updater.verify_identity(self.clone, env)  # the exported first commit is public
        cases = {
            'author': dict(GIT_AUTHOR_EMAIL='autor@example.org'),
            'committer': dict(GIT_COMMITTER_EMAIL='autor@example.org'),
            'name': dict(GIT_AUTHOR_NAME='Someone Else'),
        }
        for label, change in cases.items():
            with self.subTest(label=label):
                identity = updater.exporter.public_identity()
                identity.update(change)
                subprocess.check_call(
                    ['git', '-c', 'commit.gpgSign=false', 'commit', '--quiet', '--allow-empty', '-m', label],
                    cwd=self.clone, env=dict(self.env, **identity))
                with self.assertRaisesRegex(ValueError, 'identidad pública'):
                    updater.verify_identity(self.clone, env)
                self.git('reset', '--quiet', '--hard', 'HEAD~1', cwd=self.clone)
        updater.verify_identity(self.clone, env)

    def test_an_existing_tag_outside_the_public_history_is_refused(self):
        self.change_source()
        before = self.head()
        private = self.private_commit()
        tree = self.git('rev-parse', 'HEAD^{tree}', cwd=self.clone).decode().strip()
        cases = {
            'lightweight': lambda: self.git('tag', 'v0.4.0', private, cwd=self.clone),
            'annotated': lambda: self.git('tag', '-a', '-m', 'private', 'v0.4.0', private, cwd=self.clone),
            'orphan root': lambda: self.git('tag', 'v0.4.0', self.private_commit(parent=False), cwd=self.clone),
            'not a commit': lambda: self.git('tag', 'v0.4.0', tree, cwd=self.clone),
        }
        for label, create in cases.items():
            with self.subTest(label=label):
                create()
                tagged = self.git('rev-parse', 'refs/tags/v0.4.0', cwd=self.clone)
                result = self.run_update()
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(b'etiqueta v0.4.0', result.stderr)
                self.assertEqual(self.git('rev-parse', 'refs/tags/v0.4.0', cwd=self.clone), tagged)
                self.assert_clone_untouched(before)
                self.git('tag', '-d', 'v0.4.0', cwd=self.clone)
        # A tag on an older public commit is accepted and not moved.
        self.git('tag', '-a', '-m', 'public', 'v0.4.0', 'HEAD', cwd=self.clone)
        tagged = self.git('rev-parse', 'refs/tags/v0.4.0', cwd=self.clone)
        self.assertEqual(self.run_update().returncode, 0)
        self.assertEqual(self.git('rev-parse', 'refs/tags/v0.4.0', cwd=self.clone), tagged)

    def run_hooked(self, hook, version='0.4.0'):
        """Run the update of the temporary source with `hook` applied to the module.

        `hook` is Python code that can use `u` (the update module) and `clone`.
        It is the only way to act in the middle of the preparation.
        """
        driver = (
            'import importlib.util, subprocess, sys\n'
            'from pathlib import Path\n'
            'spec = importlib.util.spec_from_file_location("u", sys.argv[1])\n'
            'u = importlib.util.module_from_spec(spec); spec.loader.exec_module(u)\n'
            'clone = Path(sys.argv[2])\n' + hook + '\n'
            'try:\n'
            '    u.update("HEAD", clone, sys.argv[3])\n'
            'except (ValueError, OSError) as error:\n'
            '    print("ERROR:", error, file=sys.stderr); sys.exit(1)\n')
        return subprocess.run(
            [sys.executable, '-B', '-c', driver, str(self.source / 'tool/publish/update_public.py'),
             str(self.clone), version],
            cwd=self.source, env=dict(self.env, PUBLIC_PYTHON=sys.executable), capture_output=True)

    def test_a_tag_that_moves_while_preparing_is_not_lost(self):
        # Two public commits: the tag starts on the older one and moves to the newer one.
        public = self.base / 'public-first'
        self.git('commit', '--quiet', '--allow-empty', '-m', 'Second public commit', cwd=public)
        self.git('fetch', '--quiet', str(public), 'main:refs/remotes/origin/main', cwd=self.clone)
        self.git('merge', '--quiet', '--ff-only', 'origin/main', cwd=self.clone)
        older = self.git('rev-parse', 'HEAD~1', cwd=self.clone).decode().strip()
        newer = self.head().decode()
        self.git('tag', 'v0.4.0', older, cwd=self.clone)
        self.change_source()
        hook = (
            'original = u.exporter.stage_files\n'
            'def moved(*args, **kwargs):\n'
            '    result = original(*args, **kwargs)\n'
            f'    subprocess.check_call(["git", "tag", "-f", "v0.4.0", "{newer}"], cwd=clone,\n'
            '                          stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)\n'
            '    return result\n'
            'u.exporter.stage_files = moved\n')
        result = self.run_hooked(hook)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(b'cambi', result.stderr)
        self.assertEqual(self.git('rev-parse', 'refs/tags/v0.4.0', cwd=self.clone).decode().strip(), newer)
        self.assert_clone_untouched(newer.encode())
        # Without the move the same update goes through and keeps the older tag.
        self.assertEqual(self.run_update().returncode, 0)
        self.assertEqual(self.git('rev-parse', 'refs/tags/v0.4.0', cwd=self.clone).decode().strip(), newer)

    def test_a_tag_that_moves_during_the_final_check_is_not_lost(self):
        public = self.base / 'public-first'
        self.git('commit', '--quiet', '--allow-empty', '-m', 'Second public commit', cwd=public)
        self.git('fetch', '--quiet', str(public), 'main:refs/remotes/origin/main', cwd=self.clone)
        self.git('merge', '--quiet', '--ff-only', 'origin/main', cwd=self.clone)
        older = self.git('rev-parse', 'HEAD~1', cwd=self.clone).decode().strip()
        newer = self.head().decode()
        self.git('tag', 'v0.4.0', older, cwd=self.clone)
        self.change_source()
        # Move the tag in the original right after it is set aside, before the swap.
        hook = (
            'import pathlib\n'
            'original_rename = pathlib.Path.rename\n'
            'def rename(self, target):\n'
            '    result = original_rename(self, target)\n'
            '    if pathlib.Path(target).name == "original":\n'
            f'        subprocess.check_call(["git", "tag", "-f", "v0.4.0", "{newer}"], cwd=str(target),\n'
            '                              stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)\n'
            '    return result\n'
            'pathlib.Path.rename = rename\n')
        result = self.run_hooked(hook)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(b'cambi', result.stderr)
        self.assertEqual(self.git('rev-parse', 'refs/tags/v0.4.0', cwd=self.clone).decode().strip(), newer)
        self.assert_clone_untouched(newer.encode())

    def test_a_wrong_identity_on_the_prepared_commit_aborts_the_update(self):
        self.change_source()
        before = self.head()
        hook = (
            'original = u.exporter.public_identity\n'
            'u.exporter.public_identity = lambda: dict(original(), GIT_AUTHOR_EMAIL="autor@example.org")\n')
        result = self.run_hooked(hook)
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn(b'identidad p', result.stderr)
        self.assert_clone_untouched(before)
        self.assertEqual(self.git('tag', '--list', cwd=self.clone), b'')
        # The same driver without the wrong identity succeeds, so the hook is what failed it.
        self.assertEqual(self.run_hooked('pass').returncode, 0)

    def test_the_new_tag_points_to_the_new_public_commit(self):
        self.change_source()
        self.assertEqual(self.run_update().returncode, 0)
        self.assertEqual(self.git('rev-parse', 'refs/tags/v0.4.0^{commit}', cwd=self.clone).strip(), self.head())
        parents = self.git('rev-list', '--parents', '-1', 'v0.4.0', cwd=self.clone).split()[1:]
        self.assertEqual(parents, [self.git('rev-parse', 'HEAD~1', cwd=self.clone).strip()])

    def test_index_flags_that_hide_edits_are_refused_and_bytes_kept(self):
        self.change_source()
        before = self.head()
        for flag, expected in [('--assume-unchanged', 'assume'), ('--skip-worktree', 'skip')]:
            with self.subTest(flag=flag):
                (self.clone / 'lib/a.txt').write_text('local edit, not committed\n', encoding='utf-8')
                edited = (self.clone / 'lib/a.txt').read_bytes()
                self.git('update-index', flag, 'lib/a.txt', cwd=self.clone)
                self.assertEqual(self.git('status', '--porcelain', cwd=self.clone), b'')
                index = (self.clone / '.git/index').read_bytes()
                result = self.run_update()
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(b'oculta cambios', result.stderr)
                self.assertEqual((self.clone / 'lib/a.txt').read_bytes(), edited)
                self.assertEqual((self.clone / '.git/index').read_bytes(), index)
                self.assertEqual(self.head(), before)
                self.assertEqual(self.git('tag', '--list', cwd=self.clone), b'')
                self.assertEqual(list(self.base.glob('.pastelia-update-*')), [])
                self.git('update-index', '--no-assume-unchanged', 'lib/a.txt', cwd=self.clone)
                self.git('update-index', '--no-skip-worktree', 'lib/a.txt', cwd=self.clone)
                self.git('reset', '--quiet', '--hard', cwd=self.clone)

    def test_a_missing_local_object_aborts_without_downloading(self):
        self.change_source()
        before = self.head()
        blob = self.git('rev-parse', 'HEAD:lib/old.txt', cwd=self.clone).decode().strip()
        loose = self.clone / '.git/objects' / blob[:2] / blob[2:]
        self.assertTrue(loose.is_file())
        os.chmod(loose, 0o666)
        loose.unlink()
        result = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b'Falta un objeto local', result.stderr)
        self.assertEqual(self.head(), before)
        self.assertEqual((self.clone / 'lib/a.txt').read_text(), 'alpha\n')
        self.assertFalse((self.clone / 'lib/new.txt').exists())
        self.assertEqual(list(self.base.glob('.pastelia-update-*')), [])

    def test_the_clone_environment_has_no_transport(self):
        env = updater.clone_env(self.clone)
        self.assertEqual(env['GIT_ALLOW_PROTOCOL'], '')
        self.assertEqual(env['GIT_NO_LAZY_FETCH'], '1')
        pairs = [(env[f'GIT_CONFIG_KEY_{i}'], env[f'GIT_CONFIG_VALUE_{i}'])
                 for i in range(int(env['GIT_CONFIG_COUNT']))]
        self.assertIn(('protocol.allow', 'never'), pairs)
        self.assertIn(('safe.directory', str(self.clone)), pairs)

    def test_public_history_is_preserved(self):
        self.change_source()
        first = self.head()
        self.assertEqual(self.run_update().returncode, 0)
        self.assertEqual(self.git('log', '--format=%s', cwd=self.clone).decode().split('\n')[:3],
                         ['Pastelia 0.4.0', 'Initial public release of Pastelia', ''])
        self.assertEqual(self.git('rev-parse', 'HEAD~1', cwd=self.clone).strip(), first)

    def test_uses_the_requested_commit_not_the_worktree(self):
        self.change_source()
        old = self.git('rev-parse', 'HEAD').decode().strip()
        (self.source / 'lib/a.txt').write_text('later\n', encoding='utf-8')
        self.commit_source()
        self.assertEqual(self.run_update(revision=old).returncode, 0)
        self.assertEqual((self.clone / 'lib/a.txt').read_text(), 'alpha two\n')

    def test_nothing_changed_is_refused_and_clone_untouched(self):
        before = self.head()
        result = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b'Nada ha cambiado', result.stderr)
        self.assertEqual(self.head(), before)
        self.assertEqual(self.git('status', '--porcelain', cwd=self.clone), b'')
        self.assertEqual((self.clone / 'lib/a.txt').read_text(), 'alpha\n')

    def test_local_changes_are_refused(self):
        self.change_source()
        for prepare in [lambda: (self.clone / 'README.md').write_text('edited\n', encoding='utf-8'),
                        lambda: (self.clone / 'extra.txt').write_text('new\n', encoding='utf-8')]:
            with self.subTest():
                prepare()
                result = self.run_update()
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(b'cambios locales', result.stderr)
                self.assertEqual(self.git('rev-list', '--count', 'HEAD', cwd=self.clone).strip(), b'1')
                self.git('checkout', '--', '.', cwd=self.clone)
                self.git('clean', '-fdq', cwd=self.clone)

    def test_staged_change_is_refused(self):
        self.change_source()
        (self.clone / 'README.md').write_text('staged\n', encoding='utf-8')
        self.git('add', 'README.md', cwd=self.clone)
        result = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual((self.clone / 'README.md').read_text(), 'staged\n')

    def test_wrong_remote_is_refused(self):
        self.change_source()
        for url in ['https://github.com/someone/pastelia.git', 'https://example.org/dferrandizmont/pastelia.git',
                    'https://github.com/dferrandizmont/pastelia-fork.git',
                    'https://github.com/dferrandizmont/cuadrante.git']:
            with self.subTest(url=url):
                self.git('remote', 'set-url', 'origin', url, cwd=self.clone)
                result = self.run_update()
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(b'remoto', result.stderr)
                self.assertEqual(self.git('rev-list', '--count', 'HEAD', cwd=self.clone).strip(), b'1')

    def test_accepted_remote_forms_and_missing_remote(self):
        for url in ['https://github.com/dferrandizmont/pastelia', 'git@github.com:dferrandizmont/pastelia.git',
                    'ssh://git@github.com/dferrandizmont/pastelia.git']:
            with self.subTest(url=url):
                self.git('remote', 'set-url', 'origin', url, cwd=self.clone)
                result = self.run_update()
                self.assertIn(b'Nada ha cambiado', result.stderr)
        self.git('remote', 'remove', 'origin', cwd=self.clone)
        self.assertNotEqual(self.run_update().returncode, 0)

    def test_second_remote_must_also_match(self):
        self.change_source()
        self.git('remote', 'add', 'other', 'https://example.org/x.git', cwd=self.clone)
        result = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b'remoto', result.stderr)

    def test_clone_behind_origin_is_refused(self):
        self.change_source()
        self.git('commit', '--quiet', '--allow-empty', '-m', 'Remote work', cwd=self.base / 'public-first')
        self.git('fetch', '--quiet', str(self.base / 'public-first'), 'main:refs/remotes/origin/main', cwd=self.clone)
        result = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b'al d', result.stderr)

    def test_missing_origin_main_is_refused(self):
        self.change_source()
        before = self.head()
        self.git('update-ref', '-d', 'refs/remotes/origin/main', cwd=self.clone)
        result = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b'Falta la referencia', result.stderr)
        self.assertEqual(self.head(), before)
        self.assertEqual((self.clone / 'lib/a.txt').read_text(), 'alpha\n')

    def test_clone_with_extra_local_commit_is_refused(self):
        self.change_source()
        self.git('commit', '--quiet', '--allow-empty', '-m', 'Unpublished work', cwd=self.clone)
        before = self.head()
        result = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b'commits locales adicionales', result.stderr)
        self.assertEqual(self.head(), before)
        self.assertEqual((self.clone / 'lib/a.txt').read_text(), 'alpha\n')

    def test_existing_index_lock_leaves_clone_untouched(self):
        self.change_source()
        before = self.head()
        index = (self.clone / '.git/index').read_bytes()
        lock = self.clone / '.git/index.lock'
        lock.write_bytes(b'held by Git')
        result = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b'index.lock', result.stderr)
        self.assertEqual(lock.read_bytes(), b'held by Git')
        self.assertEqual((self.clone / '.git/index').read_bytes(), index)
        self.assertEqual(self.head(), before)
        self.assertEqual((self.clone / 'lib/a.txt').read_text(), 'alpha\n')
        self.assertEqual((self.clone / 'lib/old.txt').read_text(), 'to be removed\n')
        self.assertFalse((self.clone / 'lib/new.txt').exists())
        self.assertEqual(self.git('tag', '--list', cwd=self.clone), b'')

    def test_clean_filter_cannot_change_a_staged_blob(self):
        self.change_source()
        before = self.head()
        info = self.clone / '.git/info'
        info.mkdir(exist_ok=True)
        (info / 'attributes').write_text('lib/new.txt filter=synthetic\n', encoding='utf-8')
        self.git('config', 'filter.synthetic.clean', 'sed s/brand/replaced/', cwd=self.clone)
        result = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b'blob o modo del', result.stderr)
        self.assertEqual(self.head(), before)
        self.assertEqual(self.git('status', '--porcelain', cwd=self.clone), b'')
        self.assertEqual((self.clone / 'lib/old.txt').read_text(), 'to be removed\n')
        self.assertFalse((self.clone / 'lib/new.txt').exists())
        self.assertEqual(self.git('tag', '--list', cwd=self.clone), b'')

    def test_changelog_errors(self):
        self.change_source()
        for version, expected in [('9.9.9', b'no tiene una secci'), ('Unreleased', b'1.2.3'), ('0.4', b'1.2.3'),
                                  ('0.4.0; rm', b'1.2.3')]:
            with self.subTest(version=version):
                result = self.run_update(version=version)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(expected, result.stderr)
                self.assertEqual(self.git('rev-list', '--count', 'HEAD', cwd=self.clone).strip(), b'1')

    def test_section_without_bullets_is_refused(self):
        (self.source / 'CHANGELOG.md').write_text('# C\n\n## 0.5.0\n\nJust prose.\n', encoding='utf-8')
        self.change_source()
        result = self.run_update(version='0.5.0')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b'vi', result.stderr)

    def test_changelog_is_read_from_the_commit(self):
        self.change_source()
        (self.source / 'CHANGELOG.md').write_text('# C\n\n## 0.4.0\n\n- Uncommitted bullet.\n', encoding='utf-8')
        self.assertEqual(self.run_update().returncode, 0)
        message = self.git('log', '-1', '--format=%B', cwd=self.clone).decode()
        self.assertIn('Second change.', message)
        self.assertNotIn('Uncommitted', message)

    def test_scanner_failure_leaves_clone_untouched(self):
        (self.source / 'lib/a.txt').write_text('secret sk-' + 'abcdefghijklmnopqrstuvwxyz0123\n', encoding='utf-8')
        self.commit_source()
        before = self.head()
        result = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.head(), before)
        self.assertEqual(self.git('status', '--porcelain', cwd=self.clone), b'')
        self.assertEqual((self.clone / 'lib/a.txt').read_text(), 'alpha\n')

    def test_commit_body_comes_from_the_english_changelog_only(self):
        self.change_source()
        self.assertEqual(self.run_update().returncode, 0)
        message = self.git('log', '-1', '--format=%B', cwd=self.clone).decode()
        self.assertNotIn('español', message)
        self.assertNotIn('See CHANGELOG', message)
        # The Spanish copy is published but never read.
        self.assertEqual((self.clone / 'CHANGELOG.es.md').read_text(encoding='utf-8'), CHANGELOG_ES)

    def test_a_spanish_changelog_does_not_feed_the_body(self):
        (self.source / 'CHANGELOG.es.md').write_text(
            '# Registro de cambios\n\n## 0.4.0\n\n- Solo en español.\n', encoding='utf-8')
        self.change_source()
        self.assertEqual(self.run_update().returncode, 0)
        message = self.git('log', '-1', '--format=%B', cwd=self.clone).decode()
        self.assertNotIn('Solo en español', message)

    def test_unreleased_section_is_refused_even_when_it_has_bullets(self):
        self.change_source()
        result = self.run_update(version='Unreleased')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b'Unreleased', result.stderr)
        self.assertEqual(self.git('rev-list', '--count', 'HEAD', cwd=self.clone).strip(), b'1')

    def test_missing_changelog_section_names_the_file(self):
        self.change_source()
        result = self.run_update(version='0.9.0')
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b'CHANGELOG.md no tiene una secci', result.stderr)

    def test_private_email_in_changelog_is_refused(self):
        text = CHANGELOG.replace('- Second change.', '- Contact autor@example.org for details.')
        (self.source / 'CHANGELOG.md').write_text(text, encoding='utf-8')
        self.change_source()
        result = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.git('rev-list', '--count', 'HEAD', cwd=self.clone).strip(), b'1')

    def test_hooks_and_clone_config_do_not_interfere(self):
        self.change_source()
        hooks = self.clone / '.git/hooks'
        hooks.mkdir(exist_ok=True)
        (hooks / 'pre-commit').write_text('#!/bin/sh\nexit 1\n', encoding='utf-8')
        os.chmod(hooks / 'pre-commit', 0o755)
        self.git('config', 'commit.gpgsign', 'true', cwd=self.clone)
        result = self.run_update()
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_invalid_arguments_destination_and_revision(self):
        self.change_source()
        self.assertEqual(subprocess.run(['sh', str(self.source / 'tool/publish/update_public.sh'), 'HEAD'],
                                        env=self.env, capture_output=True).returncode, 2)
        self.assertNotEqual(self.run_update(revision='no-such-ref').returncode, 0)
        self.assertNotEqual(self.run_update(clone=self.base / 'missing').returncode, 0)
        notgit = self.base / 'plain'
        notgit.mkdir()
        self.assertNotEqual(self.run_update(clone=notgit).returncode, 0)
        self.assertNotEqual(self.run_update(clone=self.source).returncode, 0)
        subdir = self.clone / 'lib'
        self.assertNotEqual(self.run_update(clone=subdir).returncode, 0)

    def test_detached_head_is_refused(self):
        self.change_source()
        self.git('checkout', '--quiet', '--detach', cwd=self.clone)
        result = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b'desacoplado', result.stderr)

    def test_other_branches_are_refused(self):
        self.change_source()
        self.git('checkout', '--quiet', '-b', 'review', cwd=self.clone)
        before = self.head()
        result = self.run_update()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn(b'debe ser main', result.stderr)
        self.assertEqual(self.head(), before)

    def test_executable_bit_is_kept(self):
        script = self.source / 'lib/run.sh'
        script.write_text('#!/bin/sh\n', encoding='utf-8')
        self.git('add', 'lib/run.sh')
        self.git('update-index', '--chmod=+x', 'lib/run.sh')
        self.git('-c', 'commit.gpgSign=false', 'commit', '--quiet', '-m', 'Add script')
        self.assertEqual(self.run_update().returncode, 0)
        self.assertTrue(self.git('ls-files', '-s', 'lib/run.sh', cwd=self.clone).startswith(b'100755'))


if __name__ == '__main__':
    unittest.main()
