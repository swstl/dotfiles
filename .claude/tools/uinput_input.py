#!/usr/bin/env python3
"""Real-input tester for Hyprland binds/cursor: virtual keyboard + mouse via /dev/uinput (no evdev
module). Key codes are linux input codes (125 LEFTMETA, 56 LEFTALT, 38 L). Run with python3 -I. Usage:
  uinput_input.py keys 125,56,38      press chord (LEFTMETA, LEFTALT, L) and release
  uinput_input.py move DX DY STEPS    relative mouse motion, 1 ms per step
  uinput_input.py clickout DX         one jump of DX px, then a left click at once
Clicks land on real windows: put a throwaway floating window under the target first.
"""
import fcntl, os, struct, sys, time

UI_SET_EVBIT, UI_SET_KEYBIT, UI_SET_RELBIT = 0x40045564, 0x40045565, 0x40045566
UI_DEV_SETUP, UI_DEV_CREATE, UI_DEV_DESTROY = 0x405C5503, 0x5501, 0x5502
EV_SYN, EV_KEY, EV_REL = 0, 1, 2


def make(name, keys=(), rel=False):
    fd = os.open("/dev/uinput", os.O_WRONLY | os.O_NONBLOCK)
    fcntl.ioctl(fd, UI_SET_EVBIT, EV_KEY)
    for k in keys:
        fcntl.ioctl(fd, UI_SET_KEYBIT, k)
    if rel:
        fcntl.ioctl(fd, UI_SET_EVBIT, EV_REL)
        fcntl.ioctl(fd, UI_SET_RELBIT, 0)
        fcntl.ioctl(fd, UI_SET_RELBIT, 1)
    setup = struct.pack("HHHH80sI", 3, 0x1234, 0x5678, 1, name.encode(), 0)
    fcntl.ioctl(fd, UI_DEV_SETUP, setup)
    fcntl.ioctl(fd, UI_DEV_CREATE)
    return fd


def emit(fd, t, c, v):
    os.write(fd, struct.pack("llHHi", 0, 0, t, c, v))


def syn(fd):
    emit(fd, EV_SYN, 0, 0)


if __name__ == "__main__":
    mode = sys.argv[1]
    if mode == "keys":
        keys = [int(k) for k in sys.argv[2].split(",")]
        fd = make("claude-test-kbd", keys=range(1, 128))
        time.sleep(0.8)  # let libinput/Hyprland add the device
        for k in keys:
            emit(fd, EV_KEY, k, 1); syn(fd); time.sleep(0.03)
        for k in reversed(keys):
            emit(fd, EV_KEY, k, 0); syn(fd); time.sleep(0.03)
    elif mode == "clickout":  # one jump of DX px, then left click right away (before a 1 ms tick)
        fd = make("claude-test-mouse", keys=(0x110, 0x111), rel=True)
        time.sleep(0.8)
        emit(fd, EV_REL, 0, int(sys.argv[2])); syn(fd)
        emit(fd, EV_KEY, 0x110, 1); syn(fd)
        emit(fd, EV_KEY, 0x110, 0); syn(fd)
    else:
        dx, dy, steps = int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
        fd = make("claude-test-mouse", keys=(0x110, 0x111), rel=True)
        time.sleep(0.8)
        for _ in range(steps):
            emit(fd, EV_REL, 0, dx // steps); emit(fd, EV_REL, 1, dy // steps); syn(fd)
            time.sleep(0.001)
    time.sleep(0.2)
    fcntl.ioctl(fd, UI_DEV_DESTROY)
    os.close(fd)
