#!/usr/bin/env python3
"""Send keyboard/mouse input to the QEMU GTK window and take screenshots.
Usage:
  vm_gui_ctl_T430.py shot out.png
  vm_gui_ctl_T430.py type "text"
  vm_gui_ctl_T430.py key Return
  vm_gui_ctl_T430.py sleep 1
  vm_gui_ctl_T430.py click 100 100
Environment: DISPLAY (default :0), window matched by name substring 'Gentoo T430'.
"""
import sys, time, subprocess
from Xlib import display, X, XK
from Xlib.ext import xtest

TITLE = "Gentoo T430"

def get_disp():
    return display.Display()

def find_win(d):
    root = d.screen().root
    res = []
    def walk(w):
        try:
            name = w.get_wm_name()
        except Exception:
            name = None
        if name and TITLE in name:
            res.append(w)
        try:
            for c in w.query_tree().children:
                walk(c)
        except Exception:
            pass
    walk(root)
    return res

def focus(d):
    ws = find_win(d)
    if not ws:
        raise SystemExit("QEMU window not found")
    w = ws[0]
    w.set_input_focus(X.RevertToParent, X.CurrentTime)
    d.sync()
    time.sleep(0.2)
    return w

def keycode_shift(d, ks):
    kc = d.keysym_to_keycode(ks)
    if not kc:
        raise SystemExit("no keycode for keysym %s" % ks)
    if d.keycode_to_keysym(kc, 0) == ks:
        return kc, False
    if d.keycode_to_keysym(kc, 1) == ks:
        return kc, True
    # try other keycodes
    for k in range(8, 256):
        try:
            if d.keycode_to_keysym(k, 0) == ks:
                return k, False
            if d.keycode_to_keysym(k, 1) == ks:
                return k, True
        except Exception:
            pass
    raise SystemExit("no plain/shift keycode for keysym %s" % ks)

NAMES = {
    "\n": "Return", "\t": "Tab", " ": "space",
}
SPECIAL = {
    "Return": "Return", "Enter": "Return", "Tab": "Tab", "Escape": "Escape",
    "BackSpace": "BackSpace", "space": "space", "Up": "Up", "Down": "Down",
    "Left": "Left", "Right": "Right", "Home": "Home", "End": "End",
    "Page_Up": "Prior", "Page_Down": "Next", "Delete": "Delete",
}

def send_key(d, name):
    ks = XK.string_to_keysym(SPECIAL.get(name, name))
    if ks == 0:
        raise SystemExit("unknown key %s" % name)
    kc, shift = keycode_shift(d, ks)
    shift_kc = d.keysym_to_keycode(XK.string_to_keysym("Shift_L"))
    if shift:
        xtest.fake_input(d, X.KeyPress, shift_kc)
    xtest.fake_input(d, X.KeyPress, kc)
    xtest.fake_input(d, X.KeyRelease, kc)
    if shift:
        xtest.fake_input(d, X.KeyRelease, shift_kc)
    d.sync()
    time.sleep(0.06)

def type_text(d, text):
    for ch in text:
        if ch in NAMES:
            send_key(d, NAMES[ch])
            continue
        ks = ord(ch) if ord(ch) < 0x100 else XK.string_to_keysym(ch)
        if ks == 0:
            raise SystemExit("cannot type char %r" % ch)
        kc, shift = keycode_shift(d, ks)
        shift_kc = d.keysym_to_keycode(XK.string_to_keysym("Shift_L"))
        if shift:
            xtest.fake_input(d, X.KeyPress, shift_kc)
        xtest.fake_input(d, X.KeyPress, kc)
        xtest.fake_input(d, X.KeyRelease, kc)
        if shift:
            xtest.fake_input(d, X.KeyRelease, shift_kc)
        d.sync()
        time.sleep(0.04)

def shot(path):
    ws = find_win(get_disp())
    if not ws:
        raise SystemExit("QEMU window not found")
    wid = ws[0].id
    subprocess.run(["import", "-display", ":0", "-window", str(wid), path], check=True)
    print("saved", path)

def click(d, x, y):
    root = d.screen().root
    xtest.fake_input(d, X.MotionNotify, x=x, y=y)
    d.sync()
    time.sleep(0.1)
    xtest.fake_input(d, X.ButtonPress, 1)
    xtest.fake_input(d, X.ButtonRelease, 1)
    d.sync()
    time.sleep(0.1)

def main():
    cmd = sys.argv[1]
    d = get_disp()
    if cmd == "shot":
        shot(sys.argv[2])
    elif cmd == "type":
        focus(d)
        type_text(d, sys.argv[2])
    elif cmd == "key":
        focus(d)
        send_key(d, sys.argv[2])
    elif cmd == "sleep":
        time.sleep(float(sys.argv[2]))
    elif cmd == "click":
        focus(d)
        click(d, int(sys.argv[2]), int(sys.argv[3]))
    else:
        raise SystemExit("unknown command")

if __name__ == "__main__":
    main()
