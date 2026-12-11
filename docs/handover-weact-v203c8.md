# Handover: WeAct CH32V203C8T6 core board + WCH-LinkE

Written 2026-12-11 by the agent that brought up the QT Py (CH32V203G6), for
the agent taking over the WeAct board. Branch `target/weact-v203c8`,
worktree `~/spinel-weact`, made from spinel-mote `main` at b54fa75.

## Goal

Run spinel-mote programs on the WeAct CH32V203C8T6 core board (64 KB flash,
20 KB RAM, a bluepill lookalike), the way they already run on the QT Py.
Flash and debug through the WCH-LinkE, not through the BOOT button. Then
measure what the bigger part changes: how big the zero-wait region is, how
much slow flash follows it, and whether spinel's presets can relax.

## What is connected (checked 2026-12-11)

| | |
|---|---|
| WCH-LinkE | USB `1a86:8010`, firmware 2.8, red LED = RISC-V mode, on the second hub (`1-7`) |
| LinkE serial port | `/dev/serial/by-id/usb-wch.cn_WCH-Link_735B8F06F839-if01` (group dialout, works for the user) |
| wiring, LinkE to board | SWDIO-PA13, SWCLK-PA14, GND-GND, 3V3-3V3, TX-PA10 (USART1 RX), RX-PA9 (USART1 TX) |
| board firmware now | WCH's RTC demo: prints `year/month/day/week/hour/min/sec:` and the time once a second on USART1 at 115200 |

Checked: the LinkE enumerates, and the board's TX (PA9) reaches the LinkE
UART. Not checked:
- the debug wire (SWDIO/SWCLK);
- LinkE TX to PA10 (the demo reads no input);
- whether the board's USB-C is plugged in. Look for a new device in `lsusb`.

Ask the user whether 3V3 from the LinkE and the board's USB-C are connected
at the same time: power from one or the other, not both.

## Blockers to clear first (need the user)

1. **No tool talks to the LinkE yet.** Installing `wlink` was refused by the
   automatic permission check, so ask the user to install it or to allow it.
   It is the prebuilt `wlink-v0.1.3-linux-x64.tar.gz` from
   github.com/ch32-rs/wlink/releases, copied into `~/.local/bin`; `wchisp`
   from the same project is already there.
2. **The LinkE's USB node is root-only** (`crw-rw-r-- root root`). A udev
   rule like the QT Py's (`tools/udev/61-spinel-mote-ch32.rules`) fixes it:
   `SUBSYSTEM=="usb", ATTR{idVendor}=="1a86", ATTR{idProduct}=="8010", MODE="0660", GROUP="dialout"`.
   The user installs it (sudo), then replugs the LinkE.

Then the first test is read-only: `wlink status`. It should name the probe,
attach, and print the chip (CH32V203C8, its ID and flash size). Read flash
and option bytes before writing anything. Keep a backup of the factory
image: `wlink dump` of the full flash to `~/board-backups/`.

## What to reuse

- **Board layer:** `baremetal/ch32v203g6/` (QT Py) is the template:
  - `board.c`: 48 MHz from HSI, SysTick, the watchdog, a UART console, the
    NeoPixel;
  - `usb_cdc.c`: the USB CDC console; the C8 has the same USBD peripheral
    on PA11/PA12;
  - `selfflash.c`: reflashing over the USB console;
  - `crt0.S` and `ch32v203g6.ld`.

  The WeAct board differs: 64K/20K, USART1 on PA9/PA10 (the QT Py console
  pad is USART2), an LED instead of a NeoPixel (find its pin on WeAct's
  schematic), and possibly an HSE crystal. Copy the directory to
  `baremetal/ch32v203c8/` rather than adding `#if`s.
- **Build and run:** `tools/qtpy-build.sh` and `tools/qtpy-run.py` (the
  self-flash protocol). `tools/ch32-size.sh` and `tools/ch32-qemu.sh` take
  `FLASH_KB=64 RAM_KB=20`.
- **The runtime archive:** `build/rt-riscv32imac-tiny-m`, built from
  `~/spinel-32k` (branch `mcu-trim-up`, fork `tomash/spinel` `mcu-trim`) with
  the command in `docs/ch32v203g6.md`. With 64K/20K the `small` preset may
  fit; it did for blink in the old size study.
- **History only:** `docs/ch32v203-size.md` and the worktree `~/spinel-ch32`
  (branch `target/ch32v203`): an older size study for this chip, from before
  any board layer. Read it; don't build on that branch.

## Lessons from the QT Py (each cost a recovery)

- **Startup code must not fault before the console is up.** On the QT Py a
  dead image meant holding BOOT and replugging. With the LinkE, halt the
  core and read `mepc`/`mcause` instead. Still, keep the clock, USB bring-up
  and the trap reporter in fast flash, and keep `.data`'s load copy
  word-aligned: crt0 copies it a word at a time. A misaligned copy took the
  QT Py down three times.
- **Self-flash marker bug, on `main` today:** if the board refuses an image
  header (TOOBIG), the host's image still streams in as console input. Every
  image holds the `SPNLFLSH` marker, so the scanner found it inside the
  image and rewrote the flash with garbage. The fix is on branch
  `qtpy/slow-text` (commit 41b4e16: marker stored XORed, refused length
  skipped, host waits for a refusal before sending the image). Take it if
  you use self-flash, until it lands on `main`.
- **Erased flash reads 0xE339E339** on WCH parts, not 0xFFFFFFFF.
- **The flash past the zero-wait region:** on the G6, the die has 224 KB.
  32 KB is zero-wait (copied to fast memory at reset); the rest runs in place
  17-38x slower (data reads 6x). It is readable, writable and executable at
  0x0800xxxx, and mirrored right after the zero-wait region. Measure the C8
  the same way: `app/qtpy/xflash_probe.rb` on branch `qtpy/xflash`, and
  `docs/xflash.md` there.
- **The QT Py's slow-code region** (branch `qtpy/slow-text`): cold code
  linked into slow flash. All 10 board programs pass with it. On the C8 the
  same split would leave more of the 64 KB for the hot path.
- **Option bytes:** don't write them without asking the user. A bad value
  can lock the chip, though the LinkE can usually unprotect it.

## House rules (from the user)

- Commit and push each milestone, and open a draft PR early. No stacked PRs:
  base on `main`.
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`;
  PR bodies end with `🤖 Generated with [Claude Code](https://claude.com/claude-code)`.
- Wrap long CPU-heavy jobs in `cpulimit -l 400 -f --`; the machine overheats.
- Spinel compiler work goes to the `fork` remote (tomash/spinel), never
  `origin`.
- The QT Py is still connected (hub port `1-7.2`) and another session works
  on it: don't flash it.
