-- █▄▀ █▀▀ █▄█ █▄▄ █ █▄░█ █▀▄ █ █▄░█ █▀▀ █▀
-- █░█ ██▄ ░█░ █▄█ █ █░▀█ █▄▀ █ █░▀█ █▄█ ▄█

-- See https://wiki.hypr.land/configuring/core/binds/

-- Main modifier
local mainMod = "SUPER" -- super / meta / windows key

-- Assign apps
local term = "kitty"
local editor = "nvim"
local file = "dolphin"
local browser = "brave --password-store=kwallet5"
local secondary_browser = "librewolf"

-- Commands
local capture_select = [[grim -g "$(slurp)" - | wl-copy]]
-- monitor under the cursor over DDC/CI; also redraws the waybar brightness module
local brightness_up = "~/.config/waybar/brightness.sh 5%+"
local brightness_down = "~/.config/waybar/brightness.sh 5%-"
-- auto-lock on/off: stops or starts hypridle (also stops screen-off and lock-before-sleep while off)
local idle_toggle = [[if pkill -x hypridle; then notify-send -u low 'Auto-lock off'; else hypridle & notify-send -u low 'Auto-lock on'; fi]]

-- Window/Session actions
hl.bind(mainMod .. " + C", hl.dsp.window.close())
hl.bind("ALT + F4", hl.dsp.window.close())
hl.bind(mainMod .. " + Delete", hl.dsp.exit())
hl.bind(mainMod .. " + W", hl.dsp.window.float({ action = "toggle" })) -- toggle the window between focus and float
hl.bind(mainMod .. " + W", hl.dsp.window.center()) -- toggle the window between focus and float
hl.bind(mainMod .. " + G", hl.dsp.group.toggle()) -- toggle the window between focus and group
hl.bind(mainMod .. " + Return", hl.dsp.window.fullscreen({ mode = "maximized" })) -- toggle the window between focus and fullscreen
hl.bind(mainMod .. " + CTRL + Return", hl.dsp.window.fullscreen({ mode = "fullscreen" })) -- toggle the window between focus and fullscreen
hl.bind(mainMod .. " + SHIFT + Caps_Lock", hl.dsp.exec_cmd("swaylock")) -- launch lock screen
hl.bind(mainMod .. " + Caps_Lock", hl.dsp.exec_cmd("hyprlock")) -- launch lock screen
hl.bind(mainMod .. " + SHIFT + F", hl.dsp.exec_cmd("windowpin")) -- toggle pin on focused window
hl.bind(mainMod .. " + BackSpace", hl.dsp.exec_cmd("logoutlaunch")) -- launch logout menu
hl.bind("CTRL + ALT + W", hl.dsp.exec_cmd("killall waybar || waybar")) -- toggle waybar
hl.bind(mainMod .. " + CTRL + L", hl.dsp.exec_cmd(idle_toggle)) -- toggle automatic screen lock

-- Mouse lock (SUPER+ALT+L): keeps the cursor inside the focused window, for games that let it
-- slip onto other monitors. Hyprland has no confine dispatcher, so a 1 ms timer pulls the cursor
-- back, and every mouse button press clamps first. While on, these input options are 0 so the
-- cursor touching another window (floating ones included) cannot move focus there.
-- Switching window by keybind moves the lock with the focus. Off on the same key or config reload.
-- ponytail: polling, the cursor can show outside for ~1 ms; gamescope --force-grab-cursor if that matters.
local mouse_lock = { on = false, saved = {} }
local mouse_lock_opts = { "follow_mouse", "float_switch_override_focus" }
local function mouse_lock_clamp()
    if not mouse_lock.on then return end
    local w = hl.get_active_window()
    if not w then return end
    local p, at, size = hl.get_cursor_pos(), w.at, w.size
    local x = math.min(math.max(p.x, at.x), at.x + size.x - 1)
    local y = math.min(math.max(p.y, at.y), at.y + size.y - 1)
    if x ~= p.x or y ~= p.y then hl.dispatch(hl.dsp.cursor.move({ x = x, y = y })) end
end
mouse_lock.timer = hl.timer(mouse_lock_clamp, { timeout = 1, type = "repeat" })
mouse_lock.timer:set_enabled(false)
-- A click can come before the next tick. Binds run before Hyprland picks the clicked window,
-- so clamping here too makes the click land in the locked window instead of focusing another.
for button = 272, 276 do -- left, right, middle, side buttons
    hl.bind("mouse:" .. button, mouse_lock_clamp, { non_consuming = true, ignore_mods = true })
