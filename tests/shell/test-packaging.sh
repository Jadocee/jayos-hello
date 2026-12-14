#!/usr/bin/env bash
#
# The package: its version, said in three places; what packaging/steps.sh
# installs against contract/files.txt; the gates its build and check put in
# front of a package; the recipe's calls of the steps and its lists; and its
# depends against the commands the two commands run. The other jayos-*
# packages' tests/shell/test-packaging.sh are the model, case for case where
# the packages agree.
#
#   tests/shell/test-packaging.sh
#
# RUN, not read: `steps.sh package` installs into a scratch pkgdir from a
# scratch copy of this tree, and what lands is held to contract/files.txt
# exactly -- a file installed that the list does not name fails, and so does a
# path the list names that nothing installed -- because JayOS reads that list
# to find the commands and the service. `steps.sh build` and `check` run over
# scratch trees, check against suites that only answer. The recipe's
# functions run with a steps.sh that writes down what it was asked.
#
# DEPENDS, RUN. Every verb of both commands is run with nothing on PATH but
# the commands of the packages the recipe's depends and optdepends name, each
# through a shim that writes down its name, so that a command no package
# there provides is "command not found", and a package there that the
# commands never run is named. howdy, sudo and pkexec are stand-ins, under
# their packages' names, so no case reaches a real camera, a real face or a
# real password; the rest are the machine's own, from /usr/bin where Arch
# puts them. Then the same verbs again with optdepends' commands gone, which
# the commands must run only where they are installed.
#
# Exit 0 when every case passes, 1 when any fails, 2 when it could not run.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
STEPS="$ROOT/packaging/steps.sh"
RECIPE="$ROOT/packaging/arch/PKGBUILD"
FILES="$ROOT/contract/files.txt"
CLI="$ROOT/src/jayos-hello"
ROOT_CLI="$ROOT/src/jayos-hello-root"
for f in "$STEPS" "$RECIPE" "$FILES" "$CLI" "$ROOT_CLI" "$ROOT/VERSION" "$ROOT/LICENSE" "$ROOT/contract/steps.txt" \
         "$ROOT/pam/quickshell-lock-howdy" "$ROOT/pam/quickshell-lock-howdy-emitter"; do
    [[ -r "$f" ]] || { echo "test-packaging not exercised: cannot read ${f#"$ROOT"/}" >&2; exit 2; }
done

WORK="$(mktemp -d "${TMPDIR:-/tmp}/jayos-hello-packaging.XXXXXX")" || exit 2
trap 'rm -rf "${WORK:?}"' EXIT

PASS=0
FAIL=0
SKIP=0
pass() { PASS=$((PASS + 1)); printf '  \033[32mok\033[0m   %s\n' "$1"; }
bad()  { FAIL=$((FAIL + 1)); printf '  \033[31mfail\033[0m %s\n' "$1"; }
skip() { printf '  skip %s\n' "$1"; SKIP=$((SKIP + 1)); }
check() { # check <what> <expected> <actual>
    if [[ "$2" == "$3" ]]; then pass "$1"; else
        bad "$1"; printf '         expected: %s\n' "$2"; printf '         actual:   %s\n' "$3"; fi
}
says() { if grep -qF -- "$2" <<< "$3"; then pass "$1"; else
             bad "$1"; printf '         wanted: %s\n' "$2"; printf '%s\n' "$3" | sed 's/^/         got:    /'; fi; }
# The recipe's array <name>=(...), one element a line, quotes dropped: makepkg
# reads it as bash, and so does this, in a shell of its own. The recipe is
# makepkg's file, whose linter is namcap, so ShellCheck is not sent into it.
# shellcheck source=/dev/null
recipe_array() { (source "$RECIPE" >/dev/null 2>&1; eval "printf '%s\n' \"\${$1[@]}\""); }

# ── one version, three places ────────────────────────────────────────────────
echo
echo "the version"
VERSION=$(head -n 1 "$ROOT/VERSION")
PKGVER=$(sed -n 's/^pkgver=//p' "$RECIPE")
check "VERSION is MAJOR.MINOR.PATCH" "1" "$([[ "$VERSION" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] && echo 1)"
check "the checkout recipe's pkgver is VERSION's, on one line" "$VERSION" "$PKGVER"
check "and so is the command's, written out" "$VERSION" "$(sed -n 's/^VERSION_TEXT=//p' "$CLI")"
check "which \`jayos-hello version\` prints" "$VERSION" "$(env -i PATH="/usr/bin:/bin" bash "$CLI" version 2>&1)"

