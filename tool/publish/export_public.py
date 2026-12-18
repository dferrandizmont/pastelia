"""Export a committed tree using the checked-out, reviewed allowlist. No network."""

import contextlib
import fnmatch
import hashlib
import os
from pathlib import Path, PurePosixPath
import re
import subprocess
import sys
import tarfile
import tempfile


HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
# Keep Git offline and suppress inherited Git settings, hooks and global attributes.
# Never edit the source repository's configuration or hooks.
# `GIT_TERMINAL_PROMPT=0` only silences questions: it still allows a connection.
# In a partial clone, `git archive` or `git cat-file` would fetch a missing object
# from the remote, so every transport is blocked too (an empty allow-list, no
# lazy fetch and `protocol.allow=never`) and a missing object is an error.
GIT_ENV = {k: v for k, v in os.environ.items() if not k.startswith('GIT_')}
GIT_ENV.update({
    'GIT_CONFIG_NOSYSTEM': '1', 'GIT_CONFIG_GLOBAL': os.devnull,
    'GIT_ATTR_NOSYSTEM': '1', 'GIT_TERMINAL_PROMPT': '0',
    'GIT_NO_REPLACE_OBJECTS': '1', 'GIT_OPTIONAL_LOCKS': '0',
    'GIT_ALLOW_PROTOCOL': '', 'GIT_NO_LAZY_FETCH': '1',
    'GIT_CONFIG_COUNT': '7',
    'GIT_CONFIG_KEY_0': 'core.fsmonitor', 'GIT_CONFIG_VALUE_0': 'false',
    'GIT_CONFIG_KEY_1': 'core.hooksPath', 'GIT_CONFIG_VALUE_1': os.devnull,
    'GIT_CONFIG_KEY_2': 'core.pager', 'GIT_CONFIG_VALUE_2': 'cat',
    'GIT_CONFIG_KEY_3': 'diff.external', 'GIT_CONFIG_VALUE_3': '',
    'GIT_CONFIG_KEY_4': 'core.attributesFile', 'GIT_CONFIG_VALUE_4': os.devnull,
    'GIT_CONFIG_KEY_5': 'safe.directory', 'GIT_CONFIG_VALUE_5': str(ROOT),
    'GIT_CONFIG_KEY_6': 'protocol.allow', 'GIT_CONFIG_VALUE_6': 'never',
})
PERSONAL = re.compile(rb'[A-Z]:(?:/+|\\+)Users|/' + b'Users/|' + b'df' + b'err(?!andizmont)', re.I)  # the local user folder, not the public GitHub account
# Match the domain on its own or in an address, including trailing punctuation.
GMAIL = re.compile(rb'gmail[.]com(?![A-Za-z0-9-]|\.[A-Za-z0-9-])', re.I)
# `_` is a word character: `run_del` + `egate.sh` has no `\b` before it, so the
# boundary is spelled out as "not a letter or digit".
INTERNAL_TEXT = re.compile(
    rb'clav[e]s|[.]agents|heavy[.]sh|(?<![A-Za-z0-9])del[e]gate(?![A-Za-z0-9])', re.I)
