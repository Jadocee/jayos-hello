#!/usr/bin/env bash
#
# jayos-hello, the person's command, run as the shell runs it: over stand-ins
# for howdy, sudo, sudo-rs and pkexec, and a service, a module and a package
# directory of the suite's own -- never the machine's camera, PAM directory or
# faces.
#
#   tests/shell/test-cli.sh
#
# JAYOS_HELLO_CLI names the command to run, which packaging/steps.sh's check
# sets to the tree's; with none, this tree's src/jayos-hello.
#
# What it holds: status's object, key for key and in contract/status-keys.txt's
# order, over every state the lock screen's two files and howdy's models can
# be in; that status asks root only with sudo -n, and reads "could not tell"
# as unknown rather than no; trust's lines; enrol, test, forget and off run as
# root the way each way of asking allows, and the root steps' program for off;
# version; and every verb contract/verbs.txt lists answering as one.
#
# Exit 0 when every case passes, 1 when any fails, 2 when it could not run.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CLI="${JAYOS_HELLO_CLI:-$ROOT/src/jayos-hello}"
for f in "$CLI" "$ROOT/contract/verbs.txt" "$ROOT/contract/status-keys.txt" "$ROOT/pam/quickshell-lock-howdy"; do
    [[ -r "$f" ]] || { echo "test-cli not exercised: cannot read $f" >&2; exit 2; }
done
command -v python3 >/dev/null 2>&1 || { echo "test-cli not exercised: no python3 to read the JSON with" >&2; exit 2; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/jayos-hello-cli.XXXXXX")" || exit 2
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

# The box: a bin of stand-ins first on PATH, each writing down how it was run
# in calls.log; a service and a module of the box's own; and the package's
# directory, its pam/ the tree's.
BIN="$WORK/bin"
SHARE="$WORK/share"
mkdir -p "$BIN" "$SHARE/pam" "$WORK/lib/security" "$WORK/pam.d"
cp "$ROOT/pam/quickshell-lock-howdy" "$ROOT/pam/quickshell-lock-howdy-emitter" "$SHARE/pam/"
CALLS="$WORK/calls.log"
SERVICE="$WORK/pam.d/quickshell-lock-howdy"
MODULE="$WORK/lib/security/pam_howdy.so"
EMITTER="$WORK/linux-enable-ir-emitter"

# howdy: `list --plain` prints models.txt, and every call is written down.
cat > "$BIN/howdy" <<EOF
#!/bin/bash
printf 'howdy %s\n' "\$*" >> "$CALLS"
[[ "\$1 \${2:-}" == "list --plain" ]] && cat "$WORK/models.txt" 2>/dev/null
exit "\$(cat "$WORK/howdy.status" 2>/dev/null || echo 0)"
EOF
# sudo: -l -l prints listing.txt, which may hold NOPASSWD; anything else is
# run, as root would run it, by a stand-in that does not ask.
cat > "$BIN/sudo" <<EOF
#!/bin/bash
printf '%s %s\n' "\${0##*/}" "\$*" >> "$CALLS"
if [[ "\$*" == *"-l -l"* ]]; then cat "$WORK/listing.txt" 2>/dev/null; exit 0; fi
[[ "\$1" == -n ]] && shift
exec "\$@"
EOF
cp "$BIN/sudo" "$WORK/sudo-rs"
cat > "$BIN/pkexec" <<EOF
#!/bin/bash
printf 'pkexec %s\n' "\$*" >> "$CALLS"
exec "\$@"
EOF
# The root steps' program, which off runs: written down, and answering as
# jayos-hello-root does.
cat > "$WORK/jayos-hello-root" <<EOF
#!/bin/bash
printf 'root %s\n' "\$*" >> "$CALLS"
echo "note face unlock is off"
EOF
chmod +x "$BIN"/* "$WORK/sudo-rs" "$WORK/jayos-hello-root"

# THE MACHINE'S OWN sudo, sudo-rs AND pkexec OUT OF REACH. The command takes
# sudo-rs wherever one is installed, and a machine can have one beside sudo:
# Arch's package installs it so, and on Ubuntu 26.04 it is the default sudo,
# at /usr/bin/sudo-rs on GitHub's runner. With /usr/bin on the command's PATH,
# that real one answered in place of the stand-ins, its listing named no rule
# the suite wrote, and six cases read pkexec or nothing where sudo -n was
# asked. So the command's PATH is the stand-ins, then links to every other
# command the machine has, and none of the ones they stand in for.
SYS="$WORK/sys"
mkdir -p "$SYS"
for f in /usr/bin/* /bin/*; do
    n=${f##*/}
    case "$n" in sudo|sudo-rs|pkexec|howdy|linux-enable-ir-emitter) continue ;; esac
    [[ -e "$SYS/$n" || ! -x "$f" ]] || ln -s "$f" "$SYS/$n"
