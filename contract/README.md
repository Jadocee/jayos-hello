# The contract with JayOS

JayOS's shell runs this package's commands. Its `face-unlock.sh` hands
`status`, `trust`, `enrol`, `test`, `forget` and `off` to `/usr/bin/jayos-hello`,
and adds to `status` what its own infrared probe, `jayos-camera ir`, says of
the camera: its Face unlock page, its face unlock setup and its doctor read
that answer. Its root helper's `hello` verb runs
`/usr/lib/jayos-hello/jayos-hello-root` with `device` and `service` as the
setup installs face unlock, and with `service` again as the setup's emitter
step installs linux-enable-ir-emitter, so that the whole install asks for a
password once. Its lock screen opens `/etc/pam.d/quickshell-lock-howdy` beside
the password's service, once that file and `pam_howdy.so` are root's and
writable by nobody else. It builds this package with a recipe of its own, from
another repository. These files are what the two sides agree on, in a form
each side can test against without the other's code. JayOS vendors a copy of
this directory, records the release it came from and each file's sha256, and
holds its side to the copy -- a release's copy, since JayOS builds the release
its recipe pins and vendors the same one (`docs/RELEASES.md`).

| File | What it is | Made by |
|---|---|---|
| `VERSION` | The schema of the files below: 1. A reader refuses a newer one. | hand |
| `verbs.txt` | The verbs of `jayos-hello`, in its dispatch's order. JayOS may run these and no others. | generated |
| `root-verbs.txt` | The verbs of `jayos-hello-root`. JayOS's root helper may run these and no others. | generated |
| `status-keys.txt` | The keys of the object `status` prints. JayOS may read these and no others, and adds `camera`, `hasCamera` and `cameraStable` of its own. | generated |
| `runtime.txt` | Each path the two commands read or write, with the variable that moves it for a test: the service, the module's two places, the package's own directory, the root steps' program and the emitter's tool. JayOS's lock screen opens the service there, and its root helper runs the root steps' program there and nowhere else. | generated |
| `steps.txt` | The verbs of `packaging/steps.sh` and their arguments: everything JayOS's recipe calls. | generated |
| `files.txt` | Every path the package installs, relative to `/`. `tests/shell/test-packaging.sh` holds `steps.sh package` to it exactly, both ways. | hand |

## What else JayOS may rely on

No list carries these, so they are said here, and `tests/shell/test-cli.sh`
and `tests/shell/test-root.sh` run each of them:

- `status` prints one JSON object on one line and exits 0, whatever it finds,
  and asks root only with `sudo -n`: it never prompts. `hello` is `true`;
  `version` is the package's, `MAJOR.MINOR.PATCH`. `installed` is whether
  `howdy` is on `PATH`; `module` is `pam_howdy.so`'s path or `""`;
  `moduleTrusted` and `serviceTrusted` whether that file and the service are
  root's and writable by neither group nor others, the test the lock screen
  makes. `serviceCurrent` is `yes` where the service is byte for byte the
  one `jayos-hello-root service` writes on this machine now, `no` where it
  differs or is not there, and `unknown` where the package's copy cannot be
  read. `enrolled` is `yes`, `no` or `unknown`, the last where sudo would ask
  for a password to read howdy's models. `ready` is `serviceTrusted`,
  `moduleTrusted` and `enrolled` `yes` together.
- `trust` prints two lines, the service's then the module's, each
  `trusted: <path>`, `untrusted: <path>` or `missing: <path>`, or
  `missing: pam_howdy.so` where neither of the module's places holds it.
- `enrol [label]`, `test` and `forget` run `howdy add [label]`, `howdy test`
  and `howdy clear` as root -- through sudo in a terminal, sudo where a rule
  needs no password, else pkexec -- and exit with their status; with no
  `howdy` they say so on stderr and exit 1. `off` runs `jayos-hello-root off`
  the same way, and says face unlock is already off, exiting 0, where there
  is no service. `version` prints the version. An unknown verb is the usage on
  stderr, and 2.
- `jayos-hello-root` refuses to run as anybody but root. It prints a line a
  step, `note`, `refused` or `failed` and the words, and exits 0 where the
  step did what it says, 1 where it failed and 2 where it was refused before
  anything changed. `device <device>` takes `/dev/videoN` or a name under
  `/dev/v4l/by-id/` or `/dev/v4l/by-path/`, only where that is a character
  device, and runs `howdy set device_path` with it. `service` writes the
  service, the one with the infrared emitter's line where
  `/usr/bin/linux-enable-ir-emitter` is installed, only where `pam_howdy.so`
  is; it keeps a different file there beside it first, does nothing where the
  file is already that one, and replaces it by a rename, so the lock screen
  never reads half of one. `off` removes it.

The generated files are made by `tools/contract.sh`, which reads the code
rather than describing it, and which fails when any of them differs from
what the code now says (`tools/check.sh` runs it). After an intended change:

    tools/contract.sh --write

then commit the result, make a release, and pin it in JayOS
(`tools/package-release.sh jayos-hello <version>` there).

The `.txt` files carry a header of `#` lines; a reader skips them.
