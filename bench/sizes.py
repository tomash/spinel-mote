#!/usr/bin/env python3
"""bench/sizes.py MAP -- split a linker map into runtime / app / rest, as
flash, .data, .bss. Runtime = libspinel_rt or the mrubyc component; app =
the generated app.c (spinel) or the bytecode app_mrb.c (mruby/c)."""
import re, sys, collections
lines = open(sys.argv[1], errors="replace").read().splitlines()
row = re.compile(r"^\s+0x([0-9a-f]+)\s+0x([0-9a-f]+)\s+(\S+)$")
one = re.compile(r"^ (\.\S+)\s+0x([0-9a-f]+)\s+0x([0-9a-f]+)\s+(\S+)$")
start = next((i for i, l in enumerate(lines) if l.startswith("Linker script and memory map")), 0)
tot, pending = collections.Counter(), None
for l in lines[start:]:
    m = one.match(l)
    if m:
        sec, addr, size, origin = m.group(1), int(m.group(2), 16), int(m.group(3), 16), m.group(4); pending = None
    else:
        r = row.match(l)
        if r and pending:
            sec, addr, size, origin = pending, int(r.group(1), 16), int(r.group(2), 16), r.group(3); pending = None
        else:
            pending = l.strip() if re.match(r"^ \.\S+$", l) else None
            continue
    if addr == 0 or size == 0 or sec.startswith((".debug", ".comment", ".note", ".riscv.attributes")):
        continue
    if "libspinel_rt" in origin or "libmrubyc.a" in origin or "/mrubyc/" in origin:
        who = "rt"
    elif re.search(r"app(_mrb)?\.c\.obj", origin):
        who = "app"
    else:
        who = "other"
    kind = "bss" if (".bss" in sec or "COMMON" in sec) else ("data" if ".data" in sec else "flash")
    tot[(who, kind)] += size
print(" ".join(f"{w}_{k}={tot[(w,k)]}" for w in ("rt", "app", "other") for k in ("flash", "data", "bss")))
