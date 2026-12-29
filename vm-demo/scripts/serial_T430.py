#!/usr/bin/env python3
"""Send commands to the live T430 serial console (QEMU -serial tcp) and print output.
Usage: serial_T430.py 'command1' 'command2' ... [--wait N] [--out FILE]
Or:    serial_T430.py --listen N
Connects to 127.0.0.1:4455.
"""
import socket, sys, time, select, os

HOST, PORT = "127.0.0.1", 4455

def main():
    args = sys.argv[1:]
    wait_after = 3.0
    listen_only = None
    out_file = None
    cmds = []
    i = 0
    while i < len(args):
        a = args[i]
        if a == "--wait":
            wait_after = float(args[i+1]); i += 2
        elif a == "--out":
            out_file = args[i+1]; i += 2
        elif a == "--listen":
            listen_only = float(args[i+1]); i += 2
        else:
            cmds.append(a); i += 1
    s = socket.create_connection((HOST, PORT), timeout=5)
    s.setblocking(False)
    out = b""
    def drain(dur):
        nonlocal out
        end = time.time() + dur
        while time.time() < end:
            r, _, _ = select.select([s], [], [], 0.2)
            if r:
                try:
                    data = s.recv(65536)
                except BlockingIOError:
                    continue
                if not data:
                    break
                out += data
    drain(0.5)
    if listen_only is not None:
        drain(listen_only)
    else:
        for c in cmds:
            s.sendall(c.encode() + b"\n")
            drain(0.4)
        drain(wait_after)
    # strip ANSI escapes roughly
    text = out.decode("utf-8", "replace")
    import re
    clean = re.sub(r"\x1b\[[0-9;?]*[A-Za-z]", "", text).replace("\r", "")
    if out_file:
        open(out_file, "w").write(clean)
    print(clean)

if __name__ == "__main__":
    main()