done
CMD_PATH="$BIN:$SYS"

# AS SOMEBODY WHO IS NOT ROOT. The command runs a step itself where it is
# root already, so a run of this suite as root would never reach sudo or
# pkexec. There it runs the command as uid 65534 through setpriv, over a box
# that uid can write.
AS=()
if (( EUID == 0 )); then
    if command -v setpriv >/dev/null 2>&1 && setpriv --reuid=65534 --regid=65534 --clear-groups true 2>/dev/null; then
        AS=(setpriv --reuid=65534 --regid=65534 --clear-groups)
        chmod 755 "$WORK"
    else
        echo "test-cli not exercised: run as root, with no setpriv to run the command as somebody else" >&2
        exit 2
    fi
fi
# Every directory of the box, and the log, writable by that uid; the files
# keep their modes, since a mode is what trust and status read.
fix_modes() {
    (( EUID == 0 )) || return 0
    find "$WORK" -type d -exec chmod a+rwx {} +
    touch "$CALLS" && chmod a+rw "$CALLS"
}

# run <verb...>: the command with the box's environment; stdin from nowhere,
# so no case is a terminal unless it asks for one.
run() {
    fix_modes
    ${AS[@]+"${AS[@]}"} env -i HOME="$WORK" USER=tester PATH="$CMD_PATH" \
        JAYOS_HELLO_PAM_SERVICE="$SERVICE" JAYOS_HELLO_PAM_MODULES="$MODULE $WORK/lib2/pam_howdy.so" \
        JAYOS_HELLO_SHARE="$SHARE" JAYOS_HELLO_ROOT="$WORK/jayos-hello-root" JAYOS_HELLO_EMITTER="$EMITTER" \
        bash "$CLI" "$@" </dev/null
}
# field <json> <key>: the value, as Python reads it, "MISSING" where it is not
# there and "BAD" where the line is not one JSON object.
field() {
    python3 -I -c 'import json, sys
try:
    d = json.loads(sys.argv[1])
except Exception:
    print("BAD"); sys.exit()
v = d.get(sys.argv[2], "MISSING") if isinstance(d, dict) else "BAD"
print(json.dumps(v) if not isinstance(v, str) else v)' "$1" "$2"
}
keys() { python3 -I -c 'import json, sys; print(" ".join(json.loads(sys.argv[1])))' "$1" 2>/dev/null || echo BAD; }
contract_list() { grep -vE '^[[:space:]]*(#|$)' "$1" | paste -sd' ' -; }
# calls <pattern>: how many lines of the call log match, 0 where nothing has
# written one yet.
calls() { local n=0; [[ -f "$CALLS" ]] && n=$(grep -cE -- "$1" "$CALLS"); echo "${n:-0}"; }

reset() { rm -f "$CALLS" "$SERVICE" "$MODULE" "$WORK/models.txt" "$WORK/listing.txt" "$WORK/howdy.status" "$EMITTER"; }