# ── what package installs, against files.txt ─────────────────────────────────
echo
echo "steps.sh package, against contract/files.txt"
# A scratch tree: everything the steps read, so the cases change nothing of
# this checkout's.
TREE="$WORK/tree"
mkdir -p "$TREE/src"
cp -R "$ROOT/packaging" "$ROOT/contract" "$ROOT/pam" "$TREE/"
cp "$ROOT/LICENSE" "$ROOT/VERSION" "$TREE/"
cp -p "$CLI" "$ROOT_CLI" "$TREE/src/"

PKG="$WORK/pkg"
OUT=$(bash "$TREE/packaging/steps.sh" package "$PKG" 2>&1); ST=$?
check "package exits 0" 0 "$ST"
WANT=$(grep -vE '^[[:space:]]*(#|$)' "$FILES" | LC_ALL=C sort)
GOT=$( (cd "$PKG" && find . -type f -o -type l) | sed 's|^\./||' | LC_ALL=C sort)
check "it installs every path files.txt names, and nothing else" "$WANT" "$GOT"
EXTRA=$(comm -13 <(printf '%s\n' "$WANT") <(printf '%s\n' "$GOT"))
MISSING=$(comm -23 <(printf '%s\n' "$WANT") <(printf '%s\n' "$GOT"))
[[ -n "$EXTRA" ]] && printf '         installed, not listed: %s\n' "${EXTRA//$'\n'/ }"
[[ -n "$MISSING" ]] && printf '         listed, not installed: %s\n' "${MISSING//$'\n'/ }"
check "the two commands are 755, everything else 644" "755 755|" \
    "$(stat -c %a "$PKG/usr/bin/jayos-hello" "$PKG/usr/lib/jayos-hello/jayos-hello-root" | paste -sd' ' -)|$(
        cd "$PKG" && find . -type f ! -path './usr/bin/jayos-hello' ! -path './usr/lib/jayos-hello/jayos-hello-root' ! -perm 644 | paste -sd' ' -)"
check "and every directory 755, so nobody but root writes where the root steps' program is" "" \
    "$(cd "$PKG" && find . -type d ! -perm 755 | paste -sd' ' -)"
check "each command installed is the tree's, byte for byte" "same|same" \
    "$(cmp -s "$CLI" "$PKG/usr/bin/jayos-hello" && echo same || echo changed)|$(cmp -s "$ROOT_CLI" "$PKG/usr/lib/jayos-hello/jayos-hello-root" && echo same || echo changed)"
check "and so is each form of the service" "" \
    "$(for f in quickshell-lock-howdy quickshell-lock-howdy-emitter; do cmp -s "$ROOT/pam/$f" "$PKG/usr/share/jayos-hello/pam/$f" || echo "$f"; done)"
check "the contract it installs lists itself: files.txt names every file in contract/" "" \
    "$(cd "$ROOT/contract" && for f in *; do grep -qxF "usr/share/jayos-hello/contract/$f" "$FILES" || echo "$f"; done)"
check "and the contract installed is the tree's, byte for byte" "" \
    "$(cd "$ROOT/contract" && for f in *; do cmp -s "$f" "$PKG/usr/share/jayos-hello/contract/$f" || echo "$f"; done)"
check "the paths the commands use by default are the ones the package installs" "" \
    "$(for p in /usr/lib/jayos-hello/jayos-hello-root /usr/share/jayos-hello; do
           grep -q "^jayos-hello[a-z-]* JAYOS_HELLO_[A-Z_]* $p\$" "$ROOT/contract/runtime.txt" || echo "$p not in runtime.txt"
           [[ -e "$PKG$p" ]] || echo "$p not installed"
       done)"

