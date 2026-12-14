#!/usr/bin/env bash
#
# jayos-hello-root, face unlock's steps as root, run as root over a box of the
# suite's own: a PAM directory, a module, the package's pam/ directory, a
# /dev of links to /dev/null, and a stand-in howdy.
#
#   tests/shell/test-root.sh
#
# JAYOS_HELLO_ROOT_CLI names the program to run, which packaging/steps.sh's
# check sets to the tree's; with none, this tree's src/jayos-hello-root.
#
# ROOT, IN A USER NAMESPACE. Where the suite is not root, each case runs the
# program through `unshare -r`, which maps this user to root inside a
# namespace of its own: EUID is 0 there, so the program's own refusal is
# passed, and it can write nothing outside the box that this user could not.
# Where no namespace can be made -- a kernel or a sandbox that refuses them --
# every root case is a counted skip, and the refusal to run as anybody else is
# still run. Where the suite is root already, the cases run as they are and
# the refusal runs as uid 65534 through setpriv.
#
# What it holds: device takes a video node's name and nothing else, and only
# where that is a character device, then hands it to howdy; service writes
# the package's own file, the emitter's form where the tool is, only where
# pam_howdy.so is, keeping a different file beside it first and changing
# nothing where it is current; off removes it; each says one line and exits
# 0, 1 or 2 as contract/README.md says; and the verbs are
# contract/root-verbs.txt's.
#
# Exit 0 when every case passes, 1 when any fails, 2 when it could not run.

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
PROG="${JAYOS_HELLO_ROOT_CLI:-$ROOT/src/jayos-hello-root}"
for f in "$PROG" "$ROOT/pam/quickshell-lock-howdy" "$ROOT/pam/quickshell-lock-howdy-emitter" "$ROOT/contract/root-verbs.txt"; do
    [[ -r "$f" ]] || { echo "test-root not exercised: cannot read $f" >&2; exit 2; }
done

WORK="$(mktemp -d "${TMPDIR:-/tmp}/jayos-hello-root.XXXXXX")" || exit 2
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

BIN="$WORK/bin"
SHARE="$WORK/share"
PAMD="$WORK/pam.d"
DEVROOT="$WORK/devroot"
SERVICE="$PAMD/quickshell-lock-howdy"
MODULE="$WORK/lib/security/pam_howdy.so"
EMITTER="$WORK/linux-enable-ir-emitter"
CALLS="$WORK/calls.log"
mkdir -p "$BIN" "$SHARE/pam" "$PAMD" "$WORK/lib/security" "$DEVROOT/dev/v4l/by-id" "$DEVROOT/dev/v4l/by-path"
cp "$ROOT/pam/quickshell-lock-howdy" "$ROOT/pam/quickshell-lock-howdy-emitter" "$SHARE/pam/"
# A character device under each name a camera can have: /dev/null, which is
# one, through links, since a box cannot make a device node.
ln -s /dev/null "$DEVROOT/dev/video2"
ln -s /dev/null "$DEVROOT/dev/v4l/by-id/usb-Acme_IR_Camera_0001-video-index1"
ln -s /dev/null "$DEVROOT/dev/v4l/by-path/pci-0000:00:14.0-usb-0:9:1.2-video-index0"
: > "$DEVROOT/dev/video3"
cat > "$BIN/howdy" <<EOF
#!/bin/bash
printf 'howdy %s\n' "\$*" >> "$CALLS"
exit "\$(cat "$WORK/howdy.status" 2>/dev/null || echo 0)"
EOF
chmod +x "$BIN/howdy"

# How a case becomes root: as it is, through unshare -r, or not at all.
AS_ROOT=()
if (( EUID != 0 )); then
    if command -v unshare >/dev/null 2>&1 && unshare -r true 2>/dev/null; then
        AS_ROOT=(unshare -r)
    else
        AS_ROOT=(none)
    fi
fi

# root <verb...>: the program, as root, with the box's paths; its output.
root() {
    env -i PATH="$BIN:/usr/bin:/bin" JAYOS_HELLO_PAM_DIR="$PAMD" \
        JAYOS_HELLO_PAM_MODULES="$MODULE $WORK/lib2/pam_howdy.so" JAYOS_HELLO_SHARE="$SHARE" \
        JAYOS_HELLO_EMITTER="$EMITTER" JAYOS_HELLO_DEV_ROOT="$DEVROOT" \
        ${AS_ROOT[@]+"${AS_ROOT[@]}"} bash "$PROG" "$@"
}