# ── the box ──────────────────────────────────────────────────────────────────
echo
echo "the box"
check "the command's PATH finds the stand-ins' sudo and pkexec, and no sudo-rs of the machine's" \
    "$BIN/sudo|$BIN/pkexec" \
    "$(env -i PATH="$CMD_PATH" bash -c 'command -v sudo; command -v pkexec; command -v sudo-rs' | paste -sd'|' -)"

# ── status ───────────────────────────────────────────────────────────────────
echo
echo "status"
reset
mv "$BIN/howdy" "$WORK/howdy.away"
OUT=$(run status); ST=$?
check "nothing installed: exit 0, one line" "0|1" "$ST|$(grep -c . <<<"$OUT")"
check "its keys are contract/status-keys.txt's, in that order" "$(contract_list "$ROOT/contract/status-keys.txt")" "$(keys "$OUT")"
check "hello, the version, and howdy, the module and the service not there" \
    "true|$(sed -n 's/^VERSION_TEXT=//p' "$CLI")|false||false|false|false|no|false|no|false" \
    "$(for k in hello version installed module moduleTrusted serviceInstalled serviceTrusted serviceCurrent emitter enrolled ready; do field "$OUT" "$k"; done | paste -sd'|' -)"
check "  the service's path the one it would read" "$SERVICE" "$(field "$OUT" service)"
check "  and with no howdy, no face is enrolled, asked of nobody" "no|0" \
    "$(field "$OUT" enrolled)|$(calls .)"
mv "$WORK/howdy.away" "$BIN/howdy"

reset
: > "$MODULE"
cp "$SHARE/pam/quickshell-lock-howdy" "$SERVICE"
OUT=$(run status)
check "howdy, a module and the service this machine is given: installed, both there, current" \
    "true|$MODULE|true|yes" \
    "$(field "$OUT" installed)|$(field "$OUT" module)|$(field "$OUT" serviceInstalled)|$(field "$OUT" serviceCurrent)"
if (( EUID == 0 )); then
    skip "files the suite owns read as untrusted not exercised: this run is root's, so its files are root's"
else
    check "  the two files the suite's, not root's: neither trusted, so not ready" "false|false|false" \
        "$(field "$OUT" moduleTrusted)|$(field "$OUT" serviceTrusted)|$(field "$OUT" ready)"
fi
printf '\n# changed\n' >> "$SERVICE"
check "a service that differs from the one shipped: not current" "no" "$(field "$(run status)" serviceCurrent)"
cp "$SHARE/pam/quickshell-lock-howdy" "$SERVICE"
printf '#!/bin/sh\n' > "$EMITTER"; chmod +x "$EMITTER"
OUT=$(run status)
check "the emitter's tool installed: the emitter says so, and the plain service is not current" "true|no" \
    "$(field "$OUT" emitter)|$(field "$OUT" serviceCurrent)"
cp "$SHARE/pam/quickshell-lock-howdy-emitter" "$SERVICE"
check "  the service with the emitter's line is" "yes" "$(field "$(run status)" serviceCurrent)"
rm -f "$EMITTER"
check "and the emitter's line with the tool gone: not current, since its pam_exec names nothing" "no" \
    "$(field "$(run status)" serviceCurrent)"
mv "$SHARE/pam/quickshell-lock-howdy" "$WORK/pam.away"
check "a package copy that cannot be read: unknown, since nothing was compared" "unknown" \
    "$(field "$(run status)" serviceCurrent)"
mv "$WORK/pam.away" "$SHARE/pam/quickshell-lock-howdy"
rm -f "$SERVICE"
check "no service at all: not current" "no" "$(field "$(run status)" serviceCurrent)"
rm -f "$MODULE"
mkdir -p "$WORK/lib2"; : > "$WORK/lib2/pam_howdy.so"
check "the module in its second place is found there" "$WORK/lib2/pam_howdy.so" "$(field "$(run status)" module)"
rm -rf "$WORK/lib2"