OUT=$(bash "$TREE/packaging/steps.sh" package 2>&1); ST=$?
check "package with no pkgdir: refused, with the usage" "1" "$ST"
says "naming the verbs" "usage: steps.sh fetch | build | check | package <pkgdir>" "$OUT"
OUT=$(bash "$TREE/packaging/steps.sh" frobnicate 2>&1); ST=$?
check "a verb steps.sh does not have: refused" 1 "$ST"
for f in jayos-hello jayos-hello-root; do
    mv "$TREE/src/$f" "$WORK/cli.away"
    OUT=$(bash "$TREE/packaging/steps.sh" package "$WORK/pkg-$f" 2>&1); ST=$?
    check "package with no src/$f: refused, saying so" "1|1" "$ST|$(grep -c "could not install src/$f" <<<"$OUT")"
    mv "$WORK/cli.away" "$TREE/src/$f"
done
mv "$TREE/pam/quickshell-lock-howdy-emitter" "$WORK/pam.away"
OUT=$(bash "$TREE/packaging/steps.sh" package "$WORK/pkg-pam" 2>&1); ST=$?
check "package with a form of the service missing: refused" "1|1" "$ST|$(grep -c 'could not install the service' <<<"$OUT")"
mv "$WORK/pam.away" "$TREE/pam/quickshell-lock-howdy-emitter"

# ── fetch and build ──────────────────────────────────────────────────────────
echo
echo "steps.sh fetch and build"
BEFORE=$(cd "$TREE" && find . -printf '%p %s %T@\n' | sort)
OUT=$(bash "$TREE/packaging/steps.sh" fetch 2>&1); ST=$?
check "fetch: nothing to fetch, so exit 0, nothing said and nothing changed" "0||same" \
    "$ST|$OUT|$([[ "$(cd "$TREE" && find . -printf '%p %s %T@\n' | sort)" == "$BEFORE" ]] && echo same || echo changed)"
OUT=$(bash "$TREE/packaging/steps.sh" build 2>&1); ST=$?
check "build: both commands parse, so exit 0" "0|" "$ST|$OUT"
for f in jayos-hello jayos-hello-root; do
    cp -p "$TREE/src/$f" "$WORK/cli.keep"
    printf '\ncase x in\n' >> "$TREE/src/$f"
    OUT=$(bash "$TREE/packaging/steps.sh" build 2>&1); ST=$?
    check "src/$f that does not parse: refused, saying so" "1|1" "$ST|$(grep -c "src/$f does not parse" <<<"$OUT")"
    mv "$WORK/cli.keep" "$TREE/src/$f"
done
mv "$TREE/src/jayos-hello-root" "$WORK/cli.away"
OUT=$(bash "$TREE/packaging/steps.sh" build 2>&1); ST=$?
check "and no root steps' program at all: refused" "1|1" "$ST|$(grep -c 'no src/jayos-hello-root' <<< "$OUT")"
mv "$WORK/cli.away" "$TREE/src/jayos-hello-root"

# ── the gates check puts in front of a package ───────────────────────────────
echo
echo "steps.sh check"
# Suites that answer as a file says and write down which commands they were
# handed: the gates are steps.sh's, and what the suites find is their own
# business.
mkdir -p "$TREE/tests/shell"
SUITES=$(sed -n 's/^CHECK_SUITES=(\(.*\))$/\1/p' "$STEPS")
for s in $SUITES; do
    printf '#!/usr/bin/env bash\nprintf "%%s %%s %%s\\n" %q "$JAYOS_HELLO_CLI" "$JAYOS_HELLO_ROOT_CLI" >> %q\nexit "$(cat %q 2>/dev/null || echo 0)"\n' \
        "$s" "$WORK/suite.cli" "$WORK/suite.status" > "$TREE/tests/shell/$s"
done
: > "$WORK/suite.cli"
OUT=$(bash "$TREE/packaging/steps.sh" check 2>&1); ST=$?
check "every suite passing: exit 0" 0 "$ST"
check "and every suite check runs was handed the tree's two commands" \
    "$(for s in $SUITES; do printf '%s %s %s|' "$s" "$TREE/src/jayos-hello" "$TREE/src/jayos-hello-root"; done | sed 's/|$//')" \
    "$(paste -sd'|' "$WORK/suite.cli")"
