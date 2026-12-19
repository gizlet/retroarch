# RetroArch for Gizlet

> **Deprecated, no longer maintained.** Superseded by the shared runtime [runtime-retroarch](https://github.com/gizlet/runtime-retroarch).

RetroArch 1.22.2 with free libretro cores, packaged as a Gizlet app for the R36S. Emulation Center ([gizlet/emulation-center](https://github.com/gizlet/emulation-center)) installs, updates and opens it, and it also runs on its own from the launcher. The package contains no games, BIOS files or game artwork; players open games they already have with RetroArch's own file browser.

## What is in the package

| Part | Source |
| --- | --- |
| `/usr/bin/retroarch` in `runtime.sqfs` | Debian's `retroarch` 1.22.2+dfsg-3 source, built in [`scripts/package.sh`](scripts/package.sh) for KMS, EGL and OpenGL ES 3 with udev input and ALSA. Networking (netplay, online updaters, thumbnail downloads), X11, Wayland, Qt, FFmpeg and Vulkan are left out, and the menu is RGUI. |
| Cores | Debian's `libretro-mgba`, `libretro-gambatte`, `libretro-nestopia`, `libretro-bsnes-mercury-performance`, `libretro-beetle-pce-fast` and `libretro-beetle-wswan`, and `libretro-core-info`. Cores from Debian's non-free section are not included. |
| Runtime | Mesa, ALSA, udev and the other libraries RetroArch needs, unmodified from the same Debian snapshot (`20261124T000000Z`, forky). |
| `bin/launch`, `bin/launch.sh`, `bin/session`, `bin/find-games`, `bin/input-config` | The entry ([`app/`](app)): a static launcher, because the Gizlet Store requires an ELF entry, and the scripts it runs. |
| Configuration | [`config/`](config): first-launch defaults, the drivers and folders applied on every launch, and `start`, which prepares the save folder and starts RetroArch. |

## How it runs

`gizlet run io.gizlet.retroarch [--games DIR]` runs `bin/launch.sh`, which starts RetroArch from `runtime.sqfs` in a private mount and PID namespace. There [`app/session`](app/session) makes the runtime the root, makes the display, controls, sound, `/home`, `/media` and `/mnt` (read-only) and the app's save folder (as `/save`) visible, and starts RetroArch. RetroArch sees the same paths on every Gizlet OS; how the namespace is made depends on whether that Gizlet OS runs apps as root:

| | Gizlet OS that runs apps as root | Gizlet OS that runs each app as its own user |
| --- | --- | --- |
| `bin/launch.sh` runs as | root, without `GIZLET_ROOTFS` | the app's own user, with the `input`, `video`, `render`, `audio` and home groups |
| `runtime.sqfs` | loop-mounted by `app/session` | mounted read-only, `nodev` and `nosuid` by Gizlet OS at `$GIZLET_ROOTFS`, as the manifest's `rootfs` asks, and bound as the root |
| Namespaces | `unshare --mount --pid` | `unshare --user --map-root-user --mount --pid`: a user namespace that maps only the app's user, as its root |
| RetroArch runs as | `nobody`, with the groups of the display, input and sound devices | the app's user and groups, without the user namespace's capabilities |
| The save folder | handed to `nobody` by root | already the app's user's |

`gizlet.toml` declares `rootfs = "runtime.sqfs"` in its `[[packages]]` entry, and [`scripts/manifest.py`](scripts/manifest.py) copies it into the package's `manifest.json`. A Gizlet OS that does not know the field ignores it and runs the package as root. Started neither as root nor with `GIZLET_ROOTFS`, for example from a shell, `bin/launch.sh` refuses and says to open RetroArch from the launcher.

[`config/start`](config/start) creates the files in the save folder as RetroArch's user. Mounts propagate into the namespace, also into a user namespace, so a TF2 card inserted while RetroArch runs appears in it. In a user namespace, `/proc` is a new one unless the kernel refuses it because mounts cover parts of the host's `/proc`; RetroArch then sees the host's. Read-only remounts keep the `nosuid`, `nodev` and `noexec` a mount already has, which a user namespace may not clear.

Stopping the app (pressing FN) sends SIGTERM to RetroArch. `unshare` ignores it while waiting, so the launch script forwards it to the session, and kills `unshare`, which kills the session, if RetroArch is still running three seconds later.

The file browser starts in `DIR`, which Emulation Center passes; without it, in the TF2 card where it is mounted ([`app/find-games`](app/find-games): a mounted filesystem on an MMC disk other than the one holding the root filesystem, preferring `/media/tf2`), else in `/home`. A folder outside `/home`, `/media` and `/mnt` is shown at `/run/games`. Saves, states, BIOS files (`system/`) and settings live in the save folder Gizlet OS names in `GIZLET_SAVE_DIR` (`/opt/gizlet/saves/io.gizlet.retroarch` without it), so the card is only read.

Controls are resolved before the namespaces are made, as the user Gizlet OS started RetroArch as, by [`app/input-config`](app/input-config). It runs `gizlet input resolve --sh` (`/usr/bin/gizlet`, provided by Gizlet OS) and generates `/run/retroarch/launch.cfg` (file browser folder, menu OK/Cancel swap, analog deadzone, and keyboard bindings) and `/run/retroarch/autoconfig/r36s_Gamepad.cfg` (R36S udev gamepad and hotkey binds) from the player's resolved `gizlet/device-input` mapping. Select is the hotkey: with X it opens the menu, with L or R it loads or saves a state, with R2 it fast-forwards. Press FN to return to the Gizlet launcher.

## Build and test

On ARM64 Linux, install `mmdebstrap`, `squashfs-tools`, `debian-archive-keyring`, `qemu-user-static` and Python 3.11 or newer, then run `sudo ./scripts/package.sh`. It writes `dist/io.gizlet.retroarch-<version>-aarch64-unknown-linux-gnu-lite.gzl` and, under `dist/sources/`, the notices and the corresponding source archive. `GIZLET_DIST` chooses another output folder.

[`tests/input_config.sh`](tests/input_config.sh) runs on any POSIX host (and at the start of `scripts/package.sh`) to syntax-check every shell script and test `app/input-config` against mocked `gizlet input resolve --sh` outputs. The build's smoke test ([`tests/smoke.sh`](tests/smoke.sh)) checks RetroArch's version and drivers, that every core's libraries and core info resolve, and that RetroArch loads a generated `launch.cfg`. It then runs Nestopia, Gambatte, mGBA, bsnes-mercury and Beetle PCE Fast for 120 frames on synthetic ROMs that [`tests/make_roms.py`](tests/make_roms.py) writes from a few opcodes. They run under QEMU as a Cortex-A35, the R36S's CPU: build hosts with pointer authentication and BTI stop cores whose coroutines switch stacks, which the R36S never checks.

[`tests/no-root.sh`](tests/no-root.sh) starts the built package as a Gizlet OS that runs each app as its own user does. [`scripts/ci.sh`](scripts/ci.sh) runs it after the build as the runner's user. It mounts the package's `runtime.sqfs` read-only, `nodev` and `nosuid` as a stand-in for `$GIZLET_ROOTFS`, binds a probe over RetroArch's `start` in that mount, and runs `bin/launch`. The probe checks the root, the read-only folders, `/run/games`, the save folder and `input-config`'s files, that RetroArch would run without capabilities, and that a card mounted under `/media` after the start appears. The test then stops it with SIGTERM, once handled and once ignored, when it is killed after three seconds. It also checks that a launch without root or `GIZLET_ROOTFS` is refused. It needs Linux with unprivileged user namespaces, and sudo for the mounts. Ubuntu lets only programs with an AppArmor profile use user namespaces, so CI turns that off (`kernel.apparmor_restrict_unprivileged_userns=0`); Gizlet OS has no such limit.

Display, sound and the physical controls need an R36S to verify.

## Release

The version in [`gizlet.toml`](gizlet.toml) is RetroArch's upstream version plus a packaging revision, for example `1.22.2.7`. Every push to `main` builds and tests on GitHub's ARM64 runner and publishes `v<version>-dev.<run number>` to the Gizlet Store's dev channel. To publish a stable release, push the tag `v<version>` on a commit on `main`, then raise the packaging revision for the next development builds. CI attaches the versioned notice and corresponding source archive to each release. Pull requests build and test only.

`publish = false` in `gizlet.toml` keeps RetroArch out of the Store's search, Explore and featured lists: its Store status is `unpublished`. Emulation Center installs and updates it by its repository, `github.com/gizlet/retroarch`, and so does any link to it.

## Licenses and corresponding source

RetroArch is under the GNU GPL, version 3 or later. Each core and library keeps its own license, with its Debian copyright file in `runtime.sqfs` under `/usr/share/doc`. The package's `NOTICE.md` lists every Debian source package and version. Each release attaches `io.gizlet.retroarch-<version>-source.tar`, with those Debian source packages as downloaded from the snapshot, and this repository's scripts. The packaging scripts in this repository are under the MIT License. The Store icon is RetroArch's own (`media/com.libretro.RetroArch.svg`, GPL-3.0-or-later).
