#!/usr/bin/env python3
"""tools/qtpy-run.py -- flash a build/qtpy/*.bin onto the QT Py CH32V203 over
USB and show its console.

  tools/qtpy-run.py build/qtpy/hello.bin      # flash, then run and print
  tools/qtpy-run.py --no-flash                # just open the console (runs the program
                                              # if it is waiting for a terminal)

Flashing: if spinel-mote's USB console is up, the image goes over it and
the running program writes it into its own flash (baremetal/ch32v203g6/
selfflash.c), then restarts into it. Otherwise (factory firmware, a broken
image, a program stuck in a loop that never prints or sleeps) hold BOOT
while plugging the board in: WCH's ISP loader comes up and wchisp
(github.com/ch32-rs/wchisp) writes the image. --isp forces that path. The program waits for the
console to be opened, so nothing is lost before this script reads it. The
run ends at the board layer's "[exit N]" or "[trap ...]" line; the exit
status is N (1 for a trap or a timeout).

Needs pyserial, wchisp on PATH and tools/udev/61-spinel-mote-ch32.rules.
"""
import argparse, glob, re, struct, subprocess, sys, time, zlib

ISP_IDS = ("4348:55e0", "1a86:55e0")


def console_port():
    ports = glob.glob("/dev/serial/by-id/usb-spinel-mote_QT_Py_CH32V203_*")
    return ports[0] if ports else None


def isp_present():
    out = subprocess.run(["lsusb"], capture_output=True, text=True).stdout
    return any(i in out for i in ISP_IDS)


def wait(pred, secs):
    end = time.time() + secs
    while time.time() < end:
        r = pred()
        if r:
            return r
        time.sleep(0.1)
    return None


def gone(port):
    return not glob.glob(port)


def self_flash(port, image):
    """send the image to the running program; True once it answered OK"""
    import serial
    s = serial.Serial(port, 115200, timeout=0.05)
    s.dtr = True
    time.sleep(0.1)
    # the header alone first: a board that refuses it (TOOBIG: an older
    # self-flash with a smaller limit) is told nothing more
    s.write(b"SPNLFLSH" + struct.pack("<II", len(image), zlib.crc32(image)))
    s.flush()
    buf, end = b"", time.time() + 0.5
    while time.time() < end and b"TOOBIG\r\n" not in buf:
        buf += s.read(max(1, s.in_waiting))
    if b"TOOBIG\r\n" in buf:
        sys.exit("self-flash: the board refused the image as too big; nothing was written")
    s.write(image)
    s.flush()
    end = time.time() + 90
    while time.time() < end:
        try:
            # only what has arrived: the board detaches ~50 ms after "OK", and
            # a read still waiting for more raises on the hangup and drops
            # the bytes it already had
            buf += s.read(max(1, s.in_waiting))
        except (serial.SerialException, OSError):
            # the "OK" can be lost in the hangup: the new image's console
            # coming back means it worked
            wait(lambda: gone(port), 3)
            if wait(console_port, 10):
                print(f"self-flash: {len(image)} B written (the board restarted before its OK was read)")
                return True
            print("self-flash: the board left without answering")
            break
        if b"OK\r\n" in buf:
            print(f"self-flash: {len(image)} B written, CRC OK")
            try:
                s.close()
            except Exception:
                pass
            wait(lambda: gone(port), 5)
            return True
        if b"ERR\r\n" in buf:
            print("self-flash: the board reports a bad write (CRC); falling back to the ISP loader")
            break
        if b"TOOBIG\r\n" in buf:
            sys.exit("self-flash: the board refused the image as too big; nothing was written")
    else:
        print("self-flash: no answer (is the program in a loop that never prints or sleeps?)")
    try:
        s.close()
    except Exception:
        pass
    return False


def isp_flash(binpath):
    if not isp_present():
        print("waiting for the ISP loader: hold BOOT and plug the QT Py in (180 s)")
        if not wait(isp_present, 180):
            sys.exit("no ISP loader (USB 4348:55e0) showed up")
    time.sleep(0.3)
    r = subprocess.run(["wchisp", "flash", binpath])
    if r.returncode:
        sys.exit(f"wchisp failed ({r.returncode})")


def flash(binpath, force_isp=False):
    image = open(binpath, "rb").read()
    # 32 KB of zero-wait flash, then 32 KB of slow code (ch32v203g6-slow.ld)
    if not image or len(image) > 64 * 1024:
        sys.exit(f"{binpath}: {len(image)} B does not fit the 64 KB the program may use")
    port = None if force_isp or isp_present() else console_port()
    if port and self_flash(port, image):
        return
    isp_flash(binpath)


def run(timeout):
    import serial
    port = wait(console_port, 10)
    if not port:
        sys.exit("the console (/dev/serial/by-id/usb-spinel-mote_QT_Py_CH32V203_*) did not show up")
    s = None
    for _ in range(30):  # udev may not have finished with the node yet
        try:
            s = serial.Serial(port, 115200, timeout=0.2)
            break
        except serial.SerialException:
            time.sleep(0.1)
    if s is None:
        sys.exit(f"cannot open {port}")
    s.dtr = True
    end, buf, status = time.time() + timeout, b"", None
    while time.time() < end and status is None:
        chunk = s.read(256)
        if not chunk:
            continue
        buf += chunk
        while b"\n" in buf:
            line, buf = buf.split(b"\n", 1)
            text = line.decode(errors="replace").rstrip("\r")
            print(text, flush=True)
            m = re.match(r"\[exit (-?\d+)\]", text)
            if m:
                status = int(m.group(1))
            elif text.startswith("[trap"):
                status = 1
    s.close()
    if status is None:
        print(f"(no [exit] within {timeout} s)", file=sys.stderr)
        return 1
    return status


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("bin", nargs="?")
    ap.add_argument("--no-flash", action="store_true")
    ap.add_argument("--isp", action="store_true", help="flash through WCH's ISP loader (BOOT button)")
    ap.add_argument("--timeout", type=float, default=30)
    a = ap.parse_args()
    if not a.no_flash:
        if not a.bin:
            ap.error("give a .bin to flash, or --no-flash")
        flash(a.bin, a.isp)
    sys.exit(run(a.timeout))


if __name__ == "__main__":
    main()