check "which are the suites of the commands and the service" "test-cli.sh test-root.sh test-pam.sh" "$SUITES"
echo 1 > "$WORK/suite.status"
OUT=$(bash "$TREE/packaging/steps.sh" check 2>&1); ST=$?
check "a suite failing: refused" 1 "$ST"
echo 2 > "$WORK/suite.status"
OUT=$(bash "$TREE/packaging/steps.sh" check 2>&1); ST=$?
check "and its 2 is a failure too, over the commands about to be packaged" 1 "$ST"
says "saying the suite's status" "tests/shell/test-cli.sh exited 2" "$OUT"
rm -f "$WORK/suite.status"
mv "$TREE/tests/shell/test-root.sh" "$WORK/suite.away"
OUT=$(bash "$TREE/packaging/steps.sh" check 2>&1); ST=$?
check "a suite that is not there: refused" "1|1" "$ST|$(grep -c 'no tests/shell/test-root.sh' <<< "$OUT")"
mv "$WORK/suite.away" "$TREE/tests/shell/test-root.sh"

# ── the recipe calls the steps, and nothing else ─────────────────────────────
echo
echo "packaging/arch/PKGBUILD"
# Its functions, run as makepkg runs them -- each in its own errexit shell --
# with startdir in a scratch tree whose steps.sh writes down what it is asked.
RT="$WORK/recipe"
mkdir -p "$RT/packaging/arch"
cp "$RECIPE" "$RT/packaging/arch/PKGBUILD"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> %q\n' "$WORK/steps.calls" > "$RT/packaging/steps.sh"
: > "$WORK/steps.calls"
for fn in prepare build check package; do
    (cd "$RT/packaging/arch" && startdir="$RT/packaging/arch" srcdir="$WORK/src" pkgdir="$WORK/pkgdir" \
        bash -eE -c "source ./PKGBUILD; $fn") || bad "the recipe's $fn() failed"
done
check "prepare, build, check and package call fetch, build, check and package <pkgdir>" \
    "fetch|build|check|package $WORK/pkgdir" "$(paste -sd'|' "$WORK/steps.calls")"
check "every verb it calls is one contract/steps.txt lists" "" \
    "$(cut -d' ' -f1 "$WORK/steps.calls" | while IFS= read -r v; do
        grep -vE '^#' "$ROOT/contract/steps.txt" | cut -d' ' -f1 | grep -xF "$v" >/dev/null || echo "$v"; done)"
check "arch: any, for bash scripts" "any" "$(recipe_array arch | paste -sd' ' -)"
check "makedepends: git, for JayOS's recipe's source line" "git" "$(recipe_array makedepends | paste -sd' ' -)"
check "checkdepends: python and util-linux, which the PAM and root suites run" "python util-linux" \
    "$(recipe_array checkdepends | paste -sd' ' -)"
check "options: !debug, since nothing is compiled" "!debug" "$(recipe_array options | paste -sd' ' -)"
check "licence: MIT" "MIT" "$(recipe_array license | paste -sd' ' -)"
check "and no install file: nothing runs when it lands" "" "$(sed -n 's/^install=//p' "$RECIPE")"
check "every optdepends entry says what it is for" "" \
    "$(recipe_array optdepends | grep -vE '^[a-z0-9-]+: [^ ]' || true)"

# ── depends, against the commands the commands run ───────────────────────────
echo
echo "depends and optdepends, against what the commands run"
DEPENDS=$(recipe_array depends | paste -sd' ' -)
OPTIONAL=$(recipe_array optdepends | sed 's/:.*//' | paste -sd' ' -)

# The commands each package provides that a script might run, on Arch. Not
# every command of every package: enough that a command the code takes up is
# found in its package, and a command found in no package here fails.
declare -A PROVIDES=(
    [bash]="bash sh"
    [coreutils]="[ basename cat chmod chown cp cut date dd df dirname du echo env false head id install ln ls
                 mkdir mktemp mv printf readlink realpath rm rmdir sleep sort stat tail tee test touch tr true
                 uname uniq wc whoami"
    [grep]="grep egrep fgrep"
    [diffutils]="cmp diff diff3 sdiff"
    [howdy]="howdy"
    [sudo]="sudo sudoedit"
    [polkit]="pkexec"
    [linux-enable-ir-emitter]="linux-enable-ir-emitter"
)
declare -A OWNER=()
for p in "${!PROVIDES[@]}"; do
    for c in ${PROVIDES[$p]}; do OWNER[$c]=$p; done
