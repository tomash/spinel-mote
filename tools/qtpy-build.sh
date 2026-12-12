#!/bin/bash
# tools/qtpy-build.sh -- build a Ruby app into a flashable image for the
# Adafruit QT Py CH32V203 (CH32V203G6: 32 KB flash / 10 KB SRAM).
#
#   tools/qtpy-build.sh app/qtpy/hello.rb      # -> build/qtpy/hello.bin (+ .elf)
#
# It is tools/ch32-size.sh's build (same flags as the size and qemu runs in
# docs/ch32v203g6.md) with the board's startup, linker script and board
# layer (baremetal/ch32v203g6/), then objcopy to a raw binary for address 0.
# Flash it with wchisp (docs/ch32v203g6.md, "On the board").
#
# Environment: SPINEL_SRC (default ~/spinel-32k, branch mcu-trim, d073e69f2a or later), RT_DIR
# (default build/rt-riscv32imac-tiny-m, from tools/build-rt.sh as documented).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[[ $# -ge 1 ]] || { echo "usage: $0 app.rb ..." >&2; exit 1; }
# USB_HID=0: the console alone, without the USB keyboard (usb_cdc.c)
HIDF=""; [[ "${USB_HID:-1}" == 0 ]] && HIDF=" -DUSB_NO_HID"
BIN="$(dirname "$(ls ~/.espressif/tools/riscv32-esp-elf/*/riscv32-esp-elf/bin/riscv32-esp-elf-gcc | tail -1)")"
env SPINEL_SRC="${SPINEL_SRC:-$HOME/spinel-32k}" SPINEL_PRESET=tiny \
  SPINEL_FLAGS="--no-bigint --proc-arg-slots=16 --exceptions=abort" \
  RT_DIR="${RT_DIR:-$ROOT/build/rt-riscv32imac-tiny-m}" APP_OPT="-Os -msave-restore$HIDF" \
  APP_DEFS="-I$ROOT/baremetal/include -DSP_NO_SLAB -DSP_NO_GC_PHASES -DSP_EXC_ABORT" \
  CRT0=baremetal/ch32v203g6/crt0.S LDSCRIPT=baremetal/ch32v203g6/ch32v203g6.ld \
  EXTRA_SRCS="baremetal/ch32v203g6/board.c baremetal/ch32v203g6/usb_cdc.c baremetal/ch32v203g6/selfflash.c baremetal/tinystdio.c baremetal/nopipe.c baremetal/udiv64.c" \
  LINK_FLAGS="-Wl,-z,muldefs" FLASH_KB=32 RAM_KB=10 TOP=8 \
  "$ROOT/tools/ch32-size.sh" "$@"
mkdir -p "$ROOT/build/qtpy"
for rb in "$@"; do
  b="$(basename "$rb" .rb)"
  "$BIN/riscv32-esp-elf-objcopy" -O binary "$ROOT/build/ch32/$b.elf" "$ROOT/build/qtpy/$b.bin"
  cp "$ROOT/build/ch32/$b.elf" "$ROOT/build/qtpy/$b.elf"
  echo "-> build/qtpy/$b.bin ($(stat -c %s "$ROOT/build/qtpy/$b.bin") B)"
done