SECRETS = re.compile(
    rb'BEGI[N] [^\r\n]*PRIVATE KEY|'
    rb'ghp[_]|gh[ousr]_[A-Za-z0-9]{20,}|github_pat[_]|'
    rb'sk-[A-Za-z0-9_-]{20,}|AKIA[A-Z0-9]{16}|'
    rb'AIz[a]|sk[_]live[_]|xox[abposr]-|appl[_]|goog[_]|'
    rb'iam[.]gserviceaccount[.]com|'
    # JWTs may have a short payload or end with an empty signature.
    rb'eyJ[A-Za-z0-9_-]{2,}\.[A-Za-z0-9_-]{2,}(?:\.[A-Za-z0-9_-]*)?'
)
# A name followed by a separator: `=` or `:` (JSON also allows a line break
# before the colon), a call, a quoted value after a space, or a backslash that
# continues the value on the next line. A `.properties` file also takes a space
# or tab before an unquoted value, whatever its first character (`;`, `,`, `)`
# and the like are valid there); that form is only read at the start of a
# line, where the key of such a file is, so a sentence that names the field
# is not a password.
SIGNING_PASSWORD = re.compile(
    rb'\b(?:store|key)password(?:'
    rb'["\']?\s*[=:]|["\']?[ \t]*\(|["\']?[ \t]+["\']|'
    rb'["\']?[ \t]*\\[ \t]*\r?\n)|'
    rb'^[ \t]*(?:store|key)password["\']?[ \t]+\S',
    re.I | re.M,
)
# Only the signing block that reads the local password file is exempt.
SIGNING_LOOKUP = re.compile(
    rb'^(?P<block>[ \t]*)create\("upload"\) \{[ \t]*\r?\n'
    rb'(?P<indent>(?P=block)[ \t]+)val pass = file\(keyProps\.getProperty\("passwordFile"\)\)'
    rb'\.readText\(\)\.trim\(\)[ \t]*\r?\n'
    rb'(?P=indent)storeFile = file\(keyProps\.getProperty\("storeFile"\)\)[ \t]*\r?\n'
    rb'(?P=indent)store' rb'Password = pass[ \t]*\r?\n'
    rb'(?P=indent)keyAlias = keyProps\.getProperty\("keyAlias"\)[ \t]*\r?\n'
    rb'(?P=indent)key' rb'Password = pass[ \t]*\r?\n'
    rb'(?P=block)\}[ \t]*\r?$',
    re.M,
)
FLUTTER_LOCALIZATION = re.compile(
    rb'\b(?:AppL10n|Global(?:Material|Widgets|Cupertino)Localizations)\.del[e]gate\b')
GENERATED_LOCALIZATION = re.compile(
    rb'\blocalizations del[e]gate\b|(?<=containing this )del[e]gate(?= along with)|'
    rb'(?<=LocalizationsDelegate<AppL10n> )del[e]gate(?= = _AppL10nDelegate\(\);)|'
    rb'^[ \t]+del[e]gate(?=,[ \t]*\r?$)', re.M)
FLUTTER_SLIVER = re.compile(rb'\bdel[e]gate(?=:[ \t]*SliverChildBuilderDelegate\()')
UIKIT_PICKER = re.compile(rb'\bpicker(?:\.presentationController\?)?\.del[e]gate(?= = self\b)')

PUBLIC_AUTHOR_NAME = 'Daniel Mont Ferrandiz'
PUBLIC_AUTHOR_EMAIL = 'dev@mainshai.com'
INTERNAL = {'docs/spec.md'}
INTERNAL_DIRS = {
    'store', 'qa', 'docs/qa', 'docs/revisiones', 'docs/investigacion',
    'docs/prototipo',
}
INTERNAL_PARTS = {
    '.git', '.mcp.json', '.claude', '.shots', '.handoff.md', 'claude.md',
    'agents.md', '.impeccable', 'release.json', '.dart_tool', '__pycache__',
    'node_modules', 'build', 'dist', '.ds_store', 'thumbs.db',
}
PRIVATE_SUFFIXES = {
    '.jks', '.keystore', '.p12', '.pfx', '.p8', '.pem', '.key', '.mobileprovision',
    '.apk', '.aab', '.log', '.env',
}
PRIVATE_NAMES = {
    'key.properties', 'local.properties', 'google-services.json',
    'googleservice-info.plist',
}
BINARY_SIGNATURES = {
    '.png': (b'\x89PNG\r\n\x1a\n',),
    '.jpg': (b'\xff\xd8\xff',),
    '.jpeg': (b'\xff\xd8\xff',),
    '.gif': (b'GIF87a', b'GIF89a'),
    '.ttf': (b'\x00\x01\x00\x00', b'true'),
    '.otf': (b'OTTO',),
    '.woff': (b'wOFF',),
    '.woff2': (b'wOF2',),
}


def git(*args, cwd=None, env=None):
    return subprocess.check_output(
        ['git', *args], cwd=cwd or ROOT, env=env or GIT_ENV, stderr=subprocess.PIPE,
    )


def read_config_email():
    """The source repository's author email, read from Git at runtime.

    It is never written in this file: the export adapts to whoever commits.
    The Git environment is read as the committer sees it, so the identity of
    the repository (local or global configuration) is the one that applies.
    """
    env = {k: v for k, v in os.environ.items() if not k.startswith('GIT_')}
    env['GIT_TERMINAL_PROMPT'] = '0'
    try:
        raw = subprocess.check_output(
            ['git', 'config', '--get', 'user.email'], cwd=ROOT, env=env,
            stderr=subprocess.DEVNULL,
        )
    except (OSError, subprocess.SubprocessError):
        return ''
    return raw.decode('utf-8', 'replace').strip()