done
STANDINS=(howdy sudo pkexec)

TOUR="$WORK/tour"
TRACE="$TOUR/trace"
mkdir -p "$TOUR/standins" "$TOUR/shims" "$TOUR/pam.d" "$TOUR/lib" "$TOUR/dev" "$TOUR/share/pam"
cp "$ROOT/pam/"* "$TOUR/share/pam/"
: > "$TRACE"
: > "$TOUR/lib/pam_howdy.so"
ln -s /dev/null "$TOUR/dev/video2"
MACHINE_PATH=$PATH

# The stand-ins, each writing down its name, then answering as the commands
# need to go on; with the machine's PATH for their own commands, so that
# nothing they run is counted as the commands'. sudo and pkexec run what they
# are handed, on the tour's PATH, so what they run is the commands'.
standin() { # standin <name> <body>
    printf '#!/bin/bash\nPATH_SEEN=$PATH\nPATH=%q\nprintf "%%s\\n" %q >> "$TRACE"\n%s\n' "$MACHINE_PATH" "$1" "$2" > "$TOUR/standins/$1"
    chmod +x "$TOUR/standins/$1"
}
standin howdy 'exit 0'
standin sudo '[[ "$*" == *"-l -l"* ]] && { echo "(root) NOPASSWD: ALL"; exit 0; }; [[ "$1" == -n ]] && shift; PATH=$PATH_SEEN exec "$@"'
standin pkexec 'PATH=$PATH_SEEN exec "$@"'