echo
echo "status: whether a face is enrolled, which needs root to read"
reset
: > "$WORK/listing.txt"
OUT=$(run status)
check "sudo would ask for a password: unknown, not no" "unknown" "$(field "$OUT" enrolled)"
check "  and howdy's models were not asked for" "0" "$(calls '^howdy')"
printf 'User tester may run the following commands:\n    (root) NOPASSWD: /usr/bin/howdy\n' > "$WORK/listing.txt"
printf '1,2026-12-14,Face\n' > "$WORK/models.txt"
: > "$CALLS"
OUT=$(run status)
check "a rule with no password, and a model: yes" "yes" "$(field "$OUT" enrolled)"
check "  asked of this user, with sudo -n every time" "sudo -n -l -l howdy|sudo -n howdy list --plain -U tester|howdy list --plain -U tester" \
    "$(grep -vE '^$' "$CALLS" | paste -sd'|' -)"
: > "$WORK/models.txt"
check "  and no model: no" "no" "$(field "$(run status)" enrolled)"
check "status never asks for a password: every sudo it ran had -n" "" \
    "$(grep -E '^sudo' "$CALLS" | grep -v ' -n ' || true)"
cp "$WORK/sudo-rs" "$BIN/sudo-rs"
: > "$CALLS"
run status >/dev/null
check "sudo-rs where it is installed beside sudo" "sudo-rs" "$(cut -d' ' -f1 "$CALLS" | sort -u | grep -v howdy)"
rm -f "$BIN/sudo-rs"

# ── trust ────────────────────────────────────────────────────────────────────
echo
echo "trust"
reset
OUT=$(run trust)
check "neither file there: the service missing, and pam_howdy.so missing" \
    "missing: $SERVICE|missing: pam_howdy.so" "$(paste -sd'|' <<<"$OUT")"
: > "$MODULE"; cp "$SHARE/pam/quickshell-lock-howdy" "$SERVICE"
if (( EUID == 0 )); then
    chmod 644 "$SERVICE" "$MODULE"
    check "both root's and writable by nobody else: trusted" "trusted: $SERVICE|trusted: $MODULE" \
        "$(run trust | paste -sd'|' -)"
    chmod 666 "$MODULE"
    check "  a module others may write: untrusted" "untrusted: $MODULE" "$(run trust | tail -n 1)"
else
    check "both the suite's, not root's: untrusted" "untrusted: $SERVICE|untrusted: $MODULE" \
        "$(run trust | paste -sd'|' -)"
fi

# ── the root steps ───────────────────────────────────────────────────────────
echo
echo "enrol, test, forget and off: as root, by whichever way can ask"
reset
printf 'User tester may run the following commands:\n    (root) NOPASSWD: ALL\n' > "$WORK/listing.txt"
run enrol >/dev/null; ST=$?
check "enrol, with a rule that needs no password: sudo -n howdy add, nothing else" "0|sudo -n howdy add|howdy add" \
    "$ST|$(grep -vE -- '-l -l' "$CALLS" | paste -sd'|' -)"
