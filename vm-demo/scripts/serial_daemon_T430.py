#!/usr/bin/env python3
"""Persistent client for QEMU serial TCP (127.0.0.1:4455).
Logs serial output to /tmp/t430-serial.log and forwards data from
/tmp/t430-cmd.sock to the serial port.
"""
import socket, os, select

HOST, PORT = "127.0.0.1", 4455
LOG = "/tmp/t430-serial.log"
SOCK = "/tmp/t430-cmd.sock"

def main():
    s = socket.create_connection((HOST, PORT), timeout=5)
    s.setblocking(False)
    try: os.unlink(SOCK)
    except FileNotFoundError: pass
    srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    srv.bind(SOCK)
    srv.listen(5)
    srv.setblocking(False)
    log = open(LOG, "wb", buffering=0)
    clients = []
    print("daemon connected", flush=True)
    while True:
        try:
            r, _, _ = select.select([s, srv] + clients, [], [], 0.5)
        except InterruptedError:
            continue
        if srv in r:
            c, _ = srv.accept()
            c.setblocking(False)
            clients.append(c)
        if s in r:
            try:
                data = s.recv(65536)
            except BlockingIOError:
                data = b""
            if not data:
                print("serial EOF", flush=True)
                break
            log.write(data)
        for c in list(clients):
            if c in r:
                try:
                    data = c.recv(4096)
                except (BlockingIOError, ConnectionResetError):
                    continue
                if data:
                    try:
                        s.setblocking(True)
                        s.sendall(data)
                    except (BlockingIOError, BrokenPipeError):
                        pass
                    finally:
                        try:
                            s.setblocking(False)
                        except OSError:
                            pass
                else:
                    clients.remove(c)
                    c.close()

if __name__ == "__main__":
    main()
