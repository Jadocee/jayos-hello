#!/usr/bin/env bash
#
# The lock screen's face service, run under the system's libpam: what the
# stack answers for each thing pam_howdy.so can answer, and that the infrared
# emitter's line has no say in it.
#
#   tests/shell/test-pam.sh
#
# WHY RUN IT. The emitter's line was `optional` once, and an optional module
# that succeeds is counted: pam_howdy.so answers PAM_IGNORE where it leaves
# the decision to a password module after it (howdy-next's MapPromptResult,
# pam/src/module/auth_flow.cpp, read), this service has none, and the
# emitter's success became the stack's answer, with no face recognised and no
# password checked. `[success=ignore default=ignore]` fixed it, and this holds
# the fix by asking libpam itself what the stack answers, rather than by
# reading the line.
#
# HOW. pam/quickshell-lock-howdy-emitter, the tree's, with pam_howdy.so
# replaced by modules libpam ships that answer as howdy can: pam_nologin.so
# over a file that is not there for PAM_IGNORE, pam_exec.so of a script that
# succeeds for a face that matches, pam_deny.so for one that does not; and
# the emitter's tool by scripts that write down that they ran, one of them
# failing. Each is run through pam_start_confdir, so the services live in a
# directory of the suite's own, called from python3 through ctypes with a
# conversation that answers nothing. The system-local-login it includes for
# the account phase is a pam_permit.so of the suite's own.
#
# A libpam with no pam_start_confdir (Linux-PAM before 1.4), no python3, or a
# libpam that will not run a service from a directory here is a counted skip,
# not a failure: the suite examined the service through nothing.
#
# Exit 0 when every case passes, 1 when any fails, 2 when it could not run.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PLAIN="$ROOT/pam/quickshell-lock-howdy"
WITH="$ROOT/pam/quickshell-lock-howdy-emitter"
for f in "$PLAIN" "$WITH"; do
    [[ -r "$f" ]] || { echo "test-pam not exercised: cannot read $f" >&2; exit 2; }
done

WORK="$(mktemp -d "${TMPDIR:-/tmp}/jayos-hello-pam.XXXXXX")" || exit 2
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
code() { sed -E '/^[[:space:]]*#/d; /^[[:space:]]*$/d' "$1"; }

# ── the files, read ──────────────────────────────────────────────────────────
echo
echo "the service, read"
check "the plain service is one auth line, pam_howdy.so required, and the account phase included" \
    "auth required pam_howdy.so|account include system-local-login" \
    "$(code "$PLAIN" | tr -s ' ' | paste -sd'|' -)"
check "the emitter's form is that, with one pam_exec line above pam_howdy.so whose answer is ignored" \
    "auth [success=ignore default=ignore] pam_exec.so quiet /usr/bin/linux-enable-ir-emitter run|auth required pam_howdy.so|account include system-local-login" \
    "$(code "$WITH" | tr -s ' ' | paste -sd'|' -)"
# The emitter's block, cut out of its form: its comment and its line.
BLOCK=$(sed -n '/^# The infrared emitter lit/,/pam_exec\.so/p' "$WITH")
check "  and differs from it by those lines alone, its comment and the line, with a blank line after" \
    "$(awk -v extra="$BLOCK" '/^auth +required +pam_howdy\.so$/ { print extra; print "" } { print }' "$PLAIN")" \
    "$(cat "$WITH")"
check "neither names pam_faillock: a look that misses spends nothing of the password's ten attempts" "0" \
    "$(cat "$PLAIN" "$WITH" | sed -E '/^[[:space:]]*#/d' | grep -c faillock)"
check "neither names a password module, nor sufficient, nor a workaround=" "0" \
    "$(cat "$PLAIN" "$WITH" | sed -E '/^[[:space:]]*#/d' | grep -cE 'pam_unix|sufficient|workaround=')"

# ── the service, run ─────────────────────────────────────────────────────────
echo
echo "the service under the system's libpam"
LP="$WORK/libpam"; mkdir -p "$LP/conf"
printf '#!/bin/sh\necho "$*" >> "%s/look.log"\n' "$LP" > "$LP/emitter"
printf '#!/bin/sh\necho "$*" >> "%s/look.log"\nexit 1\n' "$LP" > "$LP/emitter-fails"
printf '#!/bin/sh\necho look >> "%s/look.log"\n' "$LP" > "$LP/look"
chmod +x "$LP/emitter" "$LP/emitter-fails" "$LP/look"
cat > "$LP/pam_auth.py" <<'PY'
# pam_auth.py <confdir> <service>: pam_authenticate's status for one user,
# through a conversation that answers nothing. 3 where this libpam cannot run
# a service from a directory.
import ctypes, ctypes.util, sys
name = ctypes.util.find_library("pam")
if not name:
    print("no libpam"); sys.exit(3)
