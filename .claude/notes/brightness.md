# Monitor brightness (waybar backlight module)

- Desktop has no laptop backlight. Brightness goes over DDC/CI through `ddcci-driver-linux` (sysfs `ddcciN`, N = i2c bus). Monitors sit on NVIDIA i2c adapters (`i2c-1..4`, name `NVIDIA i2c adapter N at 1:00.0`).
- Use `aur/ddcci-driver-linux-dkms-git`. Both CachyOS repo packages (0.4.5, -git r6) fail DKMS on kernel 7.x (`I2C_CLASS_SPD`, `strncpy`); the AUR -git ships `ddcci-kernel-compat.patch`.
- ddcci cannot auto-probe on kernel 6.8+. `system/99-ddcci.rules` writes `ddcci 0x37` to every NVIDIA adapter's `new_device`. Must be a copy in `/etc/udev/rules.d`, not a symlink: `/home` mounts after udevd starts.
- `brightnessctl -d 'ddcci*'` changes only the first match.
- Waybar `custom/brightness` (`brightness.sh`) is per monitor; Hyprland XF86MonBrightness keys call the same script. Waybar 0.16 sets `WAYBAR_OUTPUT_NAME` only for `exec`, not for `on-scroll-*`, so scroll uses Hyprland's focused monitor. Connector to bus map comes from `ddcutil detect`, cached in `$XDG_RUNTIME_DIR`.
- ASUS VN247 (DP-1, i2c-2) has flaky DDC: `DDCRC_READ_ALL_ZERO`, ddcci probe `-19`, ddcutil needs ~10 tries. Untried fix: nvidia `NVreg_RegistryDwords=RMUseSwI2c=0x01;RMI2cSpeed=100` (Arch wiki Backlight).
- Main kernel `linux-cachyos` is clang-built: manual out-of-tree `make` needs `LLVM=1` (DKMS handles it). LTS is gcc.
