#!/bin/bash
# sz.sh <spinel-src> <rt-suffix> <app.rb>... -- CH32 tiny sizes (handoff recipe)
SRC=$1 SUF=$2; shift 2
cd ~/projects/spinel-mote-ch32
env SPINEL_SRC=$SRC SPINEL_PRESET=tiny SPINEL_FLAGS="--no-bigint --proc-arg-slots=16" RT_DIR=build/rt-riscv32imac$SUF \
  APP_OPT="-Os -msave-restore" APP_DEFS="-I$PWD/baremetal/include -DSP_NO_SLAB -DSP_NO_GC_PHASES ${NF_DEFS:-}" \
  EXTRA_SRCS="baremetal/tinystdio.c baremetal/setjmp.S ${NF_EXTRA:-}" LINK_FLAGS="-Wl,-z,muldefs" TOP=${TOP:-0} FLASH_KB=512 \
  tools/ch32-size.sh "$@"
