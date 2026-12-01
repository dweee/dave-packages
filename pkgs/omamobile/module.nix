# programs.omarchy-mobile: Omamobile's phone session (Omarchy 4.5 on Hyprland
# with the omamobile-shell plugins and squeekboard) as one more entry in
# services.displayManager.sessionPackages, next to whatever else the host
# offers at its greeter.
#
# What Omamobile's firstboot and omamobile-setup-user do on Arch happens at
# each login of this session, before the compositor starts:
#  - Omarchy's shipped configuration (the subset in `seedConfigs`) is copied
#    into ~/.config where the user has no file yet; nothing is overwritten;
#  - the first time, Omarchy's default theme is set;
#  - omamobile-setup-user runs (its steps run once each, tracked with
#    Omarchy's omarchy-done markers, so the user's later changes stay).
# The phone's user units (keyboard guard, sleep, double tap, weather, the
# portal's permission sheet) start only in this session.
{ self }:
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.programs.omarchy-mobile;
  system = pkgs.stdenv.hostPlatform.system;
  catalog = self.packages.${system} or { };
  fromCatalog =
    name:
    lib.mkOption {
      type = lib.types.package;
      default = catalog.${name};
      defaultText = lib.literalExpression "dave-packages.packages.\${system}.${name}";
      description = "The ${name} package.";
    };

  omarchy = cfg.omarchyPackage;
  # Hyprland's own session entries would reach the greeter through
  # /run/current-system/sw/share/wayland-sessions (phrog reads it).
  hyprland = pkgs.symlinkJoin {
    name = "${cfg.hyprlandPackage.name}-no-sessions";
    paths = [ cfg.hyprlandPackage ];
    postBuild = "rm -r $out/share/wayland-sessions";
  };
  omarchyPath = "${omarchy}/share/omarchy";

  # Omamobile's environment.d files (20-omamobile-osk.conf,
  # 30-omamobile-screenshot.conf), here for this session only: system-wide
  # they would also reach the host's other sessions.
  sessionEnvironment = {
    OMARCHY_PATH = omarchyPath;
    INPUT_METHOD = "none";
    QT_IM_MODULE = "wayland";
    GTK_IM_MODULE = "wayland";
    XMODIFIERS = "@im=none";
    SDL_IM_MODULE = "none";
    GTK_USE_PORTAL = "1";
    GDK_DEBUG = "portals";
    OMARCHY_SCREENSHOT_EDITOR = "omamobile-screenshot-open";
  }
  // cfg.environment;

  launcher = pkgs.writeShellScript "omarchy-mobile-session" ''
    ${lib.concatStringsSep "\n" (
      lib.mapAttrsToList (n: v: "export ${n}=${lib.escapeShellArg v}") sessionEnvironment
    )}
    config_home=''${XDG_CONFIG_HOME:-$HOME/.config}
    state_home=''${XDG_STATE_HOME:-$HOME/.local/state}
    log() { ${pkgs.systemd}/bin/systemd-cat -t omarchy-mobile "$@"; }

    # Omarchy's shipped configuration, where the user has none yet.
    for name in ${lib.escapeShellArgs cfg.seedConfigs}; do
      src=$OMARCHY_PATH/config/$name
      if [ -d "$src" ]; then
        mkdir -p "$config_home/$name"
        cp -r --update=none --no-preserve=mode,ownership "$src"/. "$config_home/$name"/
      elif [ -f "$src" ] && [ ! -e "$config_home/$name" ]; then
        cp --no-preserve=mode,ownership "$src" "$config_home/$name"
      fi
    done
    mkdir -p "$state_home/omarchy/current" "$state_home/omarchy/toggles/hypr" "$config_home/omarchy/branding"
    [ -e "$state_home/omarchy/toggles/hypr/flags.lua" ] ||
      cp --no-preserve=mode "$OMARCHY_PATH/default/hypr/toggles/flags.lua" "$state_home/omarchy/toggles/hypr/flags.lua" 2>/dev/null || true
    [ -e "$config_home/omarchy/branding/about.txt" ] ||
      cp --no-preserve=mode "$OMARCHY_PATH/icon.txt" "$config_home/omarchy/branding/about.txt" 2>/dev/null || true

    # Omarchy's first theme (install/user/theme.sh), headless: no session yet.
    if [ ! -s "$state_home/omarchy/current/theme.name" ]; then
      OMARCHY_THEME_HEADLESS=1 log omarchy-theme-set ${lib.escapeShellArg cfg.theme} || true
    fi

    # Omamobile's user setup; a failed step is logged, and the session starts.
    log omamobile-setup-user || true

    exec ${lib.getExe cfg.uwsmPackage} start -g -1 -e -D Hyprland -N ${lib.escapeShellArg cfg.sessionName} -- \
      ${cfg.hyprlandPackage}/bin/start-hyprland
  '';

  session =
    (pkgs.writeTextFile {
      name = "omarchy-mobile-session";
      destination = "/share/wayland-sessions/omarchy-mobile.desktop";
      text = ''
        [Desktop Entry]
        Name=${cfg.sessionName}
        Comment=Omamobile's phone shell on Omarchy and Hyprland
        Exec=${launcher}
        Type=Application
        DesktopNames=Hyprland
      '';
    }).overrideAttrs
      { passthru.providedSessions = [ "omarchy-mobile" ]; };

  # The phone's user units, started only where uwsm named the desktop Hyprland.
  # enableDefaultPath = false keeps the session PATH uwsm imported.
  sessionUnit = {
    wantedBy = [ "graphical-session.target" ];
    unitConfig.ConditionEnvironment = "XDG_CURRENT_DESKTOP=Hyprland";
    enableDefaultPath = false;
  };