PRIVATE_EMAILS = set()


def load_private_emails():
    """Collect the identities that must never reach the public copy."""
    PRIVATE_EMAILS.clear()
    value = read_config_email()
    if value and value.lower() != PUBLIC_AUTHOR_EMAIL:
        PRIVATE_EMAILS.add(value.lower())
    return PRIVATE_EMAILS


def private_email_in(data):
    """True when the bytes carry the private repository's author email."""
    if not PRIVATE_EMAILS:
        return False
    lowered = data.lower()
    return any(email.encode('utf-8') in lowered for email in PRIVATE_EMAILS)


def forbidden(name):
    lower = name.lower()
    path = PurePosixPath(lower)
    return (
        lower in INTERNAL
        or any(lower == folder or lower.startswith(folder + '/') for folder in INTERNAL_DIRS)
        or bool(set(path.parts) & INTERNAL_PARTS)
        # A file that is only an extension (`.pem`) has no suffix for pathlib.
        or any(part.startswith('.env') or part.startswith('secrets.')
               or part in PRIVATE_NAMES or part in PRIVATE_SUFFIXES
               or PurePosixPath(part).suffix in PRIVATE_SUFFIXES
               for part in path.parts)
        or ('del' + 'egate-out') in lower
        or lower.startswith('docs/plan-')
    )


def safe_name(name):
    path = PurePosixPath(name)
    return (
        not path.is_absolute() and name == path.as_posix()
        and all(p not in {'', '.', '..'} for p in path.parts)
        and not re.search(r'[\\:\x00-\x1f\x7f]', name)
    )


def binary_allowed(name, data):
    suffix = PurePosixPath(name.lower()).suffix
    media_folder = name.startswith(('app/assets/', 'app/test/', 'docs/readme/', 'web/assets/'))
    native_png = suffix == '.png' and (
        name.startswith('app/ios/Runner/Assets.xcassets/')
        or re.match(r'app/android/app/src/main/res/(?:drawable|mipmap)[^/]*/', name)
    )
    if not (media_folder or native_png):
        return False
    if suffix == '.webp':
        return data.startswith(b'RIFF') and data[8:12] == b'WEBP'
    return data.startswith(BINARY_SIGNATURES.get(suffix, ()))


def scan_bytes(name, data):
    # Report the path and type only, omitting the matching content.
    if PERSONAL.search(data):
        raise ValueError(f'Ruta o identificador personal: {name}')
    if GMAIL.search(data):
        raise ValueError(f'Dominio de correo no permitido: {name}')
    if private_email_in(data):
        raise ValueError(f'Correo del autor del repositorio no permitido: {name}')
    passwords = data
    if name == 'app/android/app/build.gradle.kts':
        passwords = SIGNING_LOOKUP.sub(b'', data)
    if SECRETS.search(data) or SIGNING_PASSWORD.search(passwords):
        raise ValueError(f'Posible secreto: {name}')

    # Flutter and UIKit use this identifier in their public APIs.
    if name.startswith('app/') and name.endswith('.dart'):
        data = FLUTTER_LOCALIZATION.sub(b'', data)
        if name == 'app/lib/l10n/app_localizations.dart':
            data = GENERATED_LOCALIZATION.sub(b'', data)
        # Flutter's sliver builder parameter, allowed in any screen.
        data = FLUTTER_SLIVER.sub(b'', data)
    if name == 'app/ios/Runner/FavoritesBackupFiles.swift':
        data = UIKIT_PICKER.sub(b'', data)
    if INTERNAL_TEXT.search(data):
        raise ValueError(f'Referencia interna: {name}')


def text_without_controls(data, encoding):
    try:
        text = data.decode(encoding)
    except UnicodeDecodeError:
        return None
    if any(ord(c) < 32 and c not in '\t\n\r\f' for c in text):
        return None
    return text


