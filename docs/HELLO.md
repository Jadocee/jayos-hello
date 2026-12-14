# jayos-hello

Face unlock for the JayOS shell's lock screen: look at the camera instead of
typing. This package is the part of it below the shell's UI -- howdy given its
camera, the lock screen's own face PAM service, and the commands that enrol,
test and forget a face and turn it off. The shell keeps the Face unlock page,
the setup that installs this, the infrared probe that finds the camera, and
the lock screen that opens the service. These were the shell's own until
face unlock's code moved here; JayOS's `docs/features/FACE-UNLOCK.md` is the
account of its half, and `contract/README.md` here of what the two halves
agree on.

## Read this part first

**Face recognition is weaker than a password.** howdy's own manual page says
so, in its security notes, and a photograph or a sufficiently similar face can
defeat it. Nothing here changes that; what it does is refuse to let that be the
whole story.

So face unlock is one of two ways in and never the only one. The lock screen's
password field is there the whole time, its PAM stack byte for byte what it
was, and a look that misses waits beside it. Turning face unlock on does not
make a machine harder to get into. It makes it *easier*: a second door, and
the weaker one. That is a reasonable trade for a machine that lives in your
house and a bad one for a machine that does not, and it is one an installer
should not make for you. No installer installs this package; the shell's face
unlock setup does, opened by somebody.

## The commands

```bash
jayos-hello status          # JSON: howdy, its module, the lock's service, a face
jayos-hello trust           # whether the two files the lock screen needs are safe
jayos-hello enrol [label]   # add a face (opens the camera; needs root)
jayos-hello test            # what the camera sees right now (needs root)
jayos-hello forget          # remove every face model of this user (needs root)
jayos-hello off             # remove the lock screen's face PAM service (needs root)
jayos-hello version
```

`enrol`, `test`, `forget` and `off` ask for root the way the moment allows:
sudo in a terminal, where it prints its prompt where somebody is looking; sudo
where a rule needs no password; otherwise pkexec, which puts a dialog on
screen. sudo from a window has nowhere to ask, and pkexec in a terminal throws
a dialog at somebody watching a shell. `enrol` and `test` open the camera and
count down for somebody in front of it, so the shell runs them in a terminal.

**A status read never prompts.** A settings page polls, and a page that asks
for a password to draw itself is a page you close. So `status` asks root only
with `sudo -n`, and what it could not read is `unknown`, not `no`. The one
thing it cannot see without root is whether a face is enrolled: howdy keeps
its models in `/etc/howdy/models`, root's and unreadable to the session --
deliberately, and it refuses to load them if that is ever not true
(howdy-next, `storage/user_model_readiness.cpp`). Where sudo has a rule for
`howdy` with no password, `status` asks `howdy list --plain` through it;
anywhere else `enrolled` is `unknown`, and the shell offers *Test* as the way
to find out. Whether sudo would ask is answered first and separately, since
`sudo -n` refusing for want of a password and `howdy list` finding no model
both exit 1, and reading the first as the second would tell somebody their
face is not enrolled when it is.

`status`'s keys are `contract/status-keys.txt`'s, and `contract/README.md`
says what each may be. `ready` is the lock screen's own two checks and a face
known to be enrolled; it is false where `enrolled` is `unknown`, since "could
not tell" is not yes.

## The root steps

`/usr/lib/jayos-hello/jayos-hello-root` does the three things face unlock does
as root, and nothing else:

- **`device <device>`** sets howdy's `device_path` to the infrared camera, the
  one setting the setup decides. The device is named by the person, since the
  shell's `jayos-camera`, which finds it, is theirs; so it is taken only as a
  video node's name -- udev's stable name under `/dev/v4l/by-id/` or
  `/dev/v4l/by-path/`, or `/dev/videoN` -- and only where that is a character
  device. A stable name is what keeps face unlock working after a USB camera
  is unplugged and put back, which moves its number.
- **`service`** writes `/etc/pam.d/quickshell-lock-howdy`, this package's own
  `pam/quickshell-lock-howdy`, copied -- or `quickshell-lock-howdy-emitter`,
  the same with the infrared emitter's line, where linux-enable-ir-emitter is
  installed. Never text handed in: a service the person could write would be
  theirs to say what the face path lets through. Only where `pam_howdy.so` is
  in place, since the file's presence is what the lock screen reads. A
  different file there is kept beside it first, as
  `quickshell-lock-howdy.bak-<time>`, and the new one is written beside the
  old and renamed over it, so the lock screen, which may open the service at
  any moment, reads one file or the other and never half of either.
- **`off`** removes the service.

It refuses to run as anybody but root. The shell's setup runs `device` and
`service` through its own root helper's `hello` verb, which runs this program
by this path and no other, under that helper's polkit action, so that the
setup's whole install -- howdy, this package, the camera and the service --
asks for a password once. polkit keeps an authorisation for the action that
was answered, and an action of this package's own would have asked again.

`status` says whether the service installed is the one `service` would write
on this machine now (`serviceCurrent`), and the shell offers *Update the lock
screen* where it is not: a service from before this package, one somebody
edited, or one with the emitter's line where the tool has since gone, whose
`pam_exec` would name a program that is not there at every look.

## Two PAM stacks, not one line in one stack

`pam_howdy(8)` documents adding `auth sufficient pam_howdy.so` to the service
you want face unlock on. That is one line and it is wrong here, twice.

**Behaviour.** `pam_howdy` blocks for up to `video.timeout` seconds looking at
the camera, and in the password stack it has to sit *above* `pam_unix` --
below it the password has already been checked. So every lock would stall for
four seconds before the password field would accept anything.

