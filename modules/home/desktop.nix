# Dendritic aspect: desktop (home-manager class) — Hyprland config + the
# Wayland desktop apps (ghostty, waybar, mako, fuzzel, vesktop) +
# clipboard/screenshot tools. The compositor itself is enabled in
# modules/nixos/desktop.nix. This aspect also bundles the stylix, vesktop and
# udiskie home aspects via `imports` below, so desktop brings all three.
{
  config,
  inputs,
  ...
}: let
  stylixAspect = config.flake.modules.homeManager.stylix;
  tridactylAspect = config.flake.modules.homeManager.tridactyl;
  neovideAspect = config.flake.modules.homeManager.neovide;
  vesktopAspect = config.flake.modules.homeManager.vesktop;
  udiskieAspect = config.flake.modules.homeManager.udiskie;
in {
  flake.modules.homeManager.desktop = let
    hyprmoncfg = config.flake.modules.homeManager.hyprmoncfg;
    nixdatifier = inputs.nixdatifier;
  in
    {
      pkgs,
      lib,
      config,
      ...
    }: let
      privateWs = config.my.privateWorkspace;
      privateWsJq =
        lib.optionalString privateWs.enable
        ''select(.workspace.name != "${privateWs.name}") | '';

      # ghostty bundles share/terminfo/g/ghostty, which ncurses 6.6 also ships;
      # both land in the shared home-manager buildEnv and collide. Drop ghostty's
      # duplicate g/ghostty entry and keep x/xterm-ghostty, which ncurses lacks.
      ghostty = pkgs.ghostty.overrideAttrs (old: {
        postFixup =
          old.postFixup
          + ''
            rm -f $out/share/terminfo/g/ghostty
          '';
      });

      # Grouped, searchable keybinding cheatsheet (shown in fuzzel). Reads the
      # live binds (so it can't drift), decodes the modmask, groups by the
      # "Area: …" prefix in each bind's description, and pipes it into fuzzel.
      hypr-cheatsheet = pkgs.writeShellScriptBin "hypr-cheatsheet" ''
        # Hand-curated keybinding cheatsheet, grouped into areas. Keep in sync
        # with the binds in this file (modules/home/desktop.nix).
        printf '%s\n' \
          'Launch: Terminal — SUPER+Return' \
          'Launch: App launcher — SUPER+Space' \
          'Window: Close window — SUPER+Q' \
          'Window: Toggle floating — SUPER+V' \
          'Window: Toggle fullscreen — SUPER+F' \
          'Window: Move window (drag) — SUPER+Left click' \
          'Window: Resize window (drag) — SUPER+Right click' \
          'Window: Focus window/column (vim) — SUPER+h/j/k/l' \
          'Window: Move window / swap column (vim) — SUPER+Shift+h/j/k/l' \
          'Window: Swap window — SUPER+Ctrl+h/j/k/l' \
          'Window: Promote window to master column (scrolling) — SUPER+Shift+P' \
          'Window: Resize column by one width (scrolling) — SUPER+minus / SUPER+equal' \
          'Window: Fit and expand focused column (scrolling) — SUPER+Shift+F' \
          'Window: Move column left / right (scrolling) — SUPER+Ctrl+Shift+h / SUPER+Ctrl+Shift+l' \
          'Window: Window picker (fuzzy) — SUPER+O' \
          'Window: Window switcher (alt-tab) — SUPER+Tab' \
          'Workspace: Go to workspace 1 — SUPER+1' \
          'Workspace: Go to workspace 2 — SUPER+2' \
          'Workspace: Go to workspace 3 — SUPER+3' \
          'Workspace: Go to workspace 4 — SUPER+4' \
          'Workspace: Go to workspace 5 — SUPER+5' \
          'Workspace: Previous / next workspace (skips private) — SUPER+CTRL+Left / Right' \
          'Workspace: Last workspace (skips private) — SUPER+A' \
          'Workspace: Private workspace — SUPER+${privateWs.key}' \
          'Workspace: Send window to private workspace — SUPER+Shift+${privateWs.key}' \
          'Scratch: Toggle scratchpad (terminal if empty) — SUPER+S' \
          'Scratch: Send window to scratchpad — SUPER+Shift+S' \
          'Gesture: 3-finger horizontal swipe switches workspace' \
          'Gesture: Bump leftmost/rightmost screen edge to switch workspace' \
          'Workspace: Send window to workspace — SUPER+Shift+1..5' \
          'Workspace: Workspace 1 is dwindle, the others scroll (hybrid layout)' \
          'Monitor: Focus monitor left/right — SUPER+Alt+h/l' \
          'Monitor: Move workspace to monitor — SUPER+Alt+Shift+h/l' \
          'Media: Mute audio — Mute key' \
          'Media: Volume down — Volume down key' \
          'Media: Volume up — Volume up key' \
          'Media: Mute microphone — Mic mute key' \
          'Media: Brightness down — Brightness down key' \
          'Media: Brightness up — Brightness up key' \
          'Keyboard: Cycle layout (US intl / RU phonetic) — SUPER+Shift+Space' \
          'Screenshot: Region — PrtSc' \
          'Screenshot: Fullscreen — Shift+PrtSc' \
          'Screenshot: Active window — Alt+PrtSc' \
          'System: Lock screen — SUPER+ESC' \
          'System: Power menu — SUPER+P' \
          'System: Exit Hyprland — SUPER+M' \
          'Help: Show keybindings — SUPER+/' \
        | fuzzel --dmenu --prompt 'Keys ' --width 70 --lines 40
      '';

      # Power menu (SUPER+P): a fuzzel picker over the eight session actions.
      # Log out exits Hyprland and returns to the SDDM greeter. Switch user locks
      # this session first, waits for Hyprland to confirm the session lock is
      # held, then asks SDDM for a greeter on a new VT via its D-Bus
      # SwitchToGreeter method; the Hyprland session keeps running (vkarasen has
      # linger = true).
      # systemctl is called by absolute path (as in modules/home/laptop.nix) so
      # the script never depends on the ambient PATH; fuzzel/hyprlock are picked
      # up from it the same way hypr-cheatsheet does.
      power-menu = pkgs.writeShellScriptBin "power-menu" ''
        choice="$(
          printf '%s\n' \
            'Lock' \
            'Log out' \
            'Switch user' \
            'Suspend' \
            'Suspend then hibernate' \
            'Hibernate' \
            'Reboot' \
            'Power off' \
            | fuzzel --dmenu --prompt 'Power ' --width 40 --lines 8 || true
        )"
        case "$choice" in
          'Lock') hyprlock ;;
          'Log out') hyprctl dispatch "hl.dsp.exit()" ;;
          'Switch user')
            # Lock this session and wait until the lock is actually held before
            # switching away. `hyprctl locked` is Hyprland's authoritative
            # ext-session-lock state (IPC command in src/ipc/s1/Commands.cpp,
            # getIsLocked -> SessionLockManager::isSessionLocked(); it flips to
            # true when hyprlock's session-lock object is created, at which point
            # Hyprland has already cleared focus/input grabs and blocked session
            # keybinds). Poll it with a bounded 2s timeout instead of a fixed
            # sleep; if the lock never lands, abort rather than switch, so the
            # session is never reachable unlocked via Ctrl+Alt+F<n>.
            hyprlock --grace 0 &
            locked=0
            i=0
            while [ "$i" -lt 40 ]; do
              if [ "$(hyprctl locked 2>/dev/null)" = "true" ]; then
                locked=1
                break
              fi
              sleep 0.05
              i=$((i + 1))
            done
            if [ "$locked" -ne 1 ]; then
              echo "power-menu: hyprlock did not take the session lock; aborting switch" >&2
              exit 1
            fi
            /run/current-system/sw/bin/busctl call org.freedesktop.DisplayManager /org/freedesktop/DisplayManager/Seat0 org.freedesktop.DisplayManager.Seat SwitchToGreeter
            ;;
          'Suspend') /run/current-system/sw/bin/systemctl suspend ;;
          'Suspend then hibernate') /run/current-system/sw/bin/systemctl suspend-then-hibernate ;;
          'Hibernate') /run/current-system/sw/bin/systemctl hibernate ;;
          'Reboot') /run/current-system/sw/bin/systemctl reboot ;;
          'Power off') /run/current-system/sw/bin/systemctl poweroff ;;
        esac
      '';

      # Screenshot helper: captures the fullscreen or the active window,
      # saves a timestamped PNG to ~/Pictures/screenshots, and copies it to the
      # clipboard. Every tool it calls is pinned via runtimeInputs, so the
      # script is self-contained regardless of the ambient PATH.
      screenshot = pkgs.writeShellApplication {
        name = "screenshot";
        runtimeInputs = with pkgs; [
          grim # capture
          jq # parse `hyprctl -j activewindow`
          hyprland # hyprctl
          wl-clipboard # wl-copy
          libnotify # notify-send
          coreutils # date, mkdir
        ];
        text = ''
          dir="$HOME/Pictures/screenshots"
          mkdir -p "$dir"
          out="$dir/$(date +%Y%m%d-%H%M%S).png"
          case "''${1:-}" in
            screen) grim "$out" ;;
            window) grim -g "$(hyprctl -j activewindow | jq -r '"\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"')" "$out" ;;
            *) echo "usage: screenshot {screen|window}" >&2; exit 1 ;;
          esac
          wl-copy --type image/png < "$out"
          notify-send -a screenshot -i "$out" "Screenshot" "Copied to clipboard"
        '';
      };

      # Waybar sound-routing widget: emits one JSON line describing the current
      # default audio sink (headphone glyph for bluetooth, speaker glyph
      # otherwise). Backed by `wpctl` (pactl is not installed on this host, and
      # wpctl has no `get-default` subcommand, so the default is read from the
      # `*`-marked sink line in `wpctl status`). Consumed by the
      # custom/audio-sink module below.
      audio-sink-status = pkgs.writeShellApplication {
        name = "audio-sink-status";
        runtimeInputs = with pkgs; [
          wireplumber # wpctl
          gnused # sed
          gnugrep # grep
          coreutils # head
        ];
        text = ''
          default_line="$(wpctl status | sed -n '/^Audio/,/^Video/p' | sed -n '/Sinks:/,/Sources:/p' | grep '\*' | head -n1)"
          sink_id="$(printf '%s\n' "$default_line" | sed -nE 's/^[^0-9]*([0-9]+)\..*/\1/p')"
          desc="$(printf '%s\n' "$default_line" | sed -nE 's/^[^0-9]*[0-9]+\. //; s/ \[vol:.*$//; s/[[:space:]]*$//p')"
          api="$(wpctl inspect "$sink_id" 2>/dev/null | sed -n 's/^ *device.api = "\(.*\)"/\1/p' | head -n1)"
          if [ "$api" = "bluez5" ]; then
            glyph=$'\uF025' class="bt" label="$desc"
          else
            glyph=$'\uF028' class="speaker"
            case "$desc" in
              *Speaker*) label="Speaker" ;;
              *HDMI*|*DisplayPort*)
                label="$(printf '%s\n' "$desc" | sed -nE 's/.*[^0-9]([0-9]+) Output$/HDMI \1/p')"
                [ -z "$label" ] && label="$desc"
                ;;
              *) label="$desc" ;;
            esac
          fi
          printf '{"text":"%s","tooltip":"Output: %s","class":"%s"}\n' "$glyph" "$label" "$class"
        '';
      };

      # Click handler for the sound-routing widget: list every sink's description
      # in a fuzzel menu (the current default marked with a leading `*`) and, on
      # selection, set that sink as the default. wpctl cannot move an individual
      # stream (no move-sink-input), so currently-playing audio follows via
      # WirePlumber's follow-default policy when the default changes.
      audio-sink-select = pkgs.writeShellApplication {
        name = "audio-sink-select";
        runtimeInputs = with pkgs; [
          wireplumber # wpctl
          gnused # sed
          gnugrep # grep
          coreutils # head
          gawk # awk
          fuzzel # the dmenu picker
        ];
        text = ''
          default_id="$(wpctl status | sed -n '/^Audio/,/^Video/p' | sed -n '/Sinks:/,/Sources:/p' \
            | grep '\*' | sed -nE 's/^[^0-9]*([0-9]+)\..*/\1/p' | head -n1)"
          sinks="$(wpctl status | sed -n '/^Audio/,/^Video/p' | sed -n '/Sinks:/,/Sources:/p' \
            | while IFS= read -r line; do
                id="$(printf '%s\n' "$line" | sed -nE 's/^[^0-9]*([0-9]+)\..*/\1/p')"
                [ -z "$id" ] && continue
                desc="$(printf '%s\n' "$line" | sed -nE 's/^[^0-9]*[0-9]+\. //; s/ \[vol:.*$//; s/[[:space:]]*$//p')"
                case "$desc" in
                  *Speaker*) label="Speaker" ;;
                  *HDMI*|*DisplayPort*)
                    label="$(printf '%s\n' "$desc" | sed -nE 's/.*[^0-9]([0-9]+) Output$/HDMI \1/p')"
                    [ -z "$label" ] && label="$desc"
                    ;;
                  *) label="$desc" ;;
                esac
                printf '%s|%s\n' "$id" "$label"
              done)"
          choice="$(printf '%s\n' "$sinks" | while IFS='|' read -r id label; do
            if [ "$id" = "$default_id" ]; then printf '* %s\n' "$label"; else printf '  %s\n' "$label"; fi
          done | fuzzel --dmenu --prompt 'Output: ' --width 40 --lines 6 || true)"
          [ -z "$choice" ] && exit 0
          chosen_label="$(printf '%s\n' "$choice" | sed -E 's/^\*//; s/^[[:space:]]+//')"
          chosen_id="$(printf '%s\n' "$sinks" | awk -F'|' -v d="$chosen_label" '$2==d {print $1; exit}')"
          [ -n "$chosen_id" ] && wpctl set-default "$chosen_id"
        '';
      };

      # Fuzzy window picker: list every Hyprland client as "class — title" and
      # focus the selected one via the 0.56 `hl.dsp.focus` dispatch (the legacy
      # `focuswindow` dispatcher no longer exists in 0.56+). The raw window
      # address is kept out of the menu; the parallel `addrs` array carries it.
      # Bound to SUPER+o in `extraConfig` below (SUPER+/ is already the
      # keybinding cheatsheet).
      hypr-window-picker = pkgs.writeShellApplication {
        name = "hypr-window-picker";
        runtimeInputs = with pkgs; [
          hyprland # hyprctl clients / dispatch
          jq # parse the -j client list
          fuzzel # the dmenu picker
          coreutils # printf
        ];
        text = ''
          clients="$(hyprctl clients -j)"
          mapfile -t addrs < <(jq -r '.[] | ${privateWsJq}.address' <<< "$clients")
          mapfile -t disp  < <(jq -r '.[] | ${privateWsJq}((.class // "") + " — " + (.title // ""))' <<< "$clients")

          if [ "''${#disp[@]}" -eq 0 ]; then exit 0; fi

          sel="$(printf '%s\n' "''${disp[@]}" | fuzzel --dmenu --prompt 'window: ')" || exit 0
          [ -n "$sel" ] || exit 0

          idx=-1
          for i in "''${!disp[@]}"; do
            if [ "''${disp[$i]}" = "$sel" ]; then idx="$i"; break; fi
          done
          [ "$idx" -ge 0 ] || exit 0

          hyprctl dispatch "hl.dsp.focus({ window = \"address:''${addrs[$idx]}\" })"
        '';
      };
    in {
      imports = [
        stylixAspect
        # vesktopAspect
        udiskieAspect
        hyprmoncfg
        tridactylAspect
        neovideAspect
      ];

      # Importing this aspect IS the GUI statement: derive the flag that
      # consumers (e.g. the pi GUI-vs-TUI context) read. NOTE: an aspect that
      # defines a my.* option must never be consumed by a standalone wrapped
      # package (repo AGENTS.md pitfall #6) — this one isn't.
      config = {
        my.gui.enable = true;
        home.packages = with pkgs; [
          grim # screenshots
          brightnessctl # screen/keyboard backlight for the Fn keys
          hypr-cheatsheet # SUPER+/ keybinding cheatsheet
          power-menu # SUPER+P session menu (lock / suspend / reboot / power off)
          screenshot # Shift+PrtSc = fullscreen, Alt+PrtSc = window (region is Flameshot)
          flameshot # PrtSc = interactive region (drag + adjust + Enter)
          networkmanagerapplet # nm-applet: tray wifi applet for connecting to new networks
          audio-sink-status # waybar sound-routing widget status emitter
          audio-sink-select # click handler: fuzzel menu to switch the default output
          hypr-window-picker # fuzzy window switcher (fuzzel over `hyprctl clients`)
          mission-center # CPU/GPU/fan/system monitoring dashboard (GUI)
          nixdatifier.packages.${pkgs.stdenv.hostPlatform.system}.nixdatifier # NixOS generation tracker (Qt6)
        ];

        # Power menu entry so it is also reachable from the fuzzel launcher.
        xdg.desktopEntries.power-menu = {
          name = "Power Menu";
          exec = "power-menu";
          terminal = false;
        };

        # Flameshot's tray icon is disabled declaratively, so it applies on any
        # host and survives a wipe. force = true lets activation overwrite any
        # copy flameshot's config dialog writes at runtime (the tradeoff: GUI-set
        # flameshot prefs revert on the next switch — declare them here if wanted).
        home.file.".config/flameshot/flameshot.ini" = {
          text = ''
            [General]
            disabledTrayIcon=true
          '';
          force = true;
        };

        # nixdatifier writes standalone.json on settings save (atomic rename-over),
        # so force = true lets activation overwrite any copy the app writes at
        # runtime (tradeoff: GUI-set settings revert on next switch — declare
        # them here instead). flakePath must point at the live checkout or the
        # app's flake-backed features silently no-op (its autodetect paths don't
        # exist on this host).
        xdg.configFile."nixdatifier/standalone.json" = {
          force = true;
          text = builtins.toJSON {
            flakePath = builtins.toString config.my.configCheckoutPath;
            maxGenerations = 20;
          };
        };

        # Stylix owns the per-user DE chrome; its targets for these apps live in
        # modules/home/stylix.nix, which THIS aspect imports (bundled above), so
        # importing desktop is what brings the Stylix home module to a host. That
        # aspect is gated on my.gui.enable, so the standalone TUI-only config
        # (which never imports desktop) stays Stylix-free. The terminal/CLI layer
        # (ghostty, bat, nvim, …) is left to catppuccin-nix.

        # Lock screen structure (Stylix's hyprlock target supplies the
        # background image + input-field colours).
        programs.hyprlock = {
          enable = true;
          settings = {
            general = {
              # Required so the switch-user button's `onclick` fires: with
              # hide_cursor = true hyprlock never reports hover, so the click
              # handler returns immediately and does nothing.
              hide_cursor = false;
              # No grace period: `grace` is a no-password unlock window, which
              # would overlap the switch-user VT change and leave the session
              # unlockable without a password. Require the password immediately
              # (hyprlock's CLI default is 0 too).
              grace = 0;
            };
            input-field = {
              monitor = "";
              size = "250, 50";
              outline_thickness = 2;
              dots_size = 0.2;
              dots_spacing = 0.15;
              dots_center = true;
              placeholder_text = "Password";
              position = "0, -40";
              halign = "center";
              valign = "center";
            };
            label = [
              {
                monitor = "";
                text = "cmd[update:1000] echo $(date +%H:%M)";
                font_size = 64;
                position = "0, 60";
                halign = "center";
                valign = "center";
              }
              {
                monitor = "";
                text = "Switch user";
                font_size = 20;
                position = "0, -100";
                halign = "center";
                valign = "center";
                onclick = "/run/current-system/sw/bin/busctl call org.freedesktop.DisplayManager /org/freedesktop/DisplayManager/Seat0 org.freedesktop.DisplayManager.Seat SwitchToGreeter";
              }
            ];
          };
        };

        # Auto-start Hyprland on the first TTY login only when no display
        # manager / graphical session is already active (SDDM is greeter-first
        # with no autologin, so the user logs in from the greeter and SDDM
        # launches the chosen session itself; starting Hyprland again here
        # would double-launch). `start-hyprland` is the NixOS module wrapper
        # that sets up the Wayland environment. On SDDM hosts (troy) quitting
        # Hyprland returns to the SDDM greeter, which requires logging in again
        # (no automatic login); the `XDG_VTNR=1` branch is effectively dead on
        # troy under SDDM and is only an intended fallback for non-DM hosts.
        programs.bash.profileExtra = ''
          if [ -z "''${WAYLAND_DISPLAY:-}" ] \
            && [ -z "''${XDG_SESSION_TYPE:-}" ] \
            && [ -z "''${XDG_CURRENT_DESKTOP:-}" ] \
            && [ "''${XDG_VTNR:-}" = "1" ] \
            && ! systemctl is-active --quiet display-manager.service 2>/dev/null; then
            exec start-hyprland
          fi
        '';

        programs = {
          ghostty = {
            enable = true;
            package = ghostty;
            settings = {
              theme = "catppuccin-mocha"; # built-in theme
              font-family = "NotoMono Nerd Font Mono";
              font-size = 10;
              window-padding-x = 8;
              window-padding-y = 4;
              cursor-style = "bar";
              gtk-titlebar = false; # minimal: no window chrome
              confirm-close-surface = false;
            };
          };

          fuzzel = {
            enable = true;
            settings = {
              main = {
                terminal = "${ghostty}/bin/ghostty";
                layer = "overlay";
                width = 50;
                lines = 12;
                prompt = "❯ ";
                # Colours + font are injected by Stylix's fuzzel target.
              };
            };
          };

          waybar = {
            enable = true;
            # Run waybar as a systemd user service (Restart=on-failure) instead
            # of a bare exec_cmd from the Hyprland start hook, so the battery
            # module crash (upstream #4901: uncaught exception in
            # refreshBatteries when UCSI/Thunderbolt power_supply devices are
            # removed) self-heals instead of taking the bar down until logout.
            systemd.enable = true;
            settings = {
              mainBar = {
                layer = "top";
                position = "top";
                height = 32;
                spacing = 4;
                modules-left = ["hyprland/workspaces"];
                modules-center = ["clock"];
                # `battery` is laptop-only: in modules-right only when
                # my.laptop.enable is true (set by modules/home/laptop.nix).
                modules-right =
                  ["hyprland/language" "network" "tray" "bluetooth" "pulseaudio" "custom/audio-sink"]
                  ++ lib.optional config.my.laptop.enable "custom/battery-exception"
                  ++ lib.optional config.my.laptop.enable "custom/suspend-exception"
                  ++ lib.optional config.my.laptop.enable "custom/power-profile"
                  ++ lib.optional config.my.laptop.enable "battery";

                "hyprland/workspaces" = {
                  format = "{name}";
                  on-click = "activate";
                  ignore-workspaces = lib.optional privateWs.enable privateWs.name; # hide the private workspace from the bar
                };

                clock = {
                  format = "{:%a %d %b  %H:%M}";
                  tooltip-format = "{:%Y-%m-%d %H:%M:%S}";
                };

                network = {
                  format-wifi = " {essid}";
                  format-ethernet = " {ifname}";
                  format-disconnected = " disconnected";
                  tooltip-format = "{ifname}: {ipaddr}";
                };

                # Keyboard layout indicator: shows the active XKB layout and
                # cycles it on click (same action as the SUPER+Shift+Space bind).
                # Deliberately no `keyboard-name`: the value is host-specific
                # (troy's built-in "at-translated-set-2-keyboard" vs sarasti's
                # "daskeyboard"), and a name matching no device makes waybar
                # 0.15.0 silently drop every `activelayout` event, freezing the
                # icon at the initial layout. Omitted, the module accepts all
                # events and tracks whichever keyboard last switched — always
                # the one `switchxkblayout current` toggled.
                "hyprland/language" = {
                  format = " {short}";
                  on-click = "hyprctl switchxkblayout current next";
                  tooltip-format = "Keyboard layout: {long}";
                };

                bluetooth = {
                  format = " {icon}";
                  format-connected = " {icon} {num_connections}";
                  format-off = " {icon} off";
                  format-disabled = " {icon} off";
                  # Icons are NotoMono Nerd Font glyphs (private-use area),
                  # verified present in NotoMonoNerdFontMono-Regular.ttf
                  # (nerd-fonts 3.5.0): U+F00AF nf-md-bluetooth,
                  # U+F00B1 nf-md-bluetooth_connect, U+F00B2 nf-md-bluetooth_off.
                  format-icons = {
                    enabled = "󰂯";
                    connected = "󰂱";
                    off = "󰂲";
                    disabled = "󰂲";
                  };
                  on-click = "if bluetoothctl show | grep -q 'Powered: yes'; then bluetoothctl power off; else bluetoothctl power on; fi";
                  on-click-right = "blueman-manager";
                  tooltip-format = "Bluetooth {status}";
                  tooltip-format-connected = "{device_enumerate}";
                };

                pulseaudio = {
                  format = "{icon} {volume}%";
                  format-muted = " muted";
                  format-icons = [" " " "];
                  # Scroll over the module to change volume (waybar's built-in
                  # pulseaudio scroll behaviour; default step is 1.0 = 1%).
                  scroll-step = 5;
                  on-click = "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle";
                };

                # Sound routing: click opens a fuzzel menu to switch the default
                # output sink (e.g. headphones <-> speakers). Backed by the
                # audio-sink-* scripts above.
                "custom/audio-sink" = {
                  exec = "audio-sink-status";
                  interval = 3;
                  return-type = "json";
                  on-click = "audio-sink-select";
                };

                battery = {
                  # Pin to the ThinkPad's real battery so waybar never walks the
                  # UCSI/Thunderbolt power_supply entries that poison
                  # refreshBatteries.
                  "bat" = "BAT0";
                  format = "{icon} {capacity}%";
                  format-icons = [" " " " " " " " " "];
                  states = {
                    warning = 30;
                    critical = 15;
                  };
                  format-warning = "{icon} {capacity}%";
                  format-critical = "{icon} {capacity}%";
                };

                # Glowing marker when battery "exception mode" (charge-to-full)
                # is armed — see modules/nixos/laptop.nix + modules/home/laptop.nix.
                "custom/battery-exception" = {
                  exec = "battery-exception-status";
                  interval = 2;
                  return-type = "json";
                  hide-empty-text = true;
                };

                # Suspend widget (Fn10 exception + idle-suspend countdown) — see
                # modules/home/laptop.nix. Always present: shows a dim "-:--"
                # placeholder when idle-suspend isn't counting, so the bar
                # layout doesn't shift. Ticks once a second.
                "custom/suspend-exception" = {
                  exec = "suspend-exception-status";
                  interval = 1;
                  return-type = "json";
                };

                # Power-profile switch (power-profiles-daemon): click opens a
                # fuzzel menu to select the profile directly; scroll steps up/down.
                # Backed by the power-profile-* scripts in modules/home/laptop.nix
                # and ppd + the AC hook in modules/nixos/laptop.nix.
                "custom/power-profile" = {
                  exec = "power-profile-status";
                  interval = 5;
                  return-type = "json";
                  on-click = "power-profile-select";
                  on-scroll-up = "power-profile-step up";
                  on-scroll-down = "power-profile-step down";
                };

                tray = {
                  spacing = 8;
                };
              };
            };
            style = ''
              /* Catppuccin mocha */
              * {
                font-family: "NotoMono Nerd Font Mono";
                font-size: 12px;
                border: none;
                border-radius: 0;
                min-height: 0;
              }

              window#waybar {
                background: rgba(30, 30, 46, 0.85);
                color: #cdd6f4;
              }

              #workspaces button {
                color: #6c7086;
                padding: 0 6px;
              }
              #workspaces button.active { color: #89b4fa; }
              #workspaces button.urgent { color: #f38ba8; }

              #clock {
                color: #a6adc8;
                font-weight: bold;
              }

              #network,
              #bluetooth,
              #pulseaudio,
              #custom-audio-sink,
              #battery,
              #custom-power-profile,
              #tray {
                padding: 0 8px;
                color: #bac2de;
              }

              #battery.warning { color: #f9e2af; }
              #battery.critical { color: #f38ba8; }

              /* Bluetooth powered off / rfkill-blocked: dim the rune. */
              #bluetooth.off,
              #bluetooth.disabled { color: #6c7086; }

              /* Battery exception-mode indicator (glows orange while armed).
                 The module is hidden (hide-empty-text) when the flag is off. */
              #custom-battery-exception.exception {
                color: #fab387;
                font-weight: bold;
                text-shadow: 0 0 8px #fab387;
                padding: 0 0 0 6px;
              }

              /* Suspend widget: a dim "-:--" placeholder by default (keeps the
                 bar layout stable), an orange moon while the exception is armed,
                 and a blue countdown while idle-suspend ticks down. */
              #custom-suspend-exception {
                color: #a6adc8;
                padding: 0 0 0 6px;
              }
              #custom-suspend-exception.exception {
                color: #fab387;
                font-weight: bold;
                text-shadow: 0 0 8px #fab387;
              }
              #custom-suspend-exception.counting {
                color: #89b4fa;
                font-weight: bold;
              }

              /* Power profile: green = saving, yellow = balanced, red = performance.
                 Slightly larger glyph so the state is readable at a glance. */
              #custom-power-profile { font-size: 14px; }
              #custom-power-profile.powersave   { color: #a6e3a1; }
              #custom-power-profile.balanced    { color: #f9e2af; }
              #custom-power-profile.performance { color: #f38ba8; }
            '';
          };
        };

        services.mako = {
          enable = true;
          settings = {
            anchor = "top-right";
            default-timeout = 5000;
            border-radius = 8;
            width = 400;
            margin = 10;
            padding = 10;
            # Colours + font are injected by Stylix's mako target.
          };
        };

        # polkit authentication agent for Hyprland — lets GUI tools (blueman,
        # etc.) prompt for privileges. Runs as a systemd user service on
        # graphical-session.target (which is active in this session).
        services.hyprpolkitagent.enable = true;

        # gnome-keyring: the secret-service backend nm-applet stores wifi PSKs
        # in (via libsecret). "secrets" starts the org.freedesktop.secrets
        # component nm-applet talks to; the daemon runs as a user service.
        services.gnome-keyring = {
          enable = true;
          components = ["secrets"];
        };

        # hyprshell (formerly hyprswitch): GTK4 recent-window switcher, the
        # alt-tab replacement. The daemon runs as a systemd user service;
        # settings are rendered to ~/.config/hyprshell/config.json. Hold SUPER,
        # tap Tab to cycle windows, release to close. switch.filter_by defaults
        # to the current monitor — set [] for all monitors.
        services.hyprshell = {
          enable = true;
          settings = {
            version = 4;
            windows = {
              switch = {
                modifier = "super";
                key = "Tab";
                exclude_workspaces = lib.optionalString privateWs.enable "^${lib.escapeRegex privateWs.name}$";
              };
            };
          };
        };

        # Screenshot retention watchdog: a daily timer deletes screenshots older
        # than 30 days, so ~/Pictures/screenshots can't grow unbounded. The
        # leading `-` on ExecStart ignores find's exit code (e.g. before the
        # first screenshot has created the directory).
        systemd.user.services.screenshot-cleanup = {
          Unit.Description = "Remove screenshots older than 30 days";
          Service = {
            Type = "oneshot";
            ExecStart = "-${pkgs.findutils}/bin/find ${config.home.homeDirectory}/Pictures/screenshots -type f -mtime +30 -delete";
          };
        };
        systemd.user.timers.screenshot-cleanup = {
          Unit.Description = "Run screenshot cleanup daily";
          Timer = {
            OnCalendar = "daily";
            Persistent = true;
          };
          Install.WantedBy = ["timers.target"];
        };

        wayland.windowManager.hyprland = {
          enable = true;
          # stateVersion 26.05 defaults configType to "lua"; the settings below
          # are written against the Lua (hl.*) API.
          # Monitor layout is owned by the hyprmoncfg aspect
          # (modules/home/hyprmoncfg/default.nix), which declares the guarded dofile
          # include for hyprmoncfg-monitors.lua.
          settings = {
            # Lua locals — rendered as `local name = value`, referenced below.
            mod = {_var = "SUPER";};
            terminal = {_var = "ghostty";};
            launcher = {_var = "fuzzel";};

            # Options — rendered as hl.config({ ... }). The border colours are
            # explicit rgba (catppuccin also injects a `colors` table via its
            # themes/*.lua, available here as `colors.*` if we switch later).
            config = {
              general = {
                gaps_in = 2;
                gaps_out = 5;
                border_size = 2;
                col = {
                  active_border = "rgba(89b4faee)";
                  inactive_border = "rgba(313244ee)";
                };
                # Hybrid layout: scrolling ("niri-like" columns) everywhere,
                # except workspace 1 which keeps dwindle — see workspace_rule.
                layout = "scrolling";
              };
              decoration = {
                rounding = 8;
                blur = {
                  enabled = true;
                  size = 3;
                  passes = 1;
                };
              };
              input = {
                # us is first, so it is the default at login; altgr-intl puts
                # accents/€ behind AltGr (€=AltGr+5, ü=AltGr+y) with no dead
                # keys; ru phonetic is the ЯВЕРТЫ qwerty layout. CapsLock→Escape
                # is unchanged (kb_options).
                kb_layout = "us,ru";
                kb_variant = "altgr-intl,phonetic";
                kb_options = "caps:escape";
                follow_mouse = 1;
                touchpad.natural_scroll = true;
              };
              # Wake a DPMS-off panel on any key press or mouse movement, so the
              # Fn9 screen-off toggle (modules/hosts/troy.nix) never traps the
              # display in a state only Fn9 can undo.
              misc = {
                key_press_enables_dpms = true;
                mouse_move_enables_dpms = true;
              };
              dwindle = {
                preserve_split = true;
              };
              # Scrolling tiling layout. Every option is spelled out at its
              # documented default so the behaviour is explicit rather than
              # inherited: focus_fit_method = 1 fits the focused column into
              # view (0 would centre it), follow_focus scrolls the strip as
              # focus moves, and follow_min_visible keeps at least 40% of the
              # next column on screen.
              scrolling = {
                column_width = 0.5;
                direction = "right";
                focus_fit_method = 1;
                follow_focus = true;
                follow_min_visible = 0.4;
                explicit_column_widths = "0.333, 0.5, 0.667, 1.0";
                wrap_focus = true;
                wrap_swapcol = true;
                fullscreen_on_one_column = true;
              };
              # Suppress the "Hyprland was updated" popup + the donation nag.
              ecosystem = {
                no_update_news = true;
                no_donation_nag = true;
              };
            };

            # Workspace-specific layout overrides (the hybrid half). Rendered
            # as hl.workspace_rule({ ... }). Workspace 1 keeps dwindle; the
            # private workspace (my.privateWorkspace.name) is pinned to
            # scrolling (explicit; matches the default); every other workspace
            # uses the scrolling default above.
            workspace_rule = [
              {
                workspace = "1";
                layout = "dwindle";
              }
              {
                workspace = privateWs.name;
                layout = "scrolling";
              }
            ];

            # Environment variables — rendered as hl.env("VAR", "value").
            env = [
              {_args = ["XCURSOR_SIZE" "24"];}
              {_args = ["XDG_CURRENT_DESKTOP" "Hyprland"];}
              {_args = ["XDG_SESSION_TYPE" "wayland"];}
              {_args = ["XDG_SESSION_DESKTOP" "Hyprland"];}
            ];

            # Run once Hyprland is up — rendered as hl.on("hyprland.start", …).
            on = {
              _args = [
                "hyprland.start"
                (lib.generators.mkLuaInline ''
                  function()
                    -- The compositor is up now, but graphical-session.target fired
                    -- ~6s earlier (SDDM/display-manager starts the session), so
                    -- hyprshell and
                    -- waybar may have started against a stale/missing socket. Push
                    -- the live session signature into the systemd user manager and
                    -- restart both against the live compositor. `restart` also
                    -- clears any StartLimit state from those early failed attempts;
                    -- Restart=on-failure then supervises future crashes.
                    hl.exec_cmd("systemctl --user import-environment HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY DISPLAY XDG_CURRENT_DESKTOP")
                    hl.exec_cmd("systemctl --user restart hyprshell")
                    hl.exec_cmd("systemctl --user restart waybar")
                    hl.exec_cmd("mako")
                    hl.exec_cmd("nm-applet --indicator")
                    hl.exec_cmd("blueman-applet")
                  end
                '')
              ];
            };

            # Keybinds — rendered as hl.bind(...).
            bind = [
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + RETURN"'')
                  (lib.generators.mkLuaInline "hl.dsp.exec_cmd(terminal)")
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + SPACE"'')
                  (lib.generators.mkLuaInline "hl.dsp.exec_cmd(launcher)")
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + Q"'')
                  (lib.generators.mkLuaInline "hl.dsp.window.close()")
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + V"'')
                  (lib.generators.mkLuaInline ''hl.dsp.window.float({ action = "toggle" })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + F"'')
                  (lib.generators.mkLuaInline ''hl.dsp.window.fullscreen({ action = "toggle" })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + M"'')
                  (lib.generators.mkLuaInline "hl.dsp.exit()")
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + ESCAPE"'')
                  (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("hyprlock")'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + P"'')
                  (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("power-menu")'')
                ];
              }
              {
                # Cycle keyboard layout (us altgr-intl <-> ru phonetic) — same
                # action as clicking the waybar hyprland/language module.
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + SHIFT + SPACE"'')
                  (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("hyprctl switchxkblayout current next")'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + slash"'')
                  (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("hypr-cheatsheet")'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + 1"'')
                  (lib.generators.mkLuaInline ''hl.dsp.focus({ workspace = "1" })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + 2"'')
                  (lib.generators.mkLuaInline ''hl.dsp.focus({ workspace = "2" })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + 3"'')
                  (lib.generators.mkLuaInline ''hl.dsp.focus({ workspace = "3" })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + 4"'')
                  (lib.generators.mkLuaInline ''hl.dsp.focus({ workspace = "4" })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + 5"'')
                  (lib.generators.mkLuaInline ''hl.dsp.focus({ workspace = "5" })'')
                ];
              }

              # Private workspace (my.privateWorkspace): SUPER+<key> focuses it,
              # SUPER+SHIFT+<key> sends the active window there silently
              # (follow = false). Hidden from waybar (ignore-workspaces), the
              # SUPER+o picker, and the cycle/swipe (cycle_skip_private in
              # extraConfig).
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + ${privateWs.key}"'')
                  (lib.generators.mkLuaInline ''hl.dsp.focus({ workspace = "${privateWs.name}" })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + SHIFT + ${privateWs.key}"'')
                  (lib.generators.mkLuaInline ''hl.dsp.window.move({ workspace = "${privateWs.name}", follow = false })'')
                ];
              }

              # Scratchpad (special workspace "private"): SUPER+SHIFT+S sends
              # the active window there silently. The toggle lives in
              # extraConfig (toggle_scratch) so it can no-op when empty.
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + SHIFT + S"'')
                  (lib.generators.mkLuaInline ''hl.dsp.window.move({ workspace = "special:private", follow = false })'')
                ];
              }

              # Directional window focus (SUPER + h/j/k/l) and in-layout
              # reorder (SUPER + SHIFT + h/j/k/l) are LAYOUT-AWARE, so they are
              # defined in `extraConfig` below instead of here: on a scrolling
              # workspace they dispatch scrolling-layout verbs, on dwindle the
              # generic focus/move dispatchers. See `extraConfig` for the
              # bindings themselves.

              # Swap the active window with its neighbour. SUPER + CTRL + h/j/k/l.
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + CTRL + h"'')
                  (lib.generators.mkLuaInline ''hl.dsp.window.swap({ direction = "l" })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + CTRL + j"'')
                  (lib.generators.mkLuaInline ''hl.dsp.window.swap({ direction = "d" })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + CTRL + k"'')
                  (lib.generators.mkLuaInline ''hl.dsp.window.swap({ direction = "u" })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + CTRL + l"'')
                  (lib.generators.mkLuaInline ''hl.dsp.window.swap({ direction = "r" })'')
                ];
              }

              # Send the active window to workspace N without following (silent).
              # SUPER + SHIFT + 1..5. Drop `follow = false` to follow the window.
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + SHIFT + 1"'')
                  (lib.generators.mkLuaInline ''hl.dsp.window.move({ workspace = "1", follow = false })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + SHIFT + 2"'')
                  (lib.generators.mkLuaInline ''hl.dsp.window.move({ workspace = "2", follow = false })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + SHIFT + 3"'')
                  (lib.generators.mkLuaInline ''hl.dsp.window.move({ workspace = "3", follow = false })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + SHIFT + 4"'')
                  (lib.generators.mkLuaInline ''hl.dsp.window.move({ workspace = "4", follow = false })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + SHIFT + 5"'')
                  (lib.generators.mkLuaInline ''hl.dsp.window.move({ workspace = "5", follow = false })'')
                ];
              }

              # Monitor navigation — relative l/r selectors work docked or
              # undocked, no hardcoded names. SUPER + ALT + h/l focuses the
              # monitor; + SHIFT moves the current workspace to that monitor.
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + ALT + h"'')
                  (lib.generators.mkLuaInline ''hl.dsp.focus({ monitor = "l" })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + ALT + l"'')
                  (lib.generators.mkLuaInline ''hl.dsp.focus({ monitor = "r" })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + ALT + SHIFT + h"'')
                  (lib.generators.mkLuaInline ''hl.dsp.workspace.move({ monitor = "l" })'')
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + ALT + SHIFT + l"'')
                  (lib.generators.mkLuaInline ''hl.dsp.workspace.move({ monitor = "r" })'')
                ];
              }

              # Screenshots: PrtSc = region (Flameshot: drag, adjust, Enter to capture),
              # Shift+PrtSc = fullscreen, Alt+PrtSc = active window.
              {
                _args = [
                  "Print"
                  (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("flameshot gui --clipboard --path $HOME/Pictures/screenshots")'')
                ];
              }
              {
                _args = [
                  "SHIFT + Print"
                  (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("screenshot screen")'')
                ];
              }
              {
                _args = [
                  "ALT + Print"
                  (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("screenshot window")'')
                ];
              }

              # Fn / media keys (volume + screen brightness).
              {
                _args = [
                  "XF86AudioMute"
                  (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle")'')
                ];
              }
              {
                _args = [
                  "XF86AudioLowerVolume"
                  (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-")'')
                  {repeating = true;}
                ];
              }
              {
                _args = [
                  "XF86AudioRaiseVolume"
                  (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+")'')
                  {repeating = true;}
                ];
              }
              {
                _args = [
                  "XF86AudioMicMute"
                  (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle")'')
                ];
              }
              {
                _args = [
                  "XF86MonBrightnessDown"
                  (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("brightnessctl set 5%-")'')
                ];
              }
              {
                _args = [
                  "XF86MonBrightnessUp"
                  (lib.generators.mkLuaInline ''hl.dsp.exec_cmd("brightnessctl set 5%+")'')
                ];
              }

              # Mouse binds (move + resize the active window).
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + mouse:272"'')
                  (lib.generators.mkLuaInline "hl.dsp.window.drag()")
                  {mouse = true;}
                ];
              }
              {
                _args = [
                  (lib.generators.mkLuaInline ''mod .. " + mouse:273"'')
                  (lib.generators.mkLuaInline "hl.dsp.window.resize()")
                  {mouse = true;}
                ];
              }
            ];
          };

          # Layout-aware keybinds. `settings.bind` above cannot express these
          # because the same key must dispatch a different verb per workspace:
          # on a scrolling workspace the directional keys use the scrolling
          # verbs (focus/swapcol/consume_or_expel), on dwindle the generic
          # focus/window.move dispatchers. Appended with lib.mkAfter so the
          # hyprmoncfg dofile(...) include line stays last. `mod` is the local
          # rendered by settings above — the generated file is one chunk, so it
          # is in scope here.
          extraConfig = lib.mkAfter ''
            -- Layout-aware directional binds ------------------------------------
            -- Dispatch `tbl[<active workspace tiled_layout>]`; the active
            -- layout is "scrolling" or "dwindle" here (workspace_rule keeps
            -- dwindle on workspace 1, everything else scrolls).
            local function layout_bind(tbl)
              return function()
                local ws = hl.get_active_special_workspace() or hl.get_active_workspace()
                if not ws then return end
                local dsp = tbl[ws.tiled_layout]
                if dsp then hl.dispatch(dsp) end
              end
            end

            -- Cycle to the previous/next existing numbered workspace, skipping
            -- the private workspace (and any special workspaces). Hyprland's
            -- native e±1 has no per-workspace exclusion, so this reimplements
            -- it over hl.get_workspaces(). dir = 1 (next) or -1 (previous).
            local function cycle_skip_private(dir)
              local active = hl.get_active_workspace()
              local ids = {}
              for _, ws in ipairs(hl.get_workspaces()) do
                -- Keep only numbered workspaces: specials carry a negative id
                -- (or nil) and named workspaces a nil id, so both are dropped.
                if ws.id ~= nil and ws.id >= 0 and ws.addressable_name ~= "${privateWs.name}" then
                  table.insert(ids, ws.id)
                end
              end
              if #ids == 0 then return end
              table.sort(ids)
              local idx
              for i, id in ipairs(ids) do
                if active and id == active.id then idx = i end
              end
              local target
              if idx then
                local n = #ids
                idx = ((idx - 1 + dir) % n) + 1
                target = ids[idx]
              else
                target = (dir >= 0) and ids[1] or ids[#ids]
              end
              hl.dispatch(hl.dsp.focus({ workspace = tostring(target) }))
            end

            -- Adjacent-workspace cycling (replaces the old settings.bind e±1
            -- entries): SUPER+CTRL+Left/Right, skipping the private workspace.
            hl.bind(mod .. " + CTRL + left", function() cycle_skip_private(-1) end)
            hl.bind(mod .. " + CTRL + right", function() cycle_skip_private(1) end)

            -- Back-and-forth (SUPER+A) that never lands on the private
            -- workspace. hl.get_last_workspace() is the same "previous" the
            -- focus dispatcher uses, but returned as a value so we can veto it.
            local function back_and_forth()
              local active = hl.get_active_workspace()
              local prev = hl.get_last_workspace()
              if prev and prev.id ~= nil and prev.id >= 0 and prev.addressable_name ~= "${privateWs.name}" then
                hl.dispatch(hl.dsp.focus({ workspace = prev.addressable_name }))
              elseif active and active.addressable_name == "${privateWs.name}" then
                -- On the private workspace with no valid previous: leave to 1.
                hl.dispatch(hl.dsp.focus({ workspace = "1" }))
              end
              -- else: no valid target and not on the private workspace -> stay put (no-op)
            end
            hl.bind(mod .. " + a", function() back_and_forth() end)

            -- Toggle the scratchpad. When toggling into an EMPTY scratch, seed
            -- it with a terminal so it isn't a blank overlay: the terminal is
            -- clear "you're in the scratch" feedback and a launchpad. (New
            -- windows spawned while a special is open land in that special.)
            local function toggle_scratch()
              local ws = hl.get_workspace("special:private")
              hl.dispatch(hl.dsp.workspace.toggle_special("private"))
              if ws == nil then
                hl.exec_cmd(terminal, { workspace = "special:private silent" })
              end
            end
            hl.bind(mod .. " + S", function() toggle_scratch() end)

            -- focus (vim): column focus when scrolling, window focus on dwindle
            hl.bind(mod .. " + h", layout_bind({ scrolling = hl.dsp.layout("focus l"), dwindle = hl.dsp.focus({ direction = "l" }) }))
            hl.bind(mod .. " + j", layout_bind({ scrolling = hl.dsp.layout("focus d"), dwindle = hl.dsp.focus({ direction = "d" }) }))
            hl.bind(mod .. " + k", layout_bind({ scrolling = hl.dsp.layout("focus u"), dwindle = hl.dsp.focus({ direction = "u" }) }))
            hl.bind(mod .. " + l", layout_bind({ scrolling = hl.dsp.layout("focus r"), dwindle = hl.dsp.focus({ direction = "r" }) }))

            -- reorder: swap the whole column when scrolling, move the window
            -- within the tree on dwindle
            hl.bind(mod .. " + SHIFT + h", layout_bind({ scrolling = hl.dsp.layout("swapcol l"), dwindle = hl.dsp.window.move({ direction = "l" }) }))
            hl.bind(mod .. " + SHIFT + j", layout_bind({ scrolling = hl.dsp.layout("consume_or_expel next"), dwindle = hl.dsp.window.move({ direction = "d" }) }))
            hl.bind(mod .. " + SHIFT + k", layout_bind({ scrolling = hl.dsp.layout("consume_or_expel prev"), dwindle = hl.dsp.window.move({ direction = "u" }) }))
            hl.bind(mod .. " + SHIFT + l", layout_bind({ scrolling = hl.dsp.layout("swapcol r"), dwindle = hl.dsp.window.move({ direction = "r" }) }))

            -- Scrolling-only verbs. Routed through `layout_bind` with only a
            -- `scrolling` entry, so on any other layout (`dwindle` on
            -- workspace 1) `tbl[ws.tiled_layout]` is nil and the bind is a
            -- true no-op instead of dispatching an unknown layoutmsg.
            -- NOTE: SUPER+SHIFT+P, not SUPER+P — keybinds are case-insensitive
            -- in Hyprland, so `+ p` collided with the SUPER+P power menu above.
            hl.bind(mod .. " + SHIFT + p", layout_bind({ scrolling = hl.dsp.layout("promote") }))
            hl.bind(mod .. " + minus", layout_bind({ scrolling = hl.dsp.layout("colresize -conf") }))
            hl.bind(mod .. " + equal", layout_bind({ scrolling = hl.dsp.layout("colresize +conf") }))
            hl.bind(mod .. " + SHIFT + f", layout_bind({ scrolling = hl.dsp.layout("fit expand") }))

            -- Move the focused column left/right as a whole (scrolling only;
            -- distinct from SUPER+SHIFT+h/l, which swap column contents).
            hl.bind(mod .. " + CTRL + SHIFT + h", layout_bind({ scrolling = hl.dsp.layout("move -col") }))
            hl.bind(mod .. " + CTRL + SHIFT + l", layout_bind({ scrolling = hl.dsp.layout("move +col") }))

            -- Fuzzy window picker (fuzzel over `hyprctl clients`).
            hl.bind(mod .. " + o", hl.dsp.exec_cmd("hypr-window-picker"))

            -- 3-finger horizontal swipe cycles through existing workspaces
            -- (skipping the private workspace, wrapping like
            -- SUPER+CTRL+Left/Right -> cycle_skip_private). The native `workspace`
            -- swipe action only supports monitor/relative prefixes (no wrap),
            -- so these use Lua callbacks. This is a
            -- discrete swipe->switch trigger, not a finger-following swipe.
            -- Swipe left = next, swipe right = previous (macOS-style).
            hl.gesture({ fingers = 3, direction = "left",  action = function() cycle_skip_private(1) end })
            hl.gesture({ fingers = 3, direction = "right", action = function() cycle_skip_private(-1) end })
          '';
        };
      };
    };
}
