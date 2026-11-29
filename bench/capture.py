#!/usr/bin/env python3
"""bench/capture.py PORT [TIMEOUT] -- reset the board (DTR/RTS sequence as in
tools/monitor.py) and print serial output until a BENCHDONE line, a crash
marker, or TIMEOUT seconds."""
import serial, sys, time
port, limit = sys.argv[1], float(sys.argv[2]) if len(sys.argv) > 2 else 90
p = serial.Serial(port, 115200, timeout=0.1)
p.dtr = False; time.sleep(0.3); p.rts = True; time.sleep(0.1); p.rts = False
t0, buf = time.time(), b""
while time.time() - t0 < limit:
    buf += p.read(4096)
    if b"BENCHDONE" in buf or b"Guru Meditation" in buf or b"abort()" in buf:
        time.sleep(0.3); buf += p.read(4096); break
p.close()
sys.stdout.write(buf.decode("utf-8", "replace"))