**Blast radius.** A module that hangs, a camera whose driver wedges the open, a
howdy upgrade that breaks: any of those in the password stack takes the only
way into the session with it, and the recovery is a TTY. Two conversations
means the password stack stays byte for byte what it was.

So the lock screen runs two PAM conversations side by side, its password
service and this one, which holds one module and an account phase.

**There is no `pam_faillock` in it**, on purpose. faillock's tally is per
*user*, not per service, so a look that misses would spend one of the
password's ten attempts, and the lock screen looks for a face on its own as it
is shown: a few locks over an empty room would lock you out of your own
password. The honest other half: a face that is recognised does not clear a
password tally either, which with `deny=10 unlock_time=120` is at most a
two-minute wait, the conservative direction to be wrong in. The lock screen
keeps its own budget for the camera instead, ten looks a lock.

**The emitter.** howdy-next has no emitter support of its own -- "Camera
returned only black frames; check the IR emitter" is all it says -- and its
`pam_howdy(8)` runs `linux-enable-ir-emitter run` in a `pam_exec` line before
`pam_howdy.so`. The emitter's form of the service carries that line under
`[success=ignore default=ignore]`, so it can light the emitter and has no say
in the answer. It was `optional` once in the shell's copy, and an optional
module that succeeds is counted: `pam_howdy.so` answers `PAM_IGNORE` where it
leaves the decision to a password module after it (howdy-next's
`MapPromptResult`, `pam/src/module/auth_flow.cpp`, read), this service has
none, and the emitter's success was the stack's answer, with no face
recognised and no password checked. Ignored, the answer is `pam_howdy.so`'s
alone, and PAM fails a stack in which every module was ignored.
`tests/shell/test-pam.sh` runs both forms under the system's libpam with a
stand-in for each of `pam_howdy.so`'s answers, which is run evidence of what
the stack makes of them; that `pam_howdy.so` answers `PAM_IGNORE` there is
read evidence.

**What stops this being a way in** is not the service. `howdy` refuses to load
a face model unless `/etc/howdy/models` and the model are root's and writable
by nobody else, and the lock screen refuses to open the service unless it and
`pam_howdy.so` are both root's and writable by nobody else. Between them,
session code cannot enrol a face everyone matches or swap in a module that
always says yes. `jayos-hello trust` asks the lock screen's question of the
two files, so a person can ask it too.

## Why howdy-next

The package depends on `howdy`, which howdy-next, from the AUR, provides; the
shell's setup installs it through its AUR helper, which vets it.

- **It does not need `python-dlib`**, whose AUR package builds a CUDA
  subpackage by default and fails without an NVIDIA toolchain. howdy-next uses
  OpenCV's own ONNX models -- YuNet to find a face, SFace to match it -- and
  every dependency it declares, OpenCV 5 among them, is an official repository
  package.
- **It is built for an unprivileged lock screen.** It ships
  `howdy-auth-helper`, setuid root, whose job is letting a PAM consumer that
  runs as you, as this lock screen does, prepare a root-controlled copy of the
  config and the model before recognition; `pam_howdy(8)` says not to make
  `/etc/howdy` or `config.ini` world-readable to support such a lock screen.
- **It is scriptable.** `howdy set KEY VALUE` and `howdy list --plain` mean
  nothing here rewrites an INI file.

It keeps `/etc/howdy/config.ini`, `/etc/howdy/models` and `pam_howdy.so` where
the others put them, so nothing here knows or cares which package answered.

**One setting, and only one.** The setup sets howdy's `device_path` and
nothing else. howdy-next's thresholds (`face.sface_threshold`,
`video.dark_threshold`, `video.clahe_*`) belong to a model tuned for infrared
already, and copying numbers across recognisers is worse than leaving the
defaults chosen for the one running. `sudo howdy config` is where to change
more.

## Turning it off

| | what it does | needs root | undo |
|---|---|---|---|
| the shell's `faceUnlock` setting | the lock screen stops trying | no | flip it back |
| `jayos-hello off` | removes the service PAM itself reads | yes | the shell's setup, *Install* or *Set up the lock screen* |

Neither removes your face. `jayos-hello forget` does that. Enrol again after a
big change -- glasses, a beard -- rather than instead; `howdy list` shows what
is recorded and `howdy remove <id>` drops one.

## What this does not do

It does not touch `sudo`, `login`, or anything but the lock screen. howdy can
authenticate anywhere PAM is used; this writes exactly one service. Adding
`pam_howdy.so` to `/etc/pam.d/sudo` is a decision with a much larger blast
radius, and is not made here.

## Files

| | |
|---|---|
| `src/jayos-hello` | the person's command: `status`, `trust`, `enrol`, `test`, `forget`, `off`, `version` |
| `src/jayos-hello-root` | the root steps: `device`, `service`, `off` |
| `pam/quickshell-lock-howdy` | the service, and the argument for its shape |
| `pam/quickshell-lock-howdy-emitter` | the same, with the infrared emitter's line |
| `contract/` | what JayOS may rely on, generated from the code where it can be |
| `packaging/steps.sh` | the build, check and file list both recipes call |
| `tests/shell/test-cli.sh` | the command over stand-ins for howdy, sudo and pkexec |
| `tests/shell/test-root.sh` | the root steps as root, in a user namespace where the suite is not |
| `tests/shell/test-pam.sh` | the service under the system's libpam |
| `tests/shell/test-packaging.sh` | the package, its recipe and its depends against what runs |

## What has run, and what has only been read

Run: every suite above, in an Ubuntu 24.04 container as root and as uid
65534, and `tools/check.sh` in an Arch container with ShellCheck 0.12.0.
Read, not run: howdy, a camera, an infrared emitter, sudo, pkexec and the
polkit dialog, and a lock screen opening the service. No machine has had this
package installed.
