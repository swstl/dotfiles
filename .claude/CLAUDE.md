# Dotfiles

Personal desktop config for CachyOS + Hyprland (started through `uwsm`, login via sddm). `home/` mirrors `$HOME`; `~/.config/hypr`, `~/.config/rofi` and scripts in `~/.local/share/bin` are symlinks into this repo, so edits here are live.

- Hyprland config is **Lua** (`home/.config/hypr/*.lua`, API object `hl`). The `.conf` files under `home/.config/hypr/old/` are the previous config and are not loaded.
- Apply changes: `hyprctl reload`, then `hyprctl configerrors` (empty output means fine). Syntax check first with `luac -p <file>`.

## Project memory
- .claude/notes/hyprland.md: Lua config facts, testing Lua via hyprctl, `uwsm app` launching, mouse lock
- .claude/tools/: test scripts; each says in its header what it does and how to run it
- .claude/notes/screenrecord.md: SUPER+ALT+P recorder (screenrec) and clipedit editor
- .claude/notes/errors.md: fixed errors and their root causes
- .claude/notes/audio.md: PipeWire mic filter (smart filter, plugin lookup, raw-mic recording)
- .claude/notes/brightness.md: monitor brightness over DDC/CI (ddcci driver, udev rule, waybar, flaky ASUS)
- home/.local/share/youtube-focus: unpacked Brave extension, loaded via brave://extensions (Load unpacked). Before 18:00 it hides the YouTube home feed, Shorts, related videos and end screens, and turns autoplay off. Hour and feed paths are constants at the top of focus.js. YouTube DOM selectors are in focus.css; when YouTube changes its markup, fix them there.
