# Export Pastelia to its public repository

[Español](LEEME.md)

Run these commands from the source repository root with Git and Python 3.
The scripts work offline and always use Daniel Mont Ferrandiz
<dev@mainshai.com> as author and committer. Set `PUBLIC_PYTHON` if your
Python executable has a different name or path.

## First export

Commit the reviewed changes to `main` and choose an empty or new directory
outside the source repository.

```sh
sh tool/publish/export_public.sh main ../pastelia-public
git -C ../pastelia-public show --stat HEAD
```

The result has a `main` branch, one commit titled
`Initial public release of Pastelia`, a clean tree and no remotes. Review it
before connecting it to `github.com/dferrandizmont/pastelia` for publication.

## Later releases

Prepare a `## X.Y.Z · date` section with release bullets in the source commit's
`CHANGELOG.md`, which is written in English. Its bullets become the public
commit body as they are; the command fails if the section is missing, is
`Unreleased` or has no bullets. `CHANGELOG.es.md` is the Spanish copy: it is
published but never read.

Use a clean local clone of the public repository, on `main` and up to date
with its local `origin/main` reference. Both branches must point to the same commit.

```sh
sh tool/publish/update_public.sh main ../pastelia-public X.Y.Z
git -C ../pastelia-public show --stat HEAD
```

The command updates the tree, adds a `Pastelia X.Y.Z` commit to the public
history, and creates an annotated `vX.Y.Z` tag with the public identity. An
existing tag keeps its reference, but only if it points into the checked public
history; otherwise the command aborts. Publishing the commit and tag is a
separate step.

Before it replaces the clone, the command aborts if the clone has a pending Git
operation (cherry-pick, merge, revert, rebase...), if any file is marked
`assume-unchanged` or `skip-worktree` (it would hide local edits that would be
lost), if a local object is missing, or if the created commit does not carry the
public identity as author and committer. Git never uses the network: every
transport is blocked and missing objects are not downloaded.

## Selection and checks

The running exporter's `allowlist.txt` defines the paths to export. The
requested commit supplies the file bytes. The selection covers the Flutter
app, website, legal documents, README images, brand source files and generator,
Fastlane text metadata, public root files, Maestro, the GitHub Actions CI and these scripts.

The selection rejects private paths, symbolic links, submodules and Git
attributes that hide or rewrite an exported file. The scanner checks file
names and bytes for internal references, personal paths, private addresses,
potential secrets and unexpected binaries. It reports the file without
printing the matching content. The scripts prepare the tree in a temporary
directory and verify that the staged blobs and modes match the source commit
before creating the public commit.

```sh
python -B -m unittest discover -s tool/publish -p 'test_*.py'
```
