# Alpine Desktop Post-Install

just my setup script i made cuz im lazy to configure alpine but setup-desktop is too bloated so..

## What it does
* **Repos & Perms:** Enables `community`, installs `doas` (passwordless for your user), adds you to the right hardware groups, and sets up `polkit` so you don't get spammed with password prompts.
* **Drivers & Services:** Sets up `udev`, firmware, `dbus`, and `elogind` (so rootless Xorg, power management, and `/run/user` actually work).
* **Audio:** Installs PipeWire + WirePlumber and auto-starts them in your user session and `.xinitrc`.
* **Storage:** Adds `udisks2`, `gvfs`, and filesystem tools (`exfat`, `ntfs`, `fat32`) so USB drives automount properly.
* **Display & SSH:** Runs `setup-xorg-base` and strips out `sshd` since this is meant for a local desktop/laptop.
* **Wi-Fi:** Migrates your existing `wpa_supplicant` Wi-Fi credentials over to `NetworkManager` and disables Wi-Fi power saving so your connection doesn't randomly drop.

## Usage
Run it as your normal user (it will auto-escalate via `doas`, `sudo`, or `su`):

```sh
chmod +x setup.sh
./setup.sh