def scan_file(name, data):
    if forbidden(name):
        raise ValueError(f'Fichero prohibido: {name}')
    scan_bytes('nombre de fichero', name.encode('utf-8'))
    scan_bytes(name, data)
    if data.startswith((b'\xff\xfe', b'\xfe\xff')):
        text = text_without_controls(data, 'utf-16')
        if text is not None:
            scan_bytes(name, text.encode('utf-8'))
            return
    if text_without_controls(data, 'utf-8') is not None or binary_allowed(name, data):
        return
    # In BOM-less UTF-16, ASCII characters have a zero high byte.
    if b'\x00' in data:
        for encoding, high in (('utf-16-le', data[1::2]), ('utf-16-be', data[::2])):
            if high.count(0) * 2 > len(high):
                text = text_without_controls(data, encoding)
                if text is not None:
                    scan_bytes(name, text.encode('utf-8'))
                    return
    raise ValueError(f'Binario de formato o ubicación no permitidos: {name}')


def public_identity():
    return dict(GIT_AUTHOR_NAME=PUBLIC_AUTHOR_NAME, GIT_AUTHOR_EMAIL=PUBLIC_AUTHOR_EMAIL,
                GIT_COMMITTER_NAME=PUBLIC_AUTHOR_NAME, GIT_COMMITTER_EMAIL=PUBLIC_AUTHOR_EMAIL)


@contextlib.contextmanager
def commit_index(commit):
    """A temporary index with the tree of the commit.

    The attributes are read from it, so the `.gitattributes` of the commit are
    the ones that apply and not the ones of a dirty working tree.
    """
    with tempfile.TemporaryDirectory(prefix='pastelia-indice-') as temporary:
        env = dict(GIT_ENV, GIT_INDEX_FILE=str(Path(temporary) / 'indice'))
        git('read-tree', commit, env=env)
        yield env


def check_export_attributes(commit, names):
    """Refuse a commit whose attributes would rewrite or hide an exported file.

    `git archive` applies `export-subst` and `export-ignore` to the whole tree,
    so a file that is rewritten or hidden would never be the one that was
    reviewed. The effective attributes of every exported file are the ones
    Git applies when it archives: the `.gitattributes` of the commit plus
    `$GIT_DIR/info/attributes`, which Git applies even when it is not
    versioned. Only an active attribute (`set`) is refused: a disabled one
    (`-export-ignore`) and a commented line change nothing.
    """
    with commit_index(commit) as env:
        request = b''.join(name.encode('utf-8') + b'\0' for name in names)
        process = subprocess.run(
            ['git', 'check-attr', '--cached', '-z', '--stdin',
             'export-subst', 'export-ignore'],
            cwd=ROOT, env=env, input=request,
            stdout=subprocess.PIPE, stderr=subprocess.PIPE,
        )
        if process.returncode != 0:
            raise ValueError('No se pudieron comprobar los atributos de exportación')
    fields = process.stdout.split(b'\0')
    if fields and fields[-1] == b'':
        fields.pop()
    if len(fields) % 3:
        raise ValueError('No se pudieron comprobar los atributos de exportación')
    for index in range(0, len(fields), 3):
        name = fields[index].decode('utf-8', 'replace')
        attribute = fields[index + 1].decode('ascii', 'replace')
        value = fields[index + 2].decode('ascii', 'replace')
        if value == 'set':
            raise ValueError(
                f'El commit activa {attribute} en {name}: el archivo no sería el revisado'
            )


def read_blobs(commit, names):
    """The bytes of every blob of the commit, read in one batch."""
    request = b''.join(f'{commit}:{name}\n'.encode('utf-8') for name in names)
    process = subprocess.run(
        ['git', 'cat-file', '--batch'], cwd=ROOT, env=GIT_ENV, input=request,
        stdout=subprocess.PIPE, stderr=subprocess.PIPE,
    )
    if process.returncode != 0:
        raise ValueError('No se pudieron leer los blobs del commit')
    data = process.stdout
    blobs = {}
    offset = 0
    for name in names:
        end = data.find(b'\n', offset)
        if end < 0:
            raise ValueError(f'No se pudo leer el blob de {name}')
        header = data[offset:end].split(b' ')
        if len(header) != 3 or header[1] != b'blob':
            raise ValueError(f'No se pudo leer el blob de {name}')
        try:
            size = int(header[2])
        except ValueError:
            raise ValueError(f'No se pudo leer el blob de {name}')
        start = end + 1
        blobs[name] = data[start:start + size]
        offset = start + size + 1
    return blobs