in
{
  options.programs.omarchy-mobile = {
    enable = lib.mkEnableOption "the Omarchy Mobile session (Omamobile's phone shell on Omarchy 4.5 and Hyprland)";

    sessionName = lib.mkOption {
      type = lib.types.str;
      default = "Omarchy Mobile";
      description = "The session's name at the greeter.";
    };

    omarchyPackage = fromCatalog "omarchy-omamobile";
    hyprlandPackage = fromCatalog "hyprland-omamobile";
    shellPackage = fromCatalog "omamobile-shell";
    owlWidgetsPackage = fromCatalog "omamobile-owl-widgets";
    # The catalog's carries a Rust fix nixpkgs' 1.43.1 needs (nix/host-fixes.nix).
    squeekboardPackage = fromCatalog "squeekboard";

    uwsmPackage = lib.mkPackageOption pkgs "uwsm" { };

    theme = lib.mkOption {
      type = lib.types.str;
      default = "Tokyo Night";
      description = "Omarchy theme set at a user's first login (omarchy-theme-set).";
    };

    seedConfigs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "hypr"
        "omarchy"
        "foot"
        "xdg-desktop-portal"
        "hyprland-mimeapps.list"
        "hyprland-preview-share-picker"
        "imv"
      ];
      description = ''
        Entries of Omarchy's config/ copied into ~/.config at login when the
        user has none. Upstream seeds all of it (git, starship, tmux, btop,
        terminals); those are left out so a Home Manager configuration that
        manages them does not meet seeded files in its way.
      '';
    };

    environment = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        OMAMOBILE_ROTATION_HOLD = "1";
      };
      description = "Extra environment for the session (uwsm passes it to its units).";
    };

    fontPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = with pkgs; [
        nerd-fonts.jetbrains-mono
        font-awesome
        liberation_ttf
      ];
      defaultText = lib.literalExpression "with pkgs; [ nerd-fonts.jetbrains-mono font-awesome liberation_ttf ]";
      description = ''
        Fonts Omarchy's configuration names (JetBrainsMono Nerd Font for the
        shell and terminal; Liberation for its fontconfig aliases).
      '';
    };

    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = with pkgs; [
        loupe
        gnome-maps
        nautilus
      ];
      defaultText = lib.literalExpression "with pkgs; [ loupe gnome-maps nautilus ]";
      description = ''
        Apps from omamobile-apps that need no phone hardware (images, maps).
        Omamobile's camera, telephony and NFC apps are not included.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.displayManager.sessionPackages = [ session ];

    # uwsm without its compositor entries: those would add plain Hyprland
    # sessions to the greeter. Its module also selects dbus-broker.
    programs.uwsm = {
      enable = true;
      package = cfg.uwsmPackage;
    };

    environment.systemPackages = [
      omarchy
      hyprland
      cfg.shellPackage
      cfg.owlWidgetsPackage
      cfg.shellPackage.passthru.python
      cfg.squeekboardPackage
      pkgs.xdg-desktop-portal-hyprland
    ]
    # Omarchy's commands are an unwrapped symlink farm; nixarchy installs
    # what they call system-wide, minus its own Hyprland build.
    ++ lib.filter (d: !(lib.hasPrefix "hyprland-" (d.name or ""))) (omarchy.passthru.runtimeDeps or [ ])
    ++ cfg.extraPackages;

    # Plugin links, phone.lua's dofile and squeekboard layout links in the
    # user's home name /run/current-system/sw/share/{omarchy,omamobile}.
    environment.pathsToLink = [
      "/share/omarchy"
      "/share/omamobile"
    ];

    fonts.packages = [ omarchy ] ++ cfg.fontPackages; # omarchy: its icon font

    security.polkit.enable = true;
    programs.dconf.enable = true;
    hardware.graphics.enable = lib.mkDefault true;

    xdg.portal = {
      enable = true;
      extraPortals = [
        pkgs.xdg-desktop-portal-hyprland
        pkgs.xdg-desktop-portal-gtk
        pkgs.xdg-desktop-portal-gnome
        # omamobile.portal: the permission sheet (Access) and its D-Bus
        # activation and user unit.
        cfg.shellPackage
      ];
      # Omamobile's portal/hyprland-portals.conf over Hyprland's defaults.
      config.hyprland = {
        default = [
          "hyprland"
          "gtk"
        ];
        "org.freedesktop.impl.portal.Access" = [
          "omamobile"
          "gtk"
        ];
        "org.freedesktop.impl.portal.FileChooser" = [
          "gnome"
          "gtk"
        ];
      };
    };

    # Drop-ins for Omarchy's fcitx5 and Bluetooth-agent units and
    # xdg-desktop-portal-gnome, and the phone's user units.
    systemd.packages = [ cfg.shellPackage ];
    systemd.user.services = {
      omamobile-osk-guard = sessionUnit;
      omamobile-sleepd = sessionUnit;
      omamobile-doubletap = sessionUnit;
      # Started by the login launcher instead (it must run before Hyprland
      # reads the seeded files).
      omamobile-setup-user.enable = false;
    };
    systemd.user.timers.omamobile-weather = {
      wantedBy = [ "graphical-session.target" ];
      unitConfig.ConditionEnvironment = "XDG_CURRENT_DESKTOP=Hyprland";
    };

    xdg.mime.defaultApplications = lib.mkIf (lib.elem pkgs.loupe cfg.extraPackages) (
      lib.genAttrs
        [
          "image/png"
          "image/jpeg"
          "image/gif"
          "image/webp"
          "image/bmp"
          "image/tiff"
        ]
        (
          _:
          lib.mkDefault [
            "org.gnome.Loupe.desktop"
            "imv.desktop"
          ]
        )
    );
  };
}