pam = ctypes.CDLL(name)
if not hasattr(pam, "pam_start_confdir"):
    print("this libpam has no pam_start_confdir"); sys.exit(3)
class Msg(ctypes.Structure): _fields_ = [("style", ctypes.c_int), ("msg", ctypes.c_char_p)]
class Resp(ctypes.Structure): _fields_ = [("resp", ctypes.c_char_p), ("code", ctypes.c_int)]
CONV = ctypes.CFUNCTYPE(ctypes.c_int, ctypes.c_int, ctypes.POINTER(ctypes.POINTER(Msg)),
                        ctypes.POINTER(ctypes.POINTER(Resp)), ctypes.c_void_p)
class Conv(ctypes.Structure): _fields_ = [("conv", CONV), ("data", ctypes.c_void_p)]
PAM_CONV_ERR = 19
answer = CONV(lambda n, m, r, d: PAM_CONV_ERR)
conv = Conv(answer, None)
h = ctypes.c_void_p()
pam.pam_start_confdir.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.POINTER(Conv),
                                  ctypes.c_char_p, ctypes.POINTER(ctypes.c_void_p)]
pam.pam_authenticate.argtypes = [ctypes.c_void_p, ctypes.c_int]
pam.pam_end.argtypes = [ctypes.c_void_p, ctypes.c_int]
rc = pam.pam_start_confdir(sys.argv[2].encode(), b"nobody", ctypes.byref(conv),
                           sys.argv[1].encode(), ctypes.byref(h))
if rc != 0:
    print("pam_start_confdir answered", rc); sys.exit(3)
rc = pam.pam_authenticate(h, 0)
pam.pam_end(h, rc)
print(rc)
PY
pam_answer() { # pam_answer <service> -> let in | refused | what the harness said
    local out
    out=$(python3 -I "$LP/pam_auth.py" "$LP/conf" "$1" 2>&1)
    case "$out" in
        0) echo "let in" ;;
        [1-9]|[1-9][0-9]) echo refused ;;
        *) echo "unread: $out" ;;
    esac
}
# standin <service> <module in pam_howdy.so's place> <emitter> [control for the emitter's line]
standin() {
    sed -E "/^auth/ s|pam_howdy\.so\$|$2|; /^auth/ s|/usr/bin/linux-enable-ir-emitter run\$|$3 run|" "$WITH" \
        | if [[ -n "${4:-}" ]]; then sed -E "/ run\$/ s/^auth +(\[[^]]*\]|[a-z]+) +/auth $4 /"; else cat; fi \
        > "$LP/conf/$1"
}
if ! command -v python3 >/dev/null 2>&1; then
    skip "the face service under libpam not exercised: no python3 to call libpam with"
else
    printf 'auth required pam_permit.so\n' > "$LP/conf/probe"
    PROBE=$(pam_answer probe)
    if [[ "$PROBE" != "let in" ]]; then
        skip "the face service under libpam not exercised: libpam would not run a service from a directory here ($PROBE)"
    else
        printf 'account required pam_permit.so\n' > "$LP/conf/system-local-login"
        : > "$LP/look.log"
        standin ignored "pam_nologin.so file=$LP/no-such-file" "$LP/emitter"
        standin matches "pam_exec.so quiet $LP/look" "$LP/emitter"
        standin refused pam_deny.so "$LP/emitter"
        standin emitter-fails "pam_exec.so quiet $LP/look" "$LP/emitter-fails"
        standin as-before "pam_nologin.so file=$LP/no-such-file" "$LP/emitter" optional
        check "the service with the emitter's line, and a pam_howdy.so that answers PAM_IGNORE: refused" \
            "refused" "$(pam_answer ignored)"
        check "  a face that matches: let in; one that does not: refused" "let in|refused" \
            "$(pam_answer matches)|$(pam_answer refused)"
        check "  an emitter that fails, beside a face that matches: let in, its line having no say either way" \
            "let in" "$(pam_answer emitter-fails)"
        check "  and the emitter run before each look" "run|run|look|run|run|look" "$(paste -sd'|' "$LP/look.log")"
        check "the line optional, as it once was: that PAM_IGNORE let in, which the stand-in is there to give" \
            "let in" "$(pam_answer as-before)"
        sed -E "/^auth/ s|pam_howdy\.so\$|pam_nologin.so file=$LP/no-such-file|" "$PLAIN" > "$LP/conf/plain-ignored"
        check "the plain service, with that PAM_IGNORE: refused, PAM failing a stack every module of which was ignored" \
            "refused" "$(pam_answer plain-ignored)"
    fi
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
