"""Publish a new commit to a clone of the public repository. No network, no push."""

import importlib.util
import os
from pathlib import Path
import re
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile


HERE = Path(__file__).resolve().parent
_spec = importlib.util.spec_from_file_location('pastelia_exporter', HERE / 'export_public.py')
exporter = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(exporter)

ROOT = exporter.ROOT
REMOTE = re.compile(
    r'^(?:https://(?:[^@/\s]+@)?github\.com/|git@github\.com:|ssh://git@github\.com/)'
    r'dferrandizmont/pastelia(?:\.git)?/?$', re.I)
VERSION = re.compile(r'^\d+\.\d+\.\d+(?:[-+][0-9A-Za-z.\-]+)?$')


def clone_env(clone):
    """The exporter's hardened Git environment, extended to the public clone."""
    env = dict(exporter.GIT_ENV)
    env['GIT_CONFIG_COUNT'] = '7'
    env['GIT_CONFIG_KEY_6'] = 'safe.directory'
    env['GIT_CONFIG_VALUE_6'] = str(clone)
    return env


def changelog_body(commit, version):
    """The bullets of the version's section in CHANGELOG.md, as the commit has it."""
    if not VERSION.fullmatch(version):
        raise ValueError('La versión debe tener la forma 1.2.3 (no "Unreleased")')
    try:
        text = exporter.git('show', f'{commit}:CHANGELOG.md').decode('utf-8')
    except subprocess.SubprocessError:
        raise ValueError('El commit no tiene CHANGELOG.md')
    heading = re.compile(r'^##\s+' + re.escape(version) + r'(?:\s|$)')
    section, inside = [], False
    for line in text.splitlines():
        if line.startswith('## '):
            if inside:
                break
            inside = bool(heading.match(line))
            continue
        if inside:
            section.append(line.rstrip())
    if not inside:
        raise ValueError(f'CHANGELOG.md no tiene una sección para {version}')
    english = []
    in_english = False
    for line in section:
        if line.startswith('### '):
            in_english = line[4:].strip().lower() == 'english'
        elif in_english:
            english.append(line)
    bullets = changelog_bullets(english or section)
    if not bullets:
        raise ValueError(f'La sección {version} de CHANGELOG.md no tiene viñetas')
    # Historical entries are in Spanish. The title and body stay in English.
    return bullets if english else 'See CHANGELOG.md for the release notes.'


def changelog_bullets(lines):
    bullets, current = [], None
    for line in lines:
        if line.startswith('- '):
            current = [line]
            bullets.append(current)
        elif line.startswith('  ') and current is not None:
            current.append(line)
        else:
            current = None
    return '\n'.join('\n'.join(b) for b in bullets)


def check_clone(clone, env):
    metadata = clone / '.git'
    if not metadata.is_dir() or metadata.resolve() != metadata:
        raise ValueError('La ruta no es la raíz de un clon de Git independiente')
    top = Path(exporter.git('rev-parse', '--show-toplevel', cwd=clone, env=env).decode().strip()).resolve()
    if top != clone:
        raise ValueError('La ruta no es la raíz del clon')
    if clone == ROOT or ROOT in clone.parents or clone in ROOT.parents:
        raise ValueError('El clon debe estar fuera del repositorio de origen')
    remotes = exporter.git('remote', cwd=clone, env=env).decode().split()
    if 'origin' not in remotes:
        raise ValueError('El clon no tiene el remoto origin')
    for name in remotes:
        urls = exporter.git('remote', 'get-url', '--all', name, cwd=clone, env=env).decode().split()
        if not urls or not all(REMOTE.match(url) for url in urls):
            raise ValueError('El remoto del clon no es github.com/dferrandizmont/pastelia')
    try:
        head = exporter.git('rev-parse', '--verify', '-q', 'HEAD^{commit}', cwd=clone, env=env).strip()
    except subprocess.SubprocessError:
        raise ValueError('El clon no tiene ningún commit')
    try:
        branch = exporter.git('symbolic-ref', '-q', 'HEAD', cwd=clone, env=env).strip()
    except subprocess.SubprocessError:
        raise ValueError('El clon está en HEAD desacoplado: cambia a main')
    if branch != b'refs/heads/main':
        raise ValueError('La rama del clon debe ser main')
    try:
        tracking = exporter.git('rev-parse', '--verify', '-q', 'refs/remotes/origin/main^{commit}',
                                cwd=clone, env=env).strip()
    except subprocess.SubprocessError:
        raise ValueError('Falta la referencia pública local origin/main')
    if head != tracking:
        raise ValueError('El clon debe estar al día con origin/main y sin commits locales adicionales')
    index_lock = metadata / 'index.lock'
    if index_lock.exists() or index_lock.is_symlink():
        raise ValueError('El índice del clon está bloqueado (index.lock)')
    if exporter.git('status', '--porcelain', '--ignored', '--untracked-files=all',
                    cwd=clone, env=env).strip():
        raise ValueError('El clon tiene cambios locales (o ficheros ignorados): déjalo limpio')
    return head


