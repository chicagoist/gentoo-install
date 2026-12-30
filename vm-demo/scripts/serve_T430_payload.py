#!/usr/bin/env python3
"""Serve the T430 kernel/modules/nvidia/firmware payload to the live VM."""
import http.server
import os
import socketserver
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PORT = 8000

class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory="/tmp", **kwargs)
    def log_message(self, fmt, *args):
        print("http:", fmt % args, flush=True)

if __name__ == "__main__":
    os.chdir("/tmp")
    with socketserver.TCPServer(("0.0.0.0", PORT), Handler) as httpd:
        print("Serving /tmp on port", PORT, flush=True)
        httpd.serve_forever()