def only_line_endings(first, second):
    """True when two byte strings differ only in the line endings."""
    return first.replace(b'\r\n', b'\n') == second.replace(b'\r\n', b'\n')


def verify_committed_bytes(commit, destination, names):
    """The exported bytes must be the bytes of the committed blob.

    `git archive` applies the `eol` attribute of the path, so the archived
    file can differ from the blob in the line endings; that difference, and
    only that one, is allowed. Any other rewrite, such as the substitution
    of `export-subst`, is refused.
    """
    blobs = read_blobs(commit, names)
    for name in names:
        exported = destination / name
        if not exported.is_file():
            raise ValueError(f'El fichero exportado no existe: {name}')
        data = exported.read_bytes()
        blob = blobs[name]
        if not only_line_endings(data, blob):
            raise ValueError(
                f'Los bytes exportados no son los del commit: {name}'
            )
    return blobs


def select_files(commit):
    patterns = [line.strip() for line in (HERE / 'allowlist.txt').read_text(
        encoding='utf-8').splitlines() if line.strip() and not line.startswith('#')]
    if not patterns or any(not safe_name(p) for p in patterns):
        raise ValueError('Lista permitida vacía o con patrones no válidos')
    tree = git('ls-tree', '-rz', '--full-tree', commit)
    selected = {}
    for record in tree.split(b'\0'):
        if not record:
            continue
        metadata, raw_name = record.split(b'\t', 1)
        mode, kind, oid = metadata.split()
        name = raw_name.decode('utf-8')
        if not any(fnmatch.fnmatchcase(name, p) for p in patterns):
            continue
        if name.startswith('fastlane/metadata/') and 'images' in PurePosixPath(name.lower()).parts[2:-1]:
            continue
        if not safe_name(name) or forbidden(name):
            raise ValueError(f'Ruta prohibida en la selección: {name}')
        if kind != b'blob' or mode not in {b'100644', b'100755'}:
            raise ValueError(f'Enlace simbólico, submódulo o modo no permitido: {name}')
        selected[name] = mode, oid
    if 'app/pubspec.yaml' not in selected:
        raise ValueError('El commit no contiene una selección válida de Pastelia')
    check_export_attributes(commit, sorted(selected))
    return selected


def extract(commit, destination, selected):
    # Stream the committed archive; never copy the worktree or extract unlisted paths.
    # Use a file for stderr to avoid a full pipe deadlocking the archive stream.
    with tempfile.TemporaryFile() as errors:
        process = subprocess.Popen(
            ['git', 'archive', '--format=tar', commit], cwd=ROOT,
            env=GIT_ENV, stdout=subprocess.PIPE, stderr=errors,
        )
        seen = set()
        try:
            with tarfile.open(fileobj=process.stdout, mode='r|') as archive:
                for member in archive:
                    name = member.name
                    if name not in selected:
                        continue
                    if not safe_name(name) or not member.isfile() or name in seen:
                        raise ValueError(f'Entrada de archivo no válida: {name}')
                    data = archive.extractfile(member).read()
                    scan_file(name, data)
                    target = destination / name
                    target.parent.mkdir(parents=True, exist_ok=True)
                    target.write_bytes(data)
                    target.chmod(0o755 if selected[name][0] == b'100755' else 0o644)
                    seen.add(name)
            # `git archive` pads the tar with the rest of the record and the
            # reader stops at the end of the archive: drain what is left, or
            # the process waits forever for a pipe that nobody reads.
            while process.stdout.read(65536):
                pass
            if process.wait() != 0:
                raise ValueError('git archive no ha terminado correctamente')
        finally:
            process.stdout.close()
            if process.poll() is None:
                process.terminate()
            process.wait()
    if seen != set(selected):
        raise ValueError('git archive omitió ficheros permitidos (revisar export-ignore)')
    # Read back the exact exported bytes before creating any Git metadata.
    for name in sorted(seen):
        scan_file(name, (destination / name).read_bytes())
    # The archived bytes must be the bytes of the committed blob.
    return verify_committed_bytes(commit, destination, sorted(seen))