end
hl.bind(mainMod .. " + ALT + L", function()
    mouse_lock.on = not mouse_lock.on
    local input = {}
    for _, k in ipairs(mouse_lock_opts) do
        if mouse_lock.on then
            mouse_lock.saved[k] = hl.get_config("input." .. k)
            input[k] = 0
        else
            input[k] = mouse_lock.saved[k]
        end
    end
    hl.config({ input = input })
    mouse_lock.timer:set_enabled(mouse_lock.on)
    hl.exec_cmd("notify-send -u low 'Mouse lock " .. (mouse_lock.on and "on" or "off") .. "'")
end)

hl.bind("CTRL + SHIFT + Print", hl.dsp.exec_cmd(capture_select)) -- takes a screenshot of selected part

-- Application shortcuts
-- Apps start in their own systemd scope (uwsm app). Without it they share Hyprland's
-- cgroup, and an out-of-memory kill of one app takes the whole session down.
local function app(cmd)
    return hl.dsp.exec_cmd("uwsm app -- " .. cmd)
end
hl.bind(mainMod .. " + Q", app(term)) -- launch terminal emulator
hl.bind(mainMod .. " + E", app(file)) -- launch file manager
hl.bind(mainMod .. " + B", app(editor)) -- launch text editor
hl.bind(mainMod .. " + F", app(browser)) -- launch web browser
hl.bind(mainMod .. " + SHIFT + F", app(secondary_browser)) -- launch secondary web browser
hl.bind(mainMod .. " + SHIFT + CTRL + F", app("torbrowser-launcher")) -- launch secondary web browser
hl.bind("CTRL + SHIFT + Escape", hl.dsp.exec_cmd("sysmonlaunch")) -- launch system monitor (htop/btop or fallback to top)

-- Rofi menus
hl.bind(mainMod .. " + Escape", hl.dsp.exec_cmd("hyprlock")) -- launch lock screen
hl.bind(mainMod .. " + Tab", hl.dsp.exec_cmd("rofi-drun-spin")) -- launch application launcher
hl.bind(mainMod .. " + SHIFT + E", hl.dsp.exec_cmd("pkill -x rofi || rofilaunch f")) -- launch file explorer

-- Audio control
hl.bind("F1", hl.dsp.exec_cmd("volumecontrol -o m"), { locked = true }) -- toggle audio mute
hl.bind("F2", hl.dsp.exec_cmd("volumecontrol -o d"), { locked = true, repeating = true }) -- decrease volume
hl.bind("F3", hl.dsp.exec_cmd("volumecontrol -o i"), { locked = true, repeating = true }) -- increase volume
hl.bind("XF86AudioMute", hl.dsp.exec_cmd("volumecontrol -o m"), { locked = true }) -- toggle audio mute
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("volumecontrol -i m"), { locked = true }) -- toggle microphone mute
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("volumecontrol -o d"), { locked = true, repeating = true }) -- decrease volume
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("volumecontrol -o i"), { locked = true, repeating = true }) -- increase volume

-- Media control
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true }) -- toggle between media play and pause
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true }) -- toggle between media play and pause
hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true }) -- media next
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true }) -- media previous

-- Brightness control (this should be changed to a bash script later for visual indication)
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd(brightness_up), { locked = true, repeating = true }) -- increase brightness
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(brightness_down), { locked = true, repeating = true }) -- decrease brightness

-- Move between grouped windows
hl.bind(mainMod .. " + CTRL + H", hl.dsp.group.prev())

-- Screenshot/Screencapture
hl.bind(mainMod .. " + P", hl.dsp.exec_cmd("screenshot s")) -- partial screenshot capture
hl.bind(mainMod .. " + CTRL + P", hl.dsp.exec_cmd("screenshot a")) -- partial screenshot capture, then draw on it (satty)
hl.bind(mainMod .. " + ALT + P", hl.dsp.exec_cmd("screenrecord")) -- start/stop recording the focused monitor
hl.bind("Print", hl.dsp.exec_cmd("screenshot p")) -- all monitors screenshot capture

