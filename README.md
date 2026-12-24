# Q2 Arduboy

Experimental native Arduboy/Arduboy FX player for Shanling Q2 running Q2 Pod.
This is an initial source port, not a hardware-validated release.

## Architecture

- Ardens Libretro core, MIT-licensed C++14, pinned to `5653e15d75e61ce748699bd8f3283deac52c829f`.
- Q2 frontend in C, adapted from [q2-nes](https://github.com/lampsonlnguyen/q2-nes): native framebuffer rotation, GPIO and Q2 input socket, ALSA, library, pause menu and state slots. GPL-2.0-or-later.
- XRGB8888 128x64 frames, 60 Hz emulation, aspect-preserving nearest-neighbor default display.
- No SDL, RetroArch, Go, browser, or desktop GUI on device. Ardens is statically linked into the Q2 executable (the host test uses the upstream shared library).
- Ardens handles persistent EEPROM and FX saves; frontend saves full states separately.

## Install and controls (after device build succeeds)

Extract `dist/q2-arduboy.zip` to the SD card root. Place games in `/mnt/mmc/q2-arduboy/ROMs/` (.hex or .arduboy). Directories are created on launch. Launch Arduboy under Games. No BIOS or Arduino software required.

| Q2 | Arduboy |
|---|---|
| Return | Up |
| Play/Pause | Down |
| Previous / Next | Left / Right |
| Centre | A |
| Touch B | B |
| Touch Menu | Pause/settings/exit |
| Clickwheel | Navigate library and menus |

Touch A/B and physical controls can be reassigned. Press Menu to exit cleanly. On firmware without GPIO grab, a long Return press may exit by firmware design.

## Build

Host check (Ubuntu, needs compiler, CMake, Git and ALSA development headers):

```sh
sh tools/build-host.sh
```

The check compiles the real Ardens core, runs its upstream benchmark ROM, and checks video, audio, state serialization and input.

Device build (requires firmware-derived Q2 sysroot with ALSA headers and a matching static NaN2008 libc++/libc++abi, not ordinary Debian MIPS runtime):

```sh
SYSROOT=/path/to/q2/sysroot Q2_LIBCXX=/path/to/q2/libcxx bash tools/build-q2.sh
```

See [Q2 PICO-8 toolchain reference](https://github.com/lampsonlnguyen/q2-pico8/blob/main/tools/make-q2-toolchain.sh). The Q2 build uses MIPS32r2/o32/FP64/NaN2008 and the firmware loader. Device packaging and runtime dependencies need validation before publishing.

## EmuHub integration

EmuHub downloads the release ZIP from this repository and installs it in `.emuhub/emus/arduboy/`. The launcher passes `Q2_ARDUBOY_DATA={hub}/q2-arduboy` and `Q2_ARDUBOY_ROMS={hub}/ROMs/arduboy`. Saves and settings stay outside the installed binaries so uninstall and update leave them intact. The automated device workflow publishes an experimental prerelease only after MIPS/QEMU checks pass. Physical hardware testing remains required.

## Roadmap

1. Compile and smoke-test upstream Ardens on host.
2. Link, check ABI, and run the same smoke test under QEMU with the Q2 loader.
3. Physical Q2 validation: orientation, physical/touch keys, audio, FX, saves, performance and clean exit.
4. Polish the control layout and add Q2 1.9.6 icons, optional Bluetooth controllers and EmuHub integration.
5. Publish a validated card ZIP.

Sources: [Ardens](https://github.com/tiberiusbrown/Ardens), [Arduous](https://github.com/libretro/arduous), [TreeFrogUI Arduboy port](https://github.com/tzubertowski/TreeFrogUI/blob/main/cores.md), [Q2 NES](https://github.com/lampsonlnguyen/q2-nes).

### Launch diagnostics (alpha2)
EmuHub launches use forwarded input only; ALSA is deferred until a game loads and is skipped if EmuHub did not grant an audio device. The first successful framebuffer pan signals readiness to a compatible EmuHub launcher. The startup trace is in `.emuhub/q2-arduboy/q2-arduboy.log`. The old alpha1 device smoke test did not exercise real framebuffer/audio startup.

## Languages

The menus show the language Q2 Pod is set to, in 33 languages. The translations are part of the app; see
[lang/README.md](lang/README.md) to correct one.
