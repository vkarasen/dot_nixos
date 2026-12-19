# Dendritic aspect: desktop (NixOS class) — Hyprland Wayland compositor.
# The user-facing apps (ghostty, waybar, mako, fuzzel, clipboard/screenshot
# tools) and their config live in the home-manager aspect
# modules/home/desktop.nix.
{config, ...}: {
  flake.modules.nixos.desktop = {pkgs, ...}: {
    imports = [config.flake.modules.nixos.stylix];

    # Hyprland, the dynamic tiling Wayland compositor. Enabling it also wires
    # up xdg-desktop-portal-hyprland (portalPackage default) for screen
    # sharing. SDDM (enabled in modules/nixos/guest.nix) owns login greeter-first
    # (no autologin): vkarasen signs in to Hyprland from the greeter; the
    # profileExtra hook in modules/home/desktop.nix is only a TTY fallback when
    # no display manager runs.
    programs.hyprland.enable = true;

    # OpenGL/Mesa infrastructure Hyprland needs for EGL rendering on the iGPU.
    # VA-API decode drivers are host-specific hardware: the Intel iHD driver
    # for this host lives in modules/hosts/troy.nix, not here — other hosts
    # using nixos.desktop may not be Intel-graphics based.
    hardware.graphics.enable = true;

    # brightnessctl's udev rules grant the `video` (backlight) and `input`
    # (keyboard LEDs) groups write access, so the Fn brightness keys work
    # without root. The user is in both groups (modules/nixos/base.nix).
    services.udev.packages = [pkgs.brightnessctl];

    # blueman — the bluetooth manager GUI + its privileged dbus mechanism.
    # Bluetooth hardware itself is enabled in modules/nixos/base.nix; this
    # wires the desktop pairing UI (blueman-manager/applet) + polkit.
    services.blueman.enable = true;

    # A short press of the power button suspends-then-hibernates instead of a hard power-off.
    # The hibernate delay is the systemd 262 default (2 h — src/sleep/sleep.c
    # DEFAULT_HIBERNATE_DELAY_USEC_NO_BATTERY = 2 * USEC_PER_HOUR); the laptop
    # aspect overrides it to 15 min on laptop hosts (modules/nixos/laptop.nix).
    # The smart wrapper in modules/nixos/sleep.nix reads the same value from
    # /etc/systemd/sleep.conf at runtime.
    services.logind.settings.Login.HandlePowerKey = "suspend-then-hibernate";

    # logind only reads logind.conf at start or when reloaded (it is a
    # Type=notify-reload unit, ReloadSignal=SIGHUP), so etc-activation alone
    # would leave running logind on the old settings until the next boot.
    # Reload it during switch, after `etc` has written /etc/systemd/logind.conf,
    # so services.logind.settings changes apply immediately. Guarded so a
    # switch on a non-booted/foreign system does not fail activation.
    system.activationScripts.reload-logind = {
      text = ''
        # logind reads /etc/systemd/logind.conf only at start or on SIGHUP; reload
        # it so HandlePowerKey / suspend-then-hibernate changes apply without a
        # reboot. Guarded: a dry-run or non-booted switch must not fail.
        ${pkgs.systemd}/bin/systemctl reload systemd-logind || true
      '';
      deps = ["etc"];
    };
  };
}