: > "$CALLS"
run enrol Glasses >/dev/null
check "  with a label: howdy add <label>, one argument" "howdy add Glasses" "$(grep '^howdy' "$CALLS")"
: > "$CALLS"
# shellcheck disable=SC2065 # `test` is the command's verb, handed to run, not test(1)
run test >/dev/null; run forget >/dev/null
check "test and forget: howdy test and howdy clear" "howdy test|howdy clear" "$(grep '^howdy' "$CALLS" | paste -sd'|' -)"
: > "$WORK/listing.txt"; : > "$CALLS"
run enrol >/dev/null
check "no rule, and no terminal: pkexec, which can put a dialog on screen" "pkexec howdy add" "$(grep '^pkexec' "$CALLS")"
echo 3 > "$WORK/howdy.status"
# shellcheck disable=SC2065 # the command's verb, as above
run test >/dev/null; ST=$?
check "  and the step's own status is the answer" "3" "$ST"
rm -f "$WORK/howdy.status"
if command -v script >/dev/null 2>&1; then
    : > "$CALLS"
    fix_modes
    # SHELL, since script(1) runs the command through it, and with none the
    # passwd entry's, which for uid 65534 is nologin.
    ${AS[@]+"${AS[@]}"} env -i HOME="$WORK" USER=tester PATH="$CMD_PATH" CLI="$CLI" SHELL=/bin/bash \
        JAYOS_HELLO_PAM_SERVICE="$SERVICE" JAYOS_HELLO_SHARE="$SHARE" \
        script -qec 'bash "$CLI" forget' /dev/null >/dev/null 2>&1
    check "in a terminal: sudo, which asks there, and no sudo -n" "sudo howdy clear" \
        "$(grep -E '^(sudo|pkexec)' "$CALLS" | paste -sd'|' -)"
else
    skip "the terminal's way of asking not exercised: no script(1) to give the command a terminal"
fi
mv "$BIN/howdy" "$WORK/howdy.away"
: > "$CALLS"
OUT=$(run enrol 2>&1); ST=$?
check "no howdy: enrol says so and exits 1, asking nobody" "1|0" "$ST|$(calls '^(sudo|pkexec) [^-]')"
says "  naming the setup that installs it" "howdy is not installed" "$OUT"
mv "$WORK/howdy.away" "$BIN/howdy"

reset
OUT=$(run off); ST=$?
check "off with no service: already off, exit 0, nothing run as root" "0|0" "$ST|$(calls '^root')"
says "  saying so" "face unlock is already off" "$OUT"
cp "$SHARE/pam/quickshell-lock-howdy" "$SERVICE"
printf 'User tester may run the following commands:\n    (root) NOPASSWD: ALL\n' > "$WORK/listing.txt"
OUT=$(run off); ST=$?
check "off with the service: the root steps' program's off, through sudo -n" "0|sudo -n $WORK/jayos-hello-root off|root off" \
    "$ST|$(grep -vE -- '-l -l' "$CALLS" | paste -sd'|' -)"

# ── version, and the verbs the contract lists ────────────────────────────────
echo
echo "version, and the dispatch against contract/verbs.txt"
check "version prints VERSION_TEXT, one line" "$(sed -n 's/^VERSION_TEXT=//p' "$CLI")" "$(run version)"
check "  which is MAJOR.MINOR.PATCH" "1" "$([[ "$(run version)" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] && echo 1)"
OUT=$(run frobnicate 2>&1); ST=$?
check "an unknown verb: the usage on stderr, and 2" "2" "$ST"
says "  naming the verbs" "usage: jayos-hello status | trust | enrol [label] | test | forget | off | version" "$OUT"
check "with no verb: status" "true" "$(field "$(run)" hello)"
reset
printf 'User tester may run the following commands:\n    (root) NOPASSWD: ALL\n' > "$WORK/listing.txt"
UNANSWERED=""
for v in $(contract_list "$ROOT/contract/verbs.txt"); do
    grep -q '^usage: jayos-hello' < <(run "$v" 2>&1) && UNANSWERED+="$v "
done
check "every verb contract/verbs.txt lists is one the command answers" "" "$UNANSWERED"
if bash "$ROOT/tools/contract.sh" >/dev/null 2>&1; then
    pass "contract/ is what the code says"
else
    bad "contract/ is what the code says"
    bash "$ROOT/tools/contract.sh" | sed 's/^/         /'
fi

echo
SKIPPED=""
(( SKIP > 0 )) && SKIPPED=", $SKIP not exercised"
if (( FAIL )); then
    printf '  \033[31m%d passed, %d failed%s\033[0m\n' "$PASS" "$FAIL" "$SKIPPED"
    exit 1
fi
printf '  \033[32m%d passed%s\033[0m\n' "$PASS" "$SKIPPED"
exit 0
