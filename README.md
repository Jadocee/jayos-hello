# jayos-hello

Face unlock for the JayOS shell's lock screen, through howdy. `jayos-hello` is
the command the shell runs for everything its Face unlock page, its face
unlock setup and its doctor do with face unlock below the UI: what is in place
and what is not, in JSON that never asks for a password; whether the two files
the lock screen trusts are safe; enrolling, testing and forgetting a face; and
turning face unlock off for good. `jayos-hello-root` is the three things it
does as root -- howdy given the infrared camera, the lock screen's own face
PAM service written, and that service removed -- which the shell's setup runs
through its root helper, so that one password covers the whole install.

These were JayOS's `face-unlock.sh` and its root helper's `face-pam` and
`howdy-device` verbs, which now hand on to this package. `docs/HELLO.md` is the
account: each verb, the service and why it has the shape it has, and which of
those claims stand on a test and which only on reading another program's
code. `docs/RELEASES.md` is how a release is made, and `contract/README.md`
what JayOS may rely on.

**Face recognition is weaker than a password**, and this is one of two ways
into a locked session, never the only one. `docs/HELLO.md` says so before it
says anything else.

## Building

    cd packaging/arch && makepkg -si     # the package, from this checkout
    tools/check.sh                       # everything this repository checks

JayOS builds a release instead, from its own recipe, which pins one by tag
and commit.

## What it needs

- howdy, from howdy-next in the AUR, which provides it: the recogniser, its
  command and `pam_howdy.so`. The recipe depends on it with bash, coreutils,
  grep and diffutils.
- An infrared camera -- the sensor beside a Windows Hello webcam, not the
  webcam -- which the shell's `jayos-camera ir` finds.
- Optionally sudo, for enrolling, testing, forgetting and turning off in a
  terminal and for reading whether a face is enrolled; polkit, whose pkexec
  turns it off from the shell; and linux-enable-ir-emitter, for a camera
  whose capture does not light its emitter.

## Licence

MIT, as `LICENSE` says.
