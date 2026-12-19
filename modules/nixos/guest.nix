# Dendritic aspect: guest desktop (NixOS class).
#
# Importing this aspect (listing `nixos.guest` in a host's `modules`) is the
# single per-host switch for guest access. SDDM is greeter-first — no
# autologin — so the greeter is shown at boot and the user chooses vkarasen,
# guest, or any other account at the session chooser.
#
# Guest access layer: the unprivileged `guest` user (no home-manager; stock DE
# defaults), the guest DE session (Cinnamon), the guest sops secret, and the
# guest polkit rules.
{...}: {
  flake.modules.nixos.guest = {
    config,
    pkgs,
    ...
  }: let
    # SDDM 0.21 has no per-user session memory: it only remembers one global
    # `[Last]` session in /var/lib/sddm/state.conf. So instead of a per-user
    # default, we ship a thin "Default" session that dispatches by username
    # at exec time — `guest` gets Cinnamon (Wayland), everyone else gets
    # Hyprland. SDDM preselects it for every login; a user can still pick
    # Hyprland/Cinnamon explicitly at the greeter. Absolute store paths are
    # interpolated from pkgs so the dispatcher does not depend on PATH.
    defaultSessionDispatch = pkgs.writeShellScriptBin "default-session-dispatch" ''
      set -eu
      if [ "$(id -un)" = "guest" ]; then
        exec ${pkgs.cinnamon-common}/bin/cinnamon-session-cinnamon --wayland
      else
        exec ${pkgs.hyprland}/bin/start-hyprland
      fi
    '';
    # Wayland session package for `services.displayManager.sessionPackages`
    # (option: nixos/modules/services/display-managers/default.nix). The
    # display-manager module links each package's share/wayland-sessions/*
    # into the session dir and requires `providedSessions` to list them.
    defaultSessionPackage =
      (pkgs.runCommand "default-session" {} ''
        mkdir -p $out/share/wayland-sessions
        cat > $out/share/wayland-sessions/default.desktop <<EOF
        [Desktop Entry]
        Name=Default
        Comment=Dispatches to Cinnamon (Wayland) for guest, Hyprland otherwise
        Exec=${defaultSessionDispatch}/bin/default-session-dispatch
        Type=Application
        EOF
      '')
      // {
        providedSessions = ["default"];
      };
  in {
    # Login / display-manager layer.
    # SDDM greeter-first: no autologin. The preselected session is the
    # user-dispatching `default` session (guest -> Cinnamon Wayland,
    # everyone else -> Hyprland); users can still override at the chooser.
    services.displayManager.sddm.enable = true;
    services.displayManager.sddm.wayland.enable = true;
    services.displayManager.sddm.wayland.compositor = "kwin";
    services.displayManager.sessionPackages = [defaultSessionPackage];
    services.displayManager.defaultSession = "default";

    # KWin's Wayland greeter needs an explicit cursor theme AND size.
    # SDDM sets XCURSOR_THEME="" under Wayland when [Theme] CursorTheme
    # is unset (nixpkgs only emits CursorTheme/CursorSize when
    # sddm.theme = "breeze", which we do not use). KWin's
    # Cursor::loadThemeSettings() then ignores env and asks for the
    # nonexistent "default" theme; its breeze_cursors fallback is not
    # found either because PAM's /etc/pam/environment sets XCURSOR_PATH
    # to the NixOS profile paths, which contain no cursor theme. Result:
    # kwin_core: "Unable to load any cursor theme" -> invisible cursor.
    # Point SDDM at breeze_cursors (KWin's own fallback, already in
    # KWin's closure) and add breeze to the system profile so it is on
    # XCURSOR_PATH regardless of which layers are enabled.
    services.displayManager.sddm.settings.Theme = {
      CursorTheme = "breeze_cursors";
      CursorSize = 24;
    };
    environment.systemPackages = [pkgs.kdePackages.breeze];

    # Guest access layer.
    # Session offered at the SDDM session chooser for the guest: Cinnamon
    # only (ships its own file manager/apps; the guest also gets firefox +
    # vlc packages). SDDM's own Wayland greeter (kwin_wayland/breeze) is a
    # separate sddm dependency, not part of plasma6, so dropping plasma6
    # does not affect it.
    services.desktopManager.cinnamon.enable = true;

    # Unprivileged guest account. Deliberately NOT in `wheel` (no sudo).
    # Hashed password comes from sops (secrets.yaml), like vkarasen.
    users.users.guest = {
      isNormalUser = true;
      createHome = true;
      description = "Guest";
      # Deliberately no `input` or `video`: those groups grant raw evdev
      # access (keylogging) and DRM/backlight access (screen-read); the
      # Cinnamon Wayland guest session gets input + DRM via logind uaccess
      # instead, so it does not need them.
      extraGroups = ["networkmanager" "audio"];
      hashedPasswordFile = config.sops.secrets.guest-password.path;
      packages = [pkgs.firefox pkgs.vlc];
    };

    # Declare the guest password hash secret in this aspect (same sops file
    # as the other secrets). neededForUsers makes sops decrypt it before
    # login.
    sops.secrets.guest-password.neededForUsers = true;

    # Polkit rules for the guest: NetworkManager and blueman (prefixes),
    # plus udisks2 REMOVABLE-media mount/eject only. Deliberately NOT
    # org.freedesktop.udisks2.filesystem-mount-system (system/internal
    # disks). Note: nixpkgs blueman 2.4.6 is built with POLKIT=False, so no
    # org.blueman.* policy ships; the prefix clause is harmless/defensive.
    security.polkit.extraConfig = ''
      polkit.addRule(function(action, subject) {
        if (subject.user == "guest") {
          if (action.id.indexOf("org.freedesktop.NetworkManager.") === 0 ||
              action.id.indexOf("org.blueman.") === 0 ||
              action.id == "org.freedesktop.udisks2.filesystem-mount" ||
              action.id == "org.freedesktop.udisks2.filesystem-mount-other-seat" ||
              action.id == "org.freedesktop.udisks2.eject-media") {
            return polkit.Result.YES;
          }
        }
      });
    '';
  };
}
