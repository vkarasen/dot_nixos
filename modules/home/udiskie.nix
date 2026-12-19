# Dendritic aspect: udiskie (home-manager class) — the udisks2 automounter:
# mounts removable media on insert and sends a desktop notification (mako).
# GUI-only, so it is bundled by the desktop aspect (modules/home/desktop.nix)
# alongside stylix/vesktop, not in core — importing desktop is what brings
# udiskie to a host, so the standalone TUI-only config stays automounter-free.
{...}: {
  flake.modules.homeManager.udiskie = {...}: {
    services.udiskie.enable = true;
  };
}
