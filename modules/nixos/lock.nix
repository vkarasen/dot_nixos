# Dendritic aspect: lock (NixOS class) — lock screen (hyprlock) and idle daemon
# (hypridle). Login / display manager is SDDM (modules/nixos/guest.nix);
# ReGreet/greetd is not used.
#
# Lock policy:
#   - never auto-lock on idle — hypridle's idle listener (suspend on battery)
#     lives in modules/home/laptop.nix; locking happens via before_sleep_cmd
#     right before suspend, not on idle
#   - lock right before suspend/hibernate (before_sleep_cmd = hyprlock), so the
#     machine always wakes to the lock screen (laptop only — a desktop PC never
#     auto-suspends, so it never auto-locks)
#   - manual lock via SUPER+ESC (desktop concern; see modules/home/desktop.nix)
#   - this aspect (hyprlock PAM + login keyring unlock) is a GUI/login concern,
#     kept for every GUI host even though only laptops auto-lock
{...}: {
  flake.modules.nixos.lock = {
    config,
    lib,
    ...
  }: {
    # hyprlock — enables the package and its PAM service (needed to unlock).
    programs.hyprlock.enable = true;

    # programs.hyprlock drags in services.hypridle as a dependency, but hypridle
    # is only meaningful where its config exists: ~/.config/hypr/hypridle.conf
    # is written by the home laptop aspect (modules/home/laptop.nix, selected only
    # on laptop hosts). Unconfigured, it exits, hits the start-limit and leaves a
    # failed unit on every desktop boot. So track the NixOS-side laptop flag:
    # true on laptops (nixos.laptop sets my.laptop.enable, which only laptop
    # hosts import) and false on desktops, which lock manually (see the header).
    services.hypridle.enable = lib.mkForce config.my.laptop.enable;

    # Unlock the user's gnome-keyring with the login password, so nm-applet
    # can read stored wifi PSKs without a separate keyring-unlock prompt.
    # SDDM's PAM stack substacks/includes the `login` service (sddm.nix
    # `security.pam.services.sddm`), so pam_gnome_keyring in `login` runs
    # during SDDM login. modules/nixos/gnome-keyring.nix already sets
    # this via `services.gnome.gnome-keyring.enable` (nixpkgs
    # gnome-keyring.nix:38); kept explicit so the lock aspect does not depend
    # on the gnome-keyring aspect being selected.
    security.pam.services.login.enableGnomeKeyring = true;
  };
}
