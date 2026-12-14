# Releases

A jayos-hello release is a signed tag, `vMAJOR.MINOR.PATCH`, on `main`,
whose `VERSION` file says `MAJOR.MINOR.PATCH` -- and the checkout recipe's
`pkgver` and the command's `VERSION_TEXT`, which `jayos-hello version`
prints, say the same, which `tests/shell/test-packaging.sh` holds. JayOS
builds a release and nothing else: its recipe, `pkgbuilds/jayos-hello/PKGBUILD`
there, pins one by tag and by commit, and its suites hold its
`face-unlock.sh`, its root helper's `hello` verb, its face unlock setup, its
lock screen and its doctor to the same release's `contract/`, which it
vendors. A recipe that built whatever
`main` held at the moment of the build would let two machines a day apart hold
two packages under one version, and JayOS's copy of the contract name a commit
`main` had moved past. The scripts here are jayos-todoist's with the name
changed, so one key and one habit sign every jayos-* release.

## Making one

On `main`, up to date with origin, with `VERSION`, `packaging/arch/PKGBUILD`
and the command's `VERSION_TEXT` raised to the version to release and that
commit pushed:

    tools/release.sh            # a dry run: the version, and every refusal
    tools/release.sh --apply    # the signed tag, checked and pushed

It refuses a branch other than `main`, a `main` that is not `origin/main`,
changes to tracked files, a `VERSION` that is not `MAJOR.MINOR.PATCH` or not
newer than the newest release, a commit already released, a commit whose
`tools/check.sh` does not pass -- run in a worktree of the commit itself,
since this repository has no CI and that check is the gate a release stands
on -- signing that is not SSH, no signing key, and a
`.github/allowed_signers` on `origin/main` with no key in it. The releases it
counts are origin's tags, not the clone's: a tag made in a clone and never
pushed is no release. After the tag is made it is verified against
`origin/main`'s `.github/allowed_signers`, as the workflow will verify it, and
a tag that fails is deleted before anything is pushed.

`.github/workflows/release.yml` runs on the pushed tag. It holds no key and
makes no tag: `tools/publish-release.sh verify` asks again that the tag is
annotated, signed by a key `origin/main`'s `.github/allowed_signers` lists --
`main`'s, never the tag's own tree's, so a tag cannot bring the key that
signs it -- on `main`, and that `VERSION` at the tag is its version;
`tools/check.sh` runs at the tag; `notes` writes the release's notes, the
commits since the release before it, counting only tags that verify as
releases; and `publish` makes the GitHub release with them.

It runs in two jobs. `check`, whose token can only read, verifies the tag
and runs `tools/check.sh`; then `publish`, which needs it and is the one job
that can write, checks the tag out afresh, verifies it again, and writes the
notes and the release. `tools/check.sh` runs every script the suites start,
and a job that held the write token would hand it to each of them: a hosted
runner's passwordless sudo can read a job's token out of the runner's memory.
`tests/shell/test-release.sh` holds each job's token and the order.

Before the check, the workflow lets unprivileged user namespaces be made,
which Ubuntu 24.04's AppArmor refuses by default, so that
`tests/shell/test-root.sh` can run the root steps as root in one; python3 and
libpam, which `tests/shell/test-pam.sh` calls, are on the runner's image
already. And ShellCheck, which `tools/check.sh` holds every script to, takes
`--extended-analysis=false` from 0.10.0, and Ubuntu 24.04's archive carries
0.9.0, so the workflow takes ShellCheck's own archive from its GitHub release
instead, at its newest, 0.12.0, held to the sha256 that archive has there: a
different archive under that address stops the release there.
Without ShellCheck at all, `tools/check.sh` lists it as not exercised; with
one too old for the option, the check could not run, and exits 2.

Then, in JayOS, `tools/package-release.sh jayos-hello <version> --apply`
pins the release: it fetches the tag, verifies it against JayOS's own
`.github/allowed_signers`, writes its version and commit into the recipe, and
vendors its `contract/` into `tools/fixtures/jayos-hello-contract/` there,
with their sums. That is a change to JayOS, made and committed there, and its
suites say whether the release still fits.

## The key

`.github/allowed_signers` holds the public half of the release key that
JayOS's and the other jayos-* packages' files hold, one line in ssh-keygen's
ALLOWED SIGNERS format with `namespaces="git"`. The clone that signs needs
`git config gpg.format ssh` and
`git config user.signingkey <the public key's file>`.

For each release: raise `VERSION` (and the checkout recipe's `pkgver` and the
command's `VERSION_TEXT` with it), merge to `main`, then `tools/release.sh`,
then `tools/release.sh --apply`, then JayOS's
`tools/package-release.sh jayos-hello <version> --apply`.

The first is 1.0.0: face unlock's code as it left JayOS -- its
`face-unlock.sh`'s verbs, its root helper's `face-pam` and `howdy-device`, and
the lock screen's face service -- with `version` added, the service's two forms
shipped as files where the helper carried them as text, and a service with
the emitter's line where the tool is gone read as not current.

1.0.1 changes no code. v1.0.0's release workflow failed six cases of
`tests/shell/test-cli.sh` on GitHub's Ubuntu 26.04 runner, whose default sudo
is sudo-rs at `/usr/bin/sudo-rs`: the command takes sudo-rs wherever one is
installed, and with `/usr/bin` on its `PATH` it reached that real one in
place of the suite's stand-ins. The workflow checks the tag's own commit, so
v1.0.0 was never published; 1.0.1 is its code, with the suite's `PATH` holding
the stand-ins and no command they stand in for.

## What has run, and what has only been read

Run, in an Ubuntu 24.04 container that is not Arch, as root and as uid 65534:
`tests/shell/test-packaging.sh`, with `steps.sh package` into a scratch
directory, `build`, `fetch` and `check` over scratch trees, the checkout
recipe's functions against a stand-in `steps.sh`, and every verb of both
commands with nothing on PATH but the recipe's packages' commands;
`tests/shell/test-cli.sh` over the command; `tests/shell/test-root.sh` over
the root steps, as root and in a user namespace made with `unshare -r`;
`tests/shell/test-pam.sh`, the service under that system's libpam;
`tests/shell/test-release.sh`, which makes scratch repositories with git and
keys with ssh-keygen; `tests/shell/test-check.sh`; and `tools/check.sh` over
the whole, in an Arch container with ShellCheck 0.12.0.

Read, not run: makepkg over either recipe; pacman installing what it makes;
the release workflow, which has run for no tag of this repository; howdy, a
camera, sudo, pkexec and a lock screen opening the service.