-- Custom keybindings
hl.bind(mainMod .. " + O", hl.dsp.exec_cmd("toggleblur")) -- enable / disable blur
hl.bind(mainMod .. " + ALT + G", hl.dsp.exec_cmd("gamemode")) -- disable hypr effects for gamemode
hl.bind(mainMod .. " + Right", hl.dsp.exec_cmd("swwwallpaper -n")) -- next wallpaper
hl.bind(mainMod .. " + Left", hl.dsp.exec_cmd("swwwallpaper -p")) -- previous wallpaper
hl.bind(mainMod .. " + ALT + Up", hl.dsp.exec_cmd("wbarconfgen n")) -- next waybar mode
hl.bind(mainMod .. " + ALT + Down", hl.dsp.exec_cmd("wbarconfgen p")) -- previous waybar mode
hl.bind(mainMod .. " + SHIFT + R", hl.dsp.exec_cmd("pkill -x rofi || wallbashtoggle -m")) -- launch wallbash mode select menu
hl.bind(mainMod .. " + SHIFT + T", hl.dsp.exec_cmd("pkill -x rofi || themeselect")) -- launch theme select menu
hl.bind(mainMod .. " + SHIFT + A", hl.dsp.exec_cmd("pkill -x rofi || rofiselect")) -- launch select menu
hl.bind(mainMod .. " + SHIFT + Z", hl.dsp.exec_cmd("pkill -x rofi || swwwallselect")) -- launch wallpaper select menu
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd("pkill -x rofi || cliphist c")) -- launch clipboard
hl.bind(mainMod .. " + K", hl.dsp.exec_cmd("keyboardswitch")) -- switch keyboard layout

-- Move/Change window focus
hl.bind(mainMod .. " + H", hl.dsp.focus({ direction = "left" }))
hl.bind(mainMod .. " + L", hl.dsp.focus({ direction = "right" }))
hl.bind(mainMod .. " + J", hl.dsp.focus({ direction = "up" }))
hl.bind(mainMod .. " + K", hl.dsp.focus({ direction = "down" }))
hl.bind("ALT + Tab", hl.dsp.focus({ direction = "down" }))

-- Switch workspaces / move focused window to a workspace (normal + silent)
for i = 1, 10 do
    local key = i % 10 -- 10 maps to key 0
    hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }))
    hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i, follow = false }))
    hl.bind(mainMod .. " + ALT + " .. key, hl.dsp.window.move({ workspace = i, follow = false }))
end

-- Switch workspaces to a relative workspace
hl.bind(mainMod .. " + CTRL + Right", hl.dsp.focus({ workspace = "r+1" }))
hl.bind(mainMod .. " + CTRL + Left", hl.dsp.focus({ workspace = "r-1" }))

-- Move to the first empty workspace
hl.bind(mainMod .. " + CTRL + Down", hl.dsp.focus({ workspace = "empty" }))

-- Resize windows
hl.bind(mainMod .. " + SHIFT + L", hl.dsp.window.resize({ x = 30, y = 0, relative = true }), { repeating = true })
hl.bind(mainMod .. " + SHIFT + H", hl.dsp.window.resize({ x = -30, y = 0, relative = true }), { repeating = true })
hl.bind(mainMod .. " + SHIFT + J", hl.dsp.window.resize({ x = 0, y = -30, relative = true }), { repeating = true })
hl.bind(mainMod .. " + SHIFT + K", hl.dsp.window.resize({ x = 0, y = 30, relative = true }), { repeating = true })

-- Move focused window to a relative workspace
hl.bind(mainMod .. " + CTRL + ALT + Right", hl.dsp.window.move({ workspace = "r+1" }))
hl.bind(mainMod .. " + CTRL + ALT + Left", hl.dsp.window.move({ workspace = "r-1" }))

-- Move focused window around the current workspace
hl.bind(mainMod .. " + SHIFT + CTRL + H", hl.dsp.window.move({ direction = "left" }))
hl.bind(mainMod .. " + SHIFT + CTRL + L", hl.dsp.window.move({ direction = "right" }))
hl.bind(mainMod .. " + SHIFT + CTRL + J", hl.dsp.window.move({ direction = "up" }))
hl.bind(mainMod .. " + SHIFT + CTRL + K", hl.dsp.window.move({ direction = "down" }))

-- Scroll through existing workspaces
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))

-- Move/Resize focused window
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })
hl.bind(mainMod .. " + Z", hl.dsp.window.drag(), { mouse = true })
hl.bind(mainMod .. " + X", hl.dsp.window.resize(), { mouse = true })

-- Activate presentation mode
hl.bind(mainMod .. " + ALT + CTRL + P", hl.dsp.submap("presentation"))

-- Submap: presentation mode
hl.define_submap("presentation", function()
    hl.bind("mouse:273", hl.dsp.exec_cmd("wtype -k right"))
    hl.bind("mouse:272", hl.dsp.exec_cmd("wtype -k left"))
    hl.bind("R", hl.dsp.submap("reset")) -- Exit presentation mode
end)

-- Move/Switch to special workspace (scratchpad)
hl.bind(mainMod .. " + ALT + S", hl.dsp.window.move({ workspace = "special", follow = false }))
hl.bind(mainMod .. " + S", hl.dsp.workspace.toggle_special())

-- to exit a submap manually: hyprctl dispatch hl.dsp.submap("reset")
