#!/bin/bash
set -euo pipefail

DOTFILES="$(cd "$(dirname "$0")" && pwd)"
MARKER=".--link-here--"
BACKUP_DIR="$HOME/old_config"

USE_SUDO=""
DID_BACKUP=false

# Several configs/scripts (hyprlock.conf, swwwallpaper, getchange) hardcode
# ~/.dotfiles as the repo location, so keep that path pointing here regardless
# of where the repo was actually cloned.
if [ "$DOTFILES" != "$HOME/.dotfiles" ]; then
    ln -sfn "$DOTFILES" "$HOME/.dotfiles"
fi

run() {
    if ! "$@" 2>/dev/null; then
        if [ -z "$USE_SUDO" ]; then
            echo "  retrying with sudo..."
            USE_SUDO=sudo
        fi
        $USE_SUDO "$@"
    fi
}

backup_item() {
    local dest="$1"
    local backup_path="$BACKUP_DIR$dest"

    run mkdir -p "$(dirname "$backup_path")"
    run rm -rf "$backup_path"
    run cp -a "$dest" "$backup_path"
    run rm -rf "$dest"
    echo "  backup: $dest -> $backup_path"
    DID_BACKUP=true
}

link_item() {
    local src="$1"
    local dest="$2"

    if [ -L "$dest" ]; then
        local current
        current="$(readlink "$dest")"
        if [ "$current" = "$src" ]; then
            echo "  ok: $dest"
            return
        fi
        # Existing symlink pointing elsewhere, update it
        echo "  update: $dest -> $src"
        run ln -sfn "$src" "$dest"
    elif [ -e "$dest" ]; then
        # Real file/dir exists, back it up first
        backup_item "$dest"
        run mkdir -p "$(dirname "$dest")"
        run ln -sn "$src" "$dest"
        echo "  link: $dest -> $src"
    else
        echo "  link: $dest -> $src"
        run mkdir -p "$(dirname "$dest")"
        run ln -sn "$src" "$dest"
    fi
}

process_dir() {
    local src_dir="$1"
    local dest_dir="$2"

    if [ -f "$src_dir/$MARKER" ]; then
        # Marker found: symlink all siblings (files and dirs) in this directory
        for item in "$src_dir"/*; do
            [ -e "$item" ] || continue
            local name
            name="$(basename "$item")"
            link_item "$item" "$dest_dir/$name"
        done
        # Also handle hidden files (excluding . .. and the marker itself)
        for item in "$src_dir"/.*; do
            [ -e "$item" ] || continue
            local name
            name="$(basename "$item")"
            [ "$name" = "." ] || [ "$name" = ".." ] || [ "$name" = "$MARKER" ] && continue
            link_item "$item" "$dest_dir/$name"
        done
        return
    fi

    # No marker: process each item individually
    for item in "$src_dir"/* "$src_dir"/.*; do
        [ -e "$item" ] || continue
        local name
        name="$(basename "$item")"
        [ "$name" = "." ] || [ "$name" = ".." ] && continue

        if [ -f "$item" ]; then
            link_item "$item" "$dest_dir/$name"
        elif [ -d "$item" ]; then
            process_dir "$item" "$dest_dir/$name"
        fi
    done
}

# Process home/ -> ~/
if [ -d "$DOTFILES/home" ]; then
    echo "Installing home configs..."
    process_dir "$DOTFILES/home" "$HOME"
fi

# Process root/ -> /
if [ -d "$DOTFILES/root" ]; then
    echo "Installing root configs..."
    USE_SUDO=""
    process_dir "$DOTFILES/root" ""
fi

if $DID_BACKUP; then
    echo -e "\033[33mOld configs backed up in $BACKUP_DIR\033[0m"
fi

echo "Setting default shell to zsh..."
ZSH_PATH="$(command -v zsh)"
if [ -z "$ZSH_PATH" ]; then
    echo -e "\033[31mzsh is not installed.\033[0m"
elif [ "$SHELL" != "$ZSH_PATH" ]; then
    if chsh -s "$ZSH_PATH"; then
        echo "Shell changed successfully. Please log out and log back in to start using zsh."
    else
        echo -e "\033[31mFailed to change shell. Please run 'chsh -s $ZSH_PATH' manually.\033[0m"
    fi
else
    echo "Default shell is already zsh."
fi

echo "Setting up locale..."
if [ -f /etc/locale.gen ] && grep -q "^#en_US.UTF-8 UTF-8" /etc/locale.gen; then
    sudo sed -i 's/^#en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen
    sudo locale-gen
elif [ -f /etc/locale.gen ] && ! grep -q "^en_US.UTF-8 UTF-8" /etc/locale.gen; then
    echo "en_US.UTF-8 UTF-8" | sudo tee -a /etc/locale.gen >/dev/null
    sudo locale-gen
else
    echo "  en_US.UTF-8 already generated."
fi

echo "Installing deps..."
if [ -f "$DOTFILES/deps" ]; then
    mapfile -t packages < "$DOTFILES/deps"
    if [ ${#packages[@]} -gt 0 ]; then
        echo "  packages: ${packages[*]}"
        sudo pacman -S --needed --noconfirm "${packages[@]}"
    fi
else
    echo "  no deps file found, skipping."
fi

# Screen recorder used by the SUPER+ALT+P toggle (home/.local/share/bin/screenrecord)
echo "Building screenrec..."
cargo install --path "$DOTFILES/screenrec" || echo -e "\033[31mCould not build screenrec (needs a Rust toolchain).\033[0m"

# Mic noise filter (home/.config/pipewire/filter-chain.conf.d); needs the plugins from deps
echo "Enabling mic noise filter..."
systemctl --user enable --now filter-chain.service || echo -e "\033[31mCould not enable filter-chain.service.\033[0m"

# Monitor brightness over DDC/CI (waybar backlight). The repo's ddcci package does not build on
# kernel 7.x; the AUR one carries the fix. The udev rule is copied, not linked: /home mounts after udev starts.
echo "Setting up monitor brightness (ddcci)..."
paru -S --needed --noconfirm aur/ddcci-driver-linux-dkms-git || echo -e "\033[31mCould not install ddcci-driver-linux-dkms-git.\033[0m"
sudo install -m644 "$DOTFILES/system/99-ddcci.rules" /etc/udev/rules.d/

# Allow sddm to traverse home dir so it can read theme files symlinked from dotfiles
if id sddm &>/dev/null; then
    echo "Granting sddm traverse access to $HOME..."
    sudo setfacl -m u:sddm:x "$HOME"
fi

# Switch to sddm as the display manager (these dotfiles theme sddm specifically)
if command -v sddm &>/dev/null; then
    CURRENT_DM_UNIT="$(basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null)" 2>/dev/null || true)"
    if [ "$CURRENT_DM_UNIT" != "sddm.service" ]; then
        echo "Switching display manager to sddm..."
        if [ -n "$CURRENT_DM_UNIT" ]; then
            sudo systemctl disable --now "$CURRENT_DM_UNIT"
        fi
        sudo systemctl enable --now sddm.service
    else
        echo "sddm is already the active display manager."
    fi
fi

echo "Done."