# A shim for each command of every package depends and optdepends name, but
# the stand-ins: it writes down its name and runs the machine's program,
# looked for first in /usr/bin and /bin, where Arch's packages put them.
for p in $DEPENDS $OPTIONAL; do
    for c in ${PROVIDES[$p]:-}; do
        [[ " ${STANDINS[*]} " == *" $c "* ]] && continue
        real=$(PATH="/usr/bin:/bin:$MACHINE_PATH" command -v "$c" 2>/dev/null) || continue
        [[ "$real" == /* ]] || continue
        printf '#!/bin/sh\nprintf "%%s\\n" %s >> "$TRACE"\nexec %s "$@"\n' "$c" "$real" > "$TOUR/shims/$c"
        chmod +x "$TOUR/shims/$c"
    done
done
TOUR_PATH="$TOUR/standins:$TOUR/shims"

# A command that is not there is written down by bash's own handler for one,
# defined in the file BASH_ENV names, which a non-interactive bash -- each
# command's #! -- reads as it starts.
MISSING="$TOUR/missing"
: > "$MISSING"
printf 'command_not_found_handle() { printf "%%s\\n" "$1" >> %q; return 127; }\n' "$MISSING" > "$TOUR/bash-env"

# tour <command> <verb> [<arg>...]: the command, run by its own #! as a
# package runs it, with nothing but those on PATH. jayos-hello-root runs as
# root, so it is toured where this suite is root, and through unshare -r
# where a user namespace can be made.
AS_ROOT=()
if (( EUID != 0 )); then
    # By its path: the tour's PATH holds only the packages' commands.
    UNSHARE=$(command -v unshare 2>/dev/null) || UNSHARE=""
    if [[ -n "$UNSHARE" ]] && "$UNSHARE" -r true 2>/dev/null; then AS_ROOT=("$UNSHARE" -r); else AS_ROOT=(none); fi
fi
tour() {
    local prog=$1
    shift
    local -a envs=(HOME="$TOUR" USER=tour PATH="${TOUR_RUN_PATH:-$TOUR_PATH}" TRACE="$TRACE" BASH_ENV="$TOUR/bash-env"
                   JAYOS_HELLO_PAM_SERVICE="$TOUR/pam.d/quickshell-lock-howdy" JAYOS_HELLO_PAM_DIR="$TOUR/pam.d"
                   JAYOS_HELLO_PAM_MODULES="$TOUR/lib/pam_howdy.so" JAYOS_HELLO_SHARE="$TOUR/share"
                   JAYOS_HELLO_ROOT="$TOUR/root-steps" JAYOS_HELLO_DEV_ROOT="$TOUR"
                   JAYOS_HELLO_EMITTER="$TOUR/no-emitter")
    if [[ "$prog" == "$ROOT_CLI" && ${#AS_ROOT[@]} -eq 2 ]]; then
        env -i "${envs[@]}" "${AS_ROOT[@]}" "$prog" "$@" >> "$TOUR/out" 2>> "$TOUR/err" </dev/null
    else
        env -i "${envs[@]}" "$prog" "$@" >> "$TOUR/out" 2>> "$TOUR/err" </dev/null
    fi
}
cp "$ROOT_CLI" "$TOUR/root-steps"
every_verb() {
    tour "$CLI" version
    tour "$CLI" status
    tour "$CLI" trust
    tour "$CLI" enrol
    tour "$CLI" enrol Glasses
    tour "$CLI" test
    tour "$CLI" forget
    tour "$CLI" frobnicate
    if [[ "${AS_ROOT[0]:-}" != none ]]; then
        tour "$ROOT_CLI" device /dev/video2
        tour "$ROOT_CLI" service
        tour "$ROOT_CLI" service
        tour "$CLI" off
        tour "$ROOT_CLI" off
    fi
}
every_verb
RAN=$(sort -u "$TRACE")
check "every verb ran, and found every command it runs among those depends and optdepends name" "|" \
    "$(sort -u "$MISSING" | paste -sd' ' -)|$(grep -E 'command not found|No such file' "$TOUR/err" | sort -u)"
check "every command they ran is one a package there provides" "" \
    "$(while IFS= read -r c; do
           [[ " $DEPENDS $OPTIONAL " == *" ${OWNER[$c]:-none} "* ]] || printf '%s ' "$c"
       done <<<"$RAN")"
if [[ "${AS_ROOT[0]:-}" == none ]]; then
    skip "every package depends names, against the root steps' program not exercised: no user namespace to be root in"
else
    check "and every package depends names gave them a command they ran" "" \
        "$(for p in $DEPENDS; do
               hit=""
               for c in ${PROVIDES[$p]:-}; do grep -qxF -- "$c" <<<"$RAN" && { hit=1; break; }; done
               [[ -n "$hit" ]] || printf '%s ' "$p"
           done)"
fi
# Of the optdepends, sudo is what status asks whether a face is enrolled
# through, and enrol's way of asking where a rule needs no password; pkexec
# and the emitter's tool run only where sudo cannot ask, and on a machine
# with an emitter, neither of which this tour is.
check "  as did sudo, of the optdepends" "sudo" "$(grep -xF sudo <<<"$RAN")"
check "  bash among them, by the commands' own #!" "bash" "$(grep -xF bash <<<"$RAN")"

# And optdepends' commands gone: the same verbs, nothing missing, since the
# commands ask for each before they run it.
mkdir -p "$TOUR/required" "$TOUR/shims-required"
for c in "${STANDINS[@]}"; do
    [[ " $DEPENDS " == *" ${OWNER[$c]} "* ]] && ln -s "$TOUR/standins/$c" "$TOUR/required/$c"
done
for f in "$TOUR/shims"/*; do
    [[ " $DEPENDS " == *" ${OWNER[${f##*/}]} "* ]] && ln -s "$f" "$TOUR/shims-required/${f##*/}"
done
: > "$TOUR/err"; : > "$TOUR/out"; : > "$MISSING"
TOUR_RUN_PATH="$TOUR/required:$TOUR/shims-required"
every_verb
check "with what optdepends names not installed, every verb still finds every command it runs" "|" \
    "$(sort -u "$MISSING" | paste -sd' ' -)|$(grep -E 'command not found|No such file' "$TOUR/err" | sort -u)"
if (( EUID == 0 )); then
    skip "enrol with neither sudo nor pkexec not exercised: this run is root's, which needs neither"
else
    says "  and enrol says there is nothing to ask for root with" "nothing here can ask for root" "$(cat "$TOUR/err")"
fi
unset TOUR_RUN_PATH

echo
SKIPPED=""
(( SKIP > 0 )) && SKIPPED=", $SKIP not exercised"
if (( FAIL )); then
    printf '  \033[31m%d passed, %d failed%s\033[0m\n' "$PASS" "$FAIL" "$SKIPPED"
    exit 1
fi
printf '  \033[32m%d passed%s\033[0m\n' "$PASS" "$SKIPPED"
exit 0
