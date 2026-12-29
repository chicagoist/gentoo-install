#!/usr/bin/env python3
"""Send lines slowly to the persistent serial bridge and print new serial output.
Usage: serial_cmd_T430.py [--wait N] line1 [line2 ...]
  or: serial_cmd_T430.py --listen N
"""
import socket, sys, time, re

SOCK = "/tmp/t430-cmd.sock"
LOG = "/tmp/t430-serial.log"
OFF = "/tmp/t430-serial.offset"
CHAR_DELAY = 0.05

def read_new():
    try:
        off = int(open(OFF).read().strip())
    except Exception:
        off = 0
    try:
        data = open(LOG, "rb").read()
    except FileNotFoundError:
        data = b""
    if off > len(data):
        off = 0
    chunk = data[off:]
    open(OFF, "w").write(str(len(data)))
    text = chunk.decode("utf-8", "replace")
    clean = re.sub(r"\x1b\[[0-9;?]*[A-Za-z]", "", text).replace("\r", "")
    return clean

def send_slow(s, text):
    for ch in text:
        s.sendall(ch.encode())
        time.sleep(CHAR_DELAY)

def main():
    args = sys.argv[1:]
    wait = 3.0
    listen = None
    lines = []
    i = 0
    while i < len(args):
        if args[i] == "--wait":
            wait = float(args[i+1]); i += 2
        elif args[i] == "--listen":
            listen = float(args[i+1]); i += 2
        else:
            lines.append(args[i]); i += 1
    if lines:
        s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        s.connect(SOCK)
        for ln in lines:
            send_slow(s, ln)
            time.sleep(0.2)
            send_slow(s, "\n")
            time.sleep(0.7)
        time.sleep(wait)
    else:
        time.sleep(listen or 1.0)
    print(read_new(), end="")

if __name__ == "__main__":
    main()