# ── as somebody else ─────────────────────────────────────────────────────────
echo
echo "as somebody who is not root"
if (( EUID == 0 )); then
    if command -v setpriv >/dev/null 2>&1 && setpriv --reuid=65534 --regid=65534 --clear-groups true 2>/dev/null; then
        OUT=$(setpriv --reuid=65534 --regid=65534 --clear-groups env -i PATH=/usr/bin:/bin bash "$PROG" off 2>&1); ST=$?
    else
        OUT="" ST=""
        skip "the refusal to run as somebody else not exercised: root, with no setpriv to be somebody else"
    fi
else
    OUT=$(env -i PATH=/usr/bin:/bin bash "$PROG" off 2>&1); ST=$?
fi
if [[ -n "$ST" ]]; then
    check "refused, exit 2, before anything is touched" "2|refused jayos-hello-root runs as root, through the shell's root helper, sudo or pkexec" \
        "$ST|$OUT"
fi

if [[ "${AS_ROOT[0]:-}" == none ]]; then
    skip "jayos-hello-root as root not exercised: this machine makes no user namespace (unshare -r) and the suite is not root"
else
    # ── device ───────────────────────────────────────────────────────────────
    echo
    echo "device: a video node's name, and only one that is a character device"
    : > "$CALLS"
    for dev in /dev/video2 /dev/v4l/by-id/usb-Acme_IR_Camera_0001-video-index1 \
               /dev/v4l/by-path/pci-0000:00:14.0-usb-0:9:1.2-video-index0; do
        OUT=$(root device "$dev"); ST=$?
        check "$dev: howdy given it, exit 0" "0|note howdy will use $dev" "$ST|$OUT"
    done
    check "  each handed to howdy as its device_path, and nothing else" \
        "howdy set device_path /dev/video2|howdy set device_path /dev/v4l/by-id/usb-Acme_IR_Camera_0001-video-index1|howdy set device_path /dev/v4l/by-path/pci-0000:00:14.0-usb-0:9:1.2-video-index0" \
        "$(paste -sd'|' "$CALLS")"
    : > "$CALLS"
    REFUSED=""
    for dev in video2 /dev/sda /dev/v4l/by-id/../../sda "/dev/video2 x" /dev/v4l/by-id/a/b '/dev/video2;id' \
               /dev/v4l/by-uuid/x "" /dev/video; do
        OUT=$(root device "$dev"); ST=$?
        [[ "$ST|$OUT" == "2|refused not the name of a video device: $dev" ]] || REFUSED+="[$dev: $ST $OUT] "
    done
    check "a name that is not a video node's, each of nine shapes: refused, exit 2" "" "$REFUSED"
    OUT=$(root device /dev/video3); ST=$?
    check "a video node's name that is not a character device: refused" "2|refused /dev/video3 is not a video device on this machine" "$ST|$OUT"
    OUT=$(root device /dev/video9); ST=$?
    check "  nor one that is not there" "2|refused /dev/video9 is not a video device on this machine" "$ST|$OUT"
    OUT=$(root device); ST=$?
    check "no device: refused" "2|refused one device, as jayos-camera ir names it" "$ST|$OUT"
    OUT=$(root device /dev/video2 /dev/video2); ST=$?
    check "  nor two" "2" "$ST"
    check "  and howdy asked nothing for any of them" "0" "$(grep -c . "$CALLS")"
    echo 1 > "$WORK/howdy.status"
    OUT=$(root device /dev/video2); ST=$?
    check "howdy refusing the setting: failed, exit 1" "1|failed howdy did not take /dev/video2 as its camera" "$ST|$OUT"
    rm -f "$WORK/howdy.status"
    mv "$BIN/howdy" "$WORK/howdy.away"
    OUT=$(root device /dev/video2); ST=$?
    check "no howdy: refused, naming the package that brings it" "2|refused howdy is not installed: howdy-next puts it in place" "$ST|$OUT"
    mv "$WORK/howdy.away" "$BIN/howdy"

    # ── service ──────────────────────────────────────────────────────────────
    echo
    echo "service: the package's own file, where pam_howdy.so is"
    OUT=$(root service); ST=$?
    check "no pam_howdy.so: refused, and nothing written" "2|refused pam_howdy.so is not installed: howdy-next puts it in place|absent" \
        "$ST|$OUT|$([[ -e "$SERVICE" ]] && echo there || echo absent)"
    : > "$MODULE"
    OUT=$(root service); ST=$?
    check "with it: written, exit 0, said" "0|note face unlock's PAM service is in $SERVICE" "$ST|$OUT"
    check "  byte for byte the package's plain service, at 644" "same|644" \
        "$(cmp -s "$SERVICE" "$SHARE/pam/quickshell-lock-howdy" && echo same || echo differs)|$(stat -c %a "$SERVICE")"
    check "  with no copy kept, since nothing was there, and nothing left beside it" "quickshell-lock-howdy" \
        "$(ls "$PAMD" | paste -sd' ' -)"
    OUT=$(root service); ST=$?
    check "again: nothing to do, said, and still no copy" "0|note face unlock's PAM service is already in $SERVICE|quickshell-lock-howdy" \
        "$ST|$OUT|$(ls "$PAMD" | paste -sd' ' -)"
    printf '#!/bin/sh\n' > "$EMITTER"; chmod +x "$EMITTER"
    OUT=$(root service); ST=$?
    check "the emitter's tool installed: the emitter's form, the plain one kept beside it" \
        "0|same|1" \
        "$ST|$(cmp -s "$SERVICE" "$SHARE/pam/quickshell-lock-howdy-emitter" && echo same || echo differs)|$(find "$PAMD" -name 'quickshell-lock-howdy.bak-*' | grep -c .)"
    check "  said so, after the copy" "note what was in $SERVICE is kept beside it|note face unlock's PAM service is in $SERVICE, lighting the infrared emitter first" \
        "$(paste -sd'|' <<<"$OUT")"
    check "  the copy the plain service, byte for byte" "same" \
        "$(cmp -s "$(find "$PAMD" -name 'quickshell-lock-howdy.bak-*' | head -n 1)" "$SHARE/pam/quickshell-lock-howdy" && echo same || echo differs)"
    rm -f "$EMITTER" "$PAMD"/quickshell-lock-howdy.bak-*
    printf 'auth sufficient pam_permit.so\n' > "$SERVICE"
    OUT=$(root service); ST=$?
    check "a service somebody wrote: replaced by the package's, theirs kept" "0|same|auth sufficient pam_permit.so" \
        "$ST|$(cmp -s "$SERVICE" "$SHARE/pam/quickshell-lock-howdy" && echo same || echo differs)|$(cat "$PAMD"/quickshell-lock-howdy.bak-* 2>/dev/null)"
    rm -f "$PAMD"/quickshell-lock-howdy.bak-* "$MODULE"
    mkdir -p "$WORK/lib2"; : > "$WORK/lib2/pam_howdy.so"
    rm -f "$SERVICE"
    OUT=$(root service); ST=$?
    check "pam_howdy.so in its second place is enough" "0" "$ST"
    rm -rf "$WORK/lib2"; : > "$MODULE"
    mv "$SHARE/pam/quickshell-lock-howdy" "$WORK/pam.away"; rm -f "$SERVICE"
    OUT=$(root service); ST=$?
    check "the package's file gone: failed, exit 1, nothing written" "1|absent" \
        "$ST|$([[ -e "$SERVICE" ]] && echo there || echo absent)"
    mv "$WORK/pam.away" "$SHARE/pam/quickshell-lock-howdy"
    OUT=$(root service extra); ST=$?
    check "an argument: refused" "2|refused service takes nothing: the service is this package's own" "$ST|$OUT"
    check "no half-written file is ever left beside it" "0" "$(find "$PAMD" -name '*.new' | grep -c .)"

    # ── off ──────────────────────────────────────────────────────────────────
    echo
    echo "off"
    root service >/dev/null
    OUT=$(root off); ST=$?
    check "the service there: removed, exit 0, said" "0|absent" "$ST|$([[ -e "$SERVICE" ]] && echo there || echo absent)"
    OUT=$(root off); ST=$?
    check "  again: already off, exit 0" "0|note face unlock is already off: $SERVICE is not there" "$ST|$OUT"

    # ── the verbs ────────────────────────────────────────────────────────────
    echo
    echo "the dispatch against contract/root-verbs.txt"
    OUT=$(root frobnicate); ST=$?
    check "an unknown verb: refused with the usage, exit 2" "2|refused usage: jayos-hello-root device <device> | service | off" "$ST|$OUT"
    UNANSWERED=""
    for v in $(grep -vE '^[[:space:]]*(#|$)' "$ROOT/contract/root-verbs.txt"); do
        grep -q 'refused usage:' < <(root "$v" 2>&1) && UNANSWERED+="$v "
    done
    check "every verb contract/root-verbs.txt lists is one the program answers" "" "$UNANSWERED"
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