def _writable(function, path, _info):
    os.chmod(path, stat.S_IWRITE)
    function(path)


def update(revision, clone_path, version):
    commit = exporter.git('rev-parse', '--verify', '--end-of-options', revision + '^{commit}').decode().strip()
    exporter.load_private_emails()
    clone = Path(clone_path).absolute()
    if any(p.is_symlink() for p in (clone, *clone.parents)):
        raise ValueError('El clon o uno de sus padres es un enlace simbólico')
    clone = clone.resolve()
    if not clone.is_dir():
        raise ValueError('El clon no existe')
    env = clone_env(clone)
    before = check_clone(clone, env)
    message = f'Pastelia {version}\n\n{changelog_body(commit, version)}\n'
    exporter.scan_bytes('mensaje del commit', message.encode('utf-8'))
    selected = exporter.select_files(commit)
    # Use the same filesystem for the final renames. Git only writes to the copy.
    temporary = Path(tempfile.mkdtemp(prefix='.pastelia-update-', dir=clone.parent))
    staging = temporary / 'repository'
    backup = temporary / 'original'
    published = False
    try:
        staging.mkdir()
        blobs = exporter.extract(commit, staging, selected)
        shutil.copytree(clone / '.git', staging / '.git', symlinks=True)
        stage_env = dict(clone_env(staging), GIT_WORK_TREE=str(staging))
        identity = dict(stage_env, **exporter.public_identity())
        # Start with a fresh index so deletions and mode changes follow the new tree.
        exporter.git('read-tree', '--empty', cwd=staging, env=stage_env)
        exporter.stage_files(staging, selected, blobs, env=stage_env)
        tree = exporter.git('write-tree', cwd=staging, env=stage_env)
        if tree == exporter.git('rev-parse', 'HEAD^{tree}', cwd=staging, env=stage_env):
            raise ValueError('Nada ha cambiado respecto al último commit del clon')
        exporter.git('-c', 'commit.gpgSign=false', 'commit', '--quiet', '--no-verify',
                     '-m', message, cwd=staging, env=identity)
        if exporter.git('status', '--porcelain', '--untracked-files=all', cwd=staging, env=stage_env).strip():
            raise ValueError('El clon tiene cambios sin confirmar tras el commit')
        parents = exporter.git('rev-list', '--parents', '-1', 'HEAD', cwd=staging, env=stage_env).split()[1:]
        if parents != [before]:
            raise ValueError('El commit nuevo debe tener únicamente la base pública como padre')
        tag = f'v{version}'
        if exporter.git('tag', '--list', tag, cwd=staging, env=stage_env).strip():
            tagged = f'la etiqueta {tag} ya existía y no se mueve'
        else:
            exporter.git('-c', 'tag.gpgSign=false', 'tag', '--annotate',
                         '--message', f'Pastelia {version}', tag, cwd=staging, env=identity)
            tagged = f'etiqueta {tag} con la identidad pública'
        if check_clone(clone, env) != before:
            raise ValueError('El clon cambió mientras se preparaba la actualización')
        clone.rename(backup)
        try:
            staging.rename(clone)
            published = True
        except BaseException:
            try:
                backup.rename(clone)
            except OSError as error:
                raise ValueError(f'No se pudo restaurar el clon. La copia original está en {backup}') from error
            raise
    finally:
        if published or not backup.exists():
            shutil.rmtree(temporary, onerror=_writable)
    print(f'OK: {len(selected)} ficheros; rutas, secretos, prohibidos y binarios comprobados.')
    print(f'OK: un commit nuevo "Pastelia {version}", identidad pública, {tagged}, sin push.')
    print(f'Origen: {commit}')
    print(f'Clon: {clone}')


if __name__ == '__main__':
    try:
        if len(sys.argv) != 4:
            raise ValueError('Uso: update_public.sh <commit> <clon-del-repo-público> "<versión>"')
        update(sys.argv[1], sys.argv[2], sys.argv[3])
    except (ValueError, OSError, EOFError, subprocess.SubprocessError, tarfile.TarError) as error:
        print(f'ERROR: {error if not isinstance(error, subprocess.SubprocessError) else "operación Git fallida"}',
              file=sys.stderr)
        sys.exit(1)
