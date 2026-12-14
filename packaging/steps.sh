#!/usr/bin/env bash
#
# The build, check and install steps of the jayos-hello package.
#
#   steps.sh fetch               nothing to fetch: the package is two bash scripts and two PAM files
#   steps.sh build               the two commands, read through bash -n
#   steps.sh check               tests/shell's suites of the commands, over the tree
#   steps.sh package <pkgdir>    install everything under <pkgdir>
#
# Every step works on the tree this script sits in. Exit 0 when the step did
# what it says, 1 when it did not, with a line on stderr saying why.
#
# WHY A SCRIPT, AND NOT THE STEPS WRITTEN INTO A RECIPE
#
# Two recipes build this package. packaging/arch/PKGBUILD builds the checkout
# it sits in; JayOS's pkgbuilds/jayos-hello/PKGBUILD clones the release it
# pins -- a signed tag, and the commit that tag named when it was pinned
# (docs/RELEASES.md) -- and builds that. Two recipes that each spelled out the
# file list would drift, and the drift that matters is silent: a service
# installed by one recipe and not the other is a lock screen whose face path
# is written from nothing, with nothing failing. So both call this, and the
# only thing either recipe owns is where its sources come from. The other
# jayos-* packages' packaging/steps.sh are the model, for the same reason.
#
# FOUR VERBS FOR A PACKAGE WITH NOTHING TO COMPILE, the same four every
# jayos-* package's steps.sh answers, so that JayOS's recipe for this package
# has the shape of its others. fetch has nothing to do, and build has nothing
# to compile, so it asks bash whether each command parses: a release that does
# not is refused before it is packaged rather than found by the lock screen's
# setup. contract/steps.txt lists the verbs; renaming one breaks JayOS's
# build. What `package` installs is contract/files.txt, which JayOS reads to
# know where the commands and the service are, and tests/shell/test-packaging.sh
# holds this verb to that list exactly, both ways.

set -uo pipefail

ROOT="$(cd "$(dirname "$(realpath "${BASH_SOURCE[0]}")")/.." && pwd)"
PKG=jayos-hello
CLI="$ROOT/src/jayos-hello"
ROOT_CLI="$ROOT/src/jayos-hello-root"
# The suites check runs over the commands, under tests/shell (step_check says
# why these and not the others).
CHECK_SUITES=(test-cli.sh test-root.sh test-pam.sh)

die() { echo "steps.sh: $*" >&2; exit 1; }

usage() {
    echo "usage: steps.sh fetch | build | check | package <pkgdir>" >&2
    exit 1
}

step_fetch() {
    :
}

step_build() {
    local f
    for f in "$CLI" "$ROOT_CLI"; do
        [[ -f "$f" ]] || die "no src/${f##*/} in $ROOT, so nothing can be built"
        bash -n "$f" || die "src/${f##*/} does not parse"
    done
}

step_check() {
    local suite status
    [[ -f "$CLI" && -f "$ROOT_CLI" ]] || die "no src/jayos-hello and src/jayos-hello-root in $ROOT to check"
    # The commands, run the way the shell runs them, over stand-ins for howdy,
    # sudo and pkexec and files of the suites' own: never the machine's
    # camera, PAM directory or faces. A 2 is a failure here -- a suite saying
    # it examined nothing, over the commands about to be packaged. A case a
    # machine cannot ask -- a user namespace to be root in, a libpam that runs
    # a service from a directory -- is a counted skip inside a suite that
    # passes, not a 2. test-packaging.sh, test-release.sh and test-check.sh
    # hold the recipe and the release scripts rather than the commands a
    # package carries, so they are tools/check.sh's alone.
    for suite in "${CHECK_SUITES[@]}"; do
        [[ -f "$ROOT/tests/shell/$suite" ]] || die "no tests/shell/$suite to run the commands against"
        JAYOS_HELLO_CLI="$CLI" JAYOS_HELLO_ROOT_CLI="$ROOT_CLI" bash "$ROOT/tests/shell/$suite"
        status=$?
        (( status == 0 )) || die "tests/shell/$suite exited $status against the commands about to be packaged"
    done
}

step_package() {
    local pkgdir share
    [[ -n "${1:-}" ]] || usage
    pkgdir=$1
    share="$pkgdir/usr/share/$PKG"

    # /usr/bin itself: JayOS's face-unlock.sh hands its verbs to
    # /usr/bin/jayos-hello by that path, as its shell runs its other packages'
    # commands (its paths.sh's QS_PKG_BIN).
    install -Dm755 "$CLI" "$pkgdir/usr/bin/jayos-hello" || die "could not install src/jayos-hello"
    # Root's steps in root's directory, a program nobody runs by name: JayOS's
    # root helper runs it by this path, and refuses it anywhere else.
    install -Dm755 "$ROOT_CLI" "$pkgdir/usr/lib/$PKG/jayos-hello-root" \
        || die "could not install src/jayos-hello-root"

    # The lock screen's service, in both its forms: jayos-hello-root copies
    # one into /etc/pam.d, and jayos-hello compares the one there with it.
    install -d "$share/pam" || die "could not make the service's directory"
    install -m644 "$ROOT/pam/quickshell-lock-howdy" "$ROOT/pam/quickshell-lock-howdy-emitter" "$share/pam/" \
        || die "could not install the service"

    # The contract, for a machine that wants to compare what it runs against
    # what a desktop built on this vendored.
    install -d "$share/contract" || die "could not make the contract directory"
    install -m644 "$ROOT"/contract/* "$share/contract/" || die "could not install the contract"

    install -Dm644 "$ROOT/LICENSE" -t "$pkgdir/usr/share/licenses/$PKG/" || die "could not install the licence"
}

case "${1:-}" in
    fetch)   step_fetch ;;
    build)   step_build ;;
    check)   step_check ;;
    package) step_package "${2:-}" ;;
    *)       usage ;;
esac