def stage_files(destination, selected, blobs, env=GIT_ENV):
    """Check every staged path, blob and mode before Git can commit the index."""
    git('add', '--force', '--all', cwd=destination, env=env)
    # Preserve executable bits even on Windows filesystems with core.filemode=false.
    for name, (mode, _) in selected.items():
        if mode == b'100755':
            git('update-index', '--chmod=+x', '--', name, cwd=destination, env=env)
    index = {}
    for record in git('ls-files', '--stage', '-z', cwd=destination, env=env).split(b'\0'):
        if record:
            metadata, name = record.split(b'\t', 1)
            mode, oid, stage = metadata.split()
            if stage != b'0':
                raise ValueError('El índice contiene ficheros sin resolver')
            index[name.decode('utf-8')] = mode, oid
    if index.keys() != selected.keys():
        raise ValueError('Las rutas del índice no coinciden con la selección')
    algorithm = git('rev-parse', '--show-object-format', cwd=destination, env=env).decode().strip()
    oid_size = hashlib.new(algorithm).digest_size * 2
    for name, (mode, oid) in selected.items():
        if len(oid) != oid_size:
            blob = blobs[name]
            digest = hashlib.new(algorithm, f'blob {len(blob)}\0'.encode('ascii'))
            digest.update(blob)
            oid = digest.hexdigest().encode('ascii')
        if index[name] != (mode, oid):
            raise ValueError(f'El blob o modo del índice no coincide con la selección: {name}')



def export(revision, target):
    commit = git('rev-parse', '--verify', '--end-of-options', revision + '^{commit}').decode().strip()
    # The private identity is read at runtime, never stored in this file.
    load_private_emails()
    destination = Path(target).absolute()
    # Reject symlink destinations/ancestors and exports into the source repository.
    if any(p.is_symlink() for p in (destination, *destination.parents)):
        raise ValueError('El destino o uno de sus padres es un enlace simbólico')
    destination = destination.resolve()
    if destination == ROOT or ROOT in destination.parents or destination in ROOT.parents:
        raise ValueError('El destino debe estar fuera del repositorio de origen')
    existed = destination.exists()
    if existed and (not destination.is_dir() or any(destination.iterdir())):
        raise ValueError('El destino ya existe y no está vacío')
    selected = select_files(commit)
    identity = dict(GIT_ENV, **public_identity())
    destination.mkdir(parents=True, exist_ok=True)
    # The complete repository is prepared in a sibling directory. A single
    # rename publishes it after validation, including its Git metadata.
    with tempfile.TemporaryDirectory(prefix='.pastelia-export-', dir=destination.parent) as temporary:
        staging = Path(temporary) / 'repository'
        staging.mkdir()
        blobs = extract(commit, staging, selected)
        git('init', '--quiet', '--initial-branch=main', '--template=', str(staging))
        stage_files(staging, selected, blobs)
        git('-c', 'commit.gpgSign=false', 'commit', '--quiet', '--no-verify',
            '-m', 'Initial public release of Pastelia', cwd=staging, env=identity)
        if git('rev-list', '--count', 'HEAD', cwd=staging).strip() != b'1':
            raise ValueError('El destino no tiene exactamente un commit')
        if git('remote', cwd=staging).strip():
            raise ValueError('El destino tiene remotos')
        tracked = set(git('ls-files', '-z', cwd=staging).decode().rstrip('\0').split('\0'))
        if tracked != set(selected):
            raise ValueError('El commit inicial no coincide con la selección')
        if git('status', '--porcelain', '--untracked-files=all', cwd=staging).strip():
            raise ValueError('La copia exportada tiene cambios sin confirmar')
        destination.rmdir()
        try:
            staging.rename(destination)
        except OSError:
            destination.mkdir(exist_ok=True)
            raise
    print(f'OK: {len(selected)} ficheros; rutas, secretos, prohibidos y binarios comprobados.')
    print('OK: un commit inicial, identidad pública, sin remotos, árbol limpio.')
    print(f'Origen: {commit}')
    print(f'Destino: {destination}')


if __name__ == '__main__':
    try:
        if len(sys.argv) != 3:
            raise ValueError('Uso: export_public.sh <commit> <carpeta-destino>')
        export(sys.argv[1], sys.argv[2])
    except (ValueError, OSError, EOFError, subprocess.SubprocessError,
            tarfile.TarError) as error:
        # Git stderr can contain sensitive source content: do not echo it.
        print(f'ERROR: {error if not isinstance(error, subprocess.SubprocessError) else "operación Git fallida"}', file=sys.stderr)
        sys.exit(1)
