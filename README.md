# RetroArch for Gizlet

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

`gizlet run io.gizlet.retroarch [--games DIR]` runs `bin/launch.sh` as root. It mounts `runtime.sqfs` as the root of a private mount and PID namespace, makes the display, controls, sound, `/home`, `/media` and `/mnt` (read-only) and the app's save folder (as `/save`) visible, and starts RetroArch as `nobody` with the device groups it needs. Root only hands the save folder to `nobody`; [`config/start`](config/start) creates the files in it after privileges are dropped. Mounts propagate into the namespace, so a TF2 card inserted while RetroArch runs appears in it.

Stopping the app (pressing FN) sends SIGTERM to RetroArch. `unshare` ignores it while waiting, so the launch script forwards it to the session, and kills `unshare`, which kills the session, if RetroArch is still running three seconds later.

The file browser starts in `DIR`, which Emulation Center passes; without it, in the TF2 card where it is mounted ([`app/find-games`](app/find-games): a mounted filesystem on an MMC disk other than the one holding the root filesystem, preferring `/media/tf2`), else in `/home`. Saves, states, BIOS files (`system/`) and settings live in the save folder, `/opt/gizlet/saves/io.gizlet.retroarch`, so the card is only read.

Controls are resolved on the host before `pivot_root` by [`app/input-config`](app/input-config), which runs `/usr/bin/gizlet input resolve --sh` (provided by Gizlet OS) and generates `/run/retroarch/launch.cfg` (menu OK/Cancel swap, analog deadzone, and keyboard bindings) and `/run/retroarch/autoconfig/r36s_Gamepad.cfg` (R36S udev gamepad and hotkey binds) from the player's resolved `gizlet/device-input` mapping. Select is the hotkey: with X it opens the menu, with L or R it loads or saves a state, with R2 it fast-forwards. Press FN to return to the Gizlet launcher.

## Build and test

On ARM64 Linux, install `mmdebstrap`, `squashfs-tools`, `debian-archive-keyring`, `qemu-user-static` and Python 3.11 or newer, then run `sudo ./scripts/package.sh`. It writes `dist/io.gizlet.retroarch-<version>-aarch64-unknown-linux-gnu-lite.gzl` and, under `dist/sources/`, the notices and the corresponding source archive. `GIZLET_DIST` chooses another output folder.

[`tests/input_config.sh`](tests/input_config.sh) runs on any POSIX host (and at the start of `scripts/package.sh`) to syntax-check every shell script and test `app/input-config` against mocked `gizlet input resolve --sh` outputs. The build's smoke test ([`tests/smoke.sh`](tests/smoke.sh)) checks RetroArch's version and drivers, that every core's libraries and core info resolve, and that RetroArch loads a generated `launch.cfg`. It then runs Nestopia, Gambatte, mGBA, bsnes-mercury and Beetle PCE Fast for 120 frames on synthetic ROMs that [`tests/make_roms.py`](tests/make_roms.py) writes from a few opcodes. They run under QEMU as a Cortex-A35, the R36S's CPU: build hosts with pointer authentication and BTI stop cores whose coroutines switch stacks, which the R36S never checks.

Display, sound and the physical controls need an R36S to verify.

## Release

The version in [`gizlet.toml`](gizlet.toml) is RetroArch's upstream version plus a packaging revision, for example `1.22.2.7`. Every push to `main` builds and tests on GitHub's ARM64 runner and publishes `v<version>-dev.<run number>` to the Gizlet Store's dev channel. To publish a stable release, push the tag `v<version>` on a commit on `main`, then raise the packaging revision for the next development builds. CI attaches the versioned notice and corresponding source archive to each release. Pull requests build and test only.

`publish = false` in `gizlet.toml` keeps RetroArch out of the Store's search, Explore and featured lists: its Store status is `unpublished`. Emulation Center installs and updates it by its repository, `github.com/gizlet/retroarch`, and so does any link to it.

## Licenses and corresponding source

RetroArch is under the GNU GPL, version 3 or later. Each core and library keeps its own license, with its Debian copyright file in `runtime.sqfs` under `/usr/share/doc`. The package's `NOTICE.md` lists every Debian source package and version. Each release attaches `io.gizlet.retroarch-<version>-source.tar`, with those Debian source packages as downloaded from the snapshot, and this repository's scripts. The packaging scripts in this repository are under the MIT License. The Store icon is RetroArch's own (`media/com.libretro.RetroArch.svg`, GPL-3.0-or-later).
