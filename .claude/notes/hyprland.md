# Hyprland notes

- **Version** (2026-11-16): Hyprland 0.56.2, uwsm 0.27.1, systemd 262.
- **`hyprctl dispatch` takes a Lua expression** with the Lua config, not the old `exec <cmd>` form. Example: `hyprctl dispatch 'hl.dsp.exec_cmd("kitty")'`. The old form fails with `')' expected near ...`.
- **`hyprctl binds -j` does not show the command of a Lua bind** (no `exec` dispatcher or arg is listed), so a bind's command cannot be verified from there. Check the Lua file instead.
- **App launching rule**: anything started with a plain `hl.dsp.exec_cmd(...)` or from rofi runs inside the compositor's cgroup (`session.slice/wayland-wm@hyprland.desktop.service`). Apps the user opens must go through `uwsm app -- <cmd>` so each gets its own `app-Hyprland-*.scope`:
  - `keybindings.lua` has a local helper `app(cmd)` for this; use it for every app shortcut.
  - `home/.config/rofi/config.rasi` sets `run-command: "uwsm app -- {cmd}";` (the form uwsm's README recommends for rofi).
  - Small helpers and autostart daemons (waybar, applets, scripts) can stay on plain `exec_cmd`.
- **Check where a process landed**: `cat /proc/<pid>/cgroup`, or `systemctl --user list-units --type=scope`.
- **Auto-lock toggle** (2026-12-05): `SUPER+CTRL+L` kills or restarts `hypridle` (`idle_toggle` in `keybindings.lua`), with a notify-send message. The toggle lasts for the session only; hypridle starts again at login (`userprefs.lua`). The key used to be `group.next`; `SUPER+CTRL+H` (`group.prev`) is still bound.
- **No cursor-confine dispatcher or window prop** in 0.57 (only the pointer-constraints protocol, which the client itself must request). Lua has no mouse-move event; `hl.timer({...type="repeat"})` + `hl.get_cursor_pos()` + `hl.dsp.cursor.move` is the way. (2026-12-18)
- **Mouse lock** (2026-12-18): `SUPER+ALT+L` in `keybindings.lua`; 1 ms timer + pass-through `mouse:272-276` binds clamp the cursor to the *active* window; `follow_mouse` and `float_switch_override_focus` are 0 while on. Binds run before Hyprland picks the clicked window.
- **Runtime Lua**: `hyprctl dispatch 'function() ... end'` runs any Lua in the config's state (globals persist until `hyprctl reload`); `hl.config({...})` works at runtime. No `wtype`/`ydotool`, but `/dev/uinput` is user-writable: `.claude/tools/uinput_input.py` presses binds and moves/clicks for real tests.
