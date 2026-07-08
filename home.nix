{ config, pkgs, inputs, ... }:

{
  imports = [
    # Zen browser HM module. `beta` is the stable release channel (yes,
    # Zen's naming is confusing -- "beta" IS the mainline release).
    # Alternatives: homeModules.twilight (nightly-ish).
    inputs.zen-browser.homeModules.beta
  ];

  home.username = "vayne";
  home.homeDirectory = "/home/vayne";
  home.stateVersion = "26.05";

  home.packages = with pkgs; [
    # ─── Editor / dev tooling ──────────────────────────────────────────
    fd
    eza
    ripgrep
    bat
    fzf
    zoxide
    git
    lazygit
    # panel: wayle, configured via services.wayle below (pkgs.wayle is
    # pulled in automatically by the module)

    # Python tooling
    uv
    ruff
    ty

    # Other languages
    rustup
    deno

    # Formatters / LSPs not auto-installed by helix
    dprint
    marksman
    emmet-ls

    # ─── Apps ──────────────────────────────────────────────────────────
    veracrypt
    obsidian
    blender          # run heavy renders via `nvidia-offload blender` (CUDA/OptiX)
    vlc
    tor-browser
    signal-desktop
    qbittorrent

    # ─── Wayland / Hyprland ecosystem ──────────────────────────────────
    rofi
    hyprshot
    # swaynotificationcenter removed: wayle ships its own notification
    # daemon + OSD; two daemons would fight over org.freedesktop.Notifications
    pavucontrol
    networkmanagerapplet
    playerctl
    gimp
    pywal16
  ];

  home.sessionVariables = {
    LANG = "C.UTF-8";
    LC_ALL = "C.UTF-8";
    PYTHONDONTWRITEBYTECODE = "1";
    PYTHONFAULTHANDLER = "1";
    EDITOR = "hx";
    VISUAL = "hx";
    BROWSER = "zen-beta";
  };

  home.sessionPath = [
    "$HOME/.local/bin"
    "$HOME/.cargo/bin"
  ];

  # ─── Nushell ────────────────────────────────────────────────────────────
  programs.nushell = {
    enable = true;

    shellAliases = {
      grep = "rg --color=auto";
      cat = "bat --paging=never";
      rebuild = "sudo nixos-rebuild switch --flake ~/nixos-config#nitro17";
      update = "nix flake update --flake ~/nixos-config";
    };

    extraConfig = ''
      $env.config = {
        show_banner: false
        edit_mode: emacs
        completions: {
          case_sensitive: false
          quick: true
          partial: true
          algorithm: "fuzzy"
        }
        history: {
          max_size: 100_000
          sync_on_enter: true
          file_format: "sqlite"
        }
      }
    '';

    extraEnv = ''
      $env.PYTHONDONTWRITEBYTECODE = "1"
      $env.EDITOR = "hx"
    '';
  };

  # ─── Zen browser (default browser) ──────────────────────────────────────
  programs.zen-browser = {
    enable = true;
    # Writes the xdg-mime default-application associations for http/https
    # URLs and html files -- this is what actually makes it "the default",
    # not the BROWSER env var (that only covers CLI tools that respect it).
    setAsDefaultBrowser = true;
  };

  # ─── Wayle (panel / notifications / OSD) ────────────────────────────────
  # HyprPanel's successor from the same author; wayle ships in nixpkgs.
  # The module installs the package and renders `settings` to
  # ~/.config/wayle/config.toml.
  # NOTE: because the config is a /nix/store symlink, the `wayle-settings`
  # GUI and `wayle config` CLI can't write to it -- settings changes go
  # through this Nix block. Full reference: https://wayle.app/config
  services.wayle = {
    enable = true;
    settings = {
      bar = {
        location = "top";
        # [[bar.layout]] in TOML == a list of attrsets in Nix
        layout = [
          {
            monitor = "*";
            left = [ "dashboard" "workspaces" "windowtitle" ];
            center = [ "media" ];
            right = [ "volume" "network" "bluetooth" "battery" "clock" "notifications" ];
          }
        ];
      };
      modules.clock = {
        format = "%H:%M";
      };
    };
  };

  # ─── Hyprland ───────────────────────────────────────────────────────────
  wayland.windowManager.hyprland = {
    enable = true;
    package = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland;
    portalPackage = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.xdg-desktop-portal-hyprland;
    xwayland.enable = true;

    settings = {
      "$mod" = "SUPER";
      "$terminal" = "ghostty";
      "$fileManager" = "thunar";
      # The zen-browser flake installs the binary as `zen-beta`, not `zen`.
      "$browser" = "zen-beta";
      "$menu" = "rofi -show drun";

      # Internal panel. Run `hyprctl monitors` after first boot; Nitro 17
      # panels are typically eDP-1 at 2560x1600@165 or 1920x1200@165.
      # Example explicit form:
      #   monitor = [ "eDP-1,2560x1600@165,0x0,1" ];
      monitor = [ ",preferred,auto,1" ];

      exec-once = [
        "hyprpaper"
        "hypridle"
        # wayle: the services.wayle HM module should autostart it with the
        # graphical session. If the bar doesn't appear on login, uncomment:
        # "wayle panel start"
        "nm-applet --indicator"
        "wal -R"
      ];

      env = [
        "XCURSOR_SIZE,24"
        "HYPRCURSOR_SIZE,24"

        # ─── Pin Hyprland to the AMD iGPU ─────────────────────────────
        # Hyprland uses the FIRST device in AQ_DRM_DEVICES as the render
        # GPU. Plain /dev/dri/cardN numbering is not stable across boots
        # on hybrid laptops, so use the by-path symlinks, which encode
        # the PCI address. AFTER FIRST BOOT run:
        #   ls -l /dev/dri/by-path/
        # and put the AMD card first, NVIDIA second. The PCI addresses
        # here must match the bus IDs you set in configuration.nix
        # (these are the raw hex lspci form, e.g. 05:00.0 and 01:00.0).
        "AQ_DRM_DEVICES,/dev/dri/by-path/pci-0000:05:00.0-card:/dev/dri/by-path/pci-0000:01:00.0-card"
      ];

      general = {
        gaps_in = 5;
        gaps_out = 10;
        border_size = 2;
        "col.active_border" = "rgba(33ccffee) rgba(00ff99ee) 45deg";
        "col.inactive_border" = "rgba(595959aa)";
        layout = "dwindle";
      };

      dwindle = {
        preserve_split = true;
      };

      decoration = {
        rounding = 8;
        blur = {
          enabled = true;
          size = 3;
          passes = 1;
          xray = false;
          new_optimizations = true;
        };
      };

      input = {
        kb_layout = "us";
        follow_mouse = 1;
        sensitivity = 0;
        # Flip to true if you prefer macOS-style scrolling on the touchpad.
        touchpad.natural_scroll = false;
      };

      bind = [
        # Core
        "$mod, Return, exec, $terminal"
        "$mod, Q, killactive,"
        "$mod, M, exit,"
        "$mod, V, togglefloating,"
        "$mod, R, exec, $menu"
        "$mod, P, pseudo,"
        "$mod, O, layoutmsg, togglesplit"
        "$mod, F, fullscreen,"
        "$mod SHIFT, F4, exec, systemctl poweroff"
        "$mod SHIFT CTRL, F4, exec, systemctl reboot"

        # Applications
        "$mod, W, exec, $browser"
        "$mod SHIFT, N, exec, obsidian"
        "$mod SHIFT, E, exec, $terminal -e yazi"
        "$mod SHIFT, W, exec, tor-browser"
        "$mod SHIFT, V, exec, veracrypt"
        "$mod SHIFT, I, exec, gimp"
        "$mod SHIFT, B, exec, qbittorrent"
        "$mod SHIFT, M, exec, signal-desktop"
        "$mod SHIFT CTRL, C, exec, $terminal -e nvim"

        # Focus (vim-style)
        "$mod, H, movefocus, l"
        "$mod, L, movefocus, r"
        "$mod, K, movefocus, u"
        "$mod, J, movefocus, d"

        # Workspaces
        "$mod, 1, workspace, 1"
        "$mod, 2, workspace, 2"
        "$mod, 3, workspace, 3"
        "$mod, 4, workspace, 4"
        "$mod, 5, workspace, 5"
        "$mod, 6, workspace, 6"
        "$mod, 7, workspace, 7"
        "$mod, 8, workspace, 8"
        "$mod, 9, workspace, 9"
        "$mod, 0, workspace, 10"

        # Move window to workspace
        "$mod SHIFT, 1, movetoworkspace, 1"
        "$mod SHIFT, 2, movetoworkspace, 2"
        "$mod SHIFT, 3, movetoworkspace, 3"
        "$mod SHIFT, 4, movetoworkspace, 4"
        "$mod SHIFT, 5, movetoworkspace, 5"
        "$mod SHIFT, 6, movetoworkspace, 6"
        "$mod SHIFT, 7, movetoworkspace, 7"
        "$mod SHIFT, 8, movetoworkspace, 8"
        "$mod SHIFT, 9, movetoworkspace, 9"
        "$mod SHIFT, 0, movetoworkspace, 10"

        # Scratchpad
        "$mod, S, togglespecialworkspace, magic"
        "$mod SHIFT, S, movetoworkspace, special:magic"

        # Screenshots
        ", Print, exec, hyprshot -m output"
        "$mod, Print, exec, hyprshot -m region"

        # Lock
        "$mod SHIFT, L, exec, hyprlock"

        # Scroll through workspaces
        "$mod, mouse_down, workspace, e+1"
        "$mod, mouse_up, workspace, e-1"
      ];

      bindm = [
        "$mod, mouse:272, movewindow"
        "$mod, mouse:273, resizewindow"
      ];

      bindel = [
        ", XF86AudioRaiseVolume,  exec, wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"
        ", XF86AudioLowerVolume,  exec, wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"
        ", XF86AudioMute,         exec, wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"
        ", XF86AudioMicMute,      exec, wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"
        ", XF86MonBrightnessUp,   exec, brightnessctl -e4 -n2 set 5%+"
        ", XF86MonBrightnessDown, exec, brightnessctl -e4 -n2 set 5%-"
      ];

      bindl = [
        ", XF86AudioNext,  exec, playerctl next"
        ", XF86AudioPause, exec, playerctl play-pause"
        ", XF86AudioPlay,  exec, playerctl play-pause"
        ", XF86AudioPrev,  exec, playerctl previous"

        # Laptop lid: lock immediately when closed (systemd-logind still
        # handles suspend-on-lid-close independently).
        ", switch:on:Lid Switch, exec, loginctl lock-session"
      ];
    };
  };

  # ─── Hyprlock ───────────────────────────────────────────────────────────
  programs.hyprlock = {
    enable = true;
    settings = {
      general = {
        disable_loading_bar = true;
        hide_cursor = true;
        grace = 0;
      };
      background = [
        {
          path = "~/.cache/wal/wallpaper";
          blur_passes = 2;
          blur_size = 4;
          brightness = 0.6;
        }
      ];
      input-field = [
        {
          size = "300, 50";
          position = "0, -80";
          halign = "center";
          valign = "center";
          outline_thickness = 2;
          dots_size = 0.25;
          fade_on_empty = true;
          placeholder_text = "";
          hide_input = false;
          rounding = 8;
        }
      ];
    };
  };

  # ─── Hypridle ───────────────────────────────────────────────────────────
  services.hypridle = {
    enable = true;
    settings = {
      general = {
        lock_cmd = "pidof hyprlock || hyprlock";
        before_sleep_cmd = "loginctl lock-session";
        after_sleep_cmd = "hyprctl dispatch dpms on";
      };
      listener = [
        {
          timeout = 150;
          on-timeout = "brightnessctl -s set 10%";
          on-resume = "brightnessctl -r";
        }
        {
          timeout = 300;
          on-timeout = "loginctl lock-session";
        }
        {
          timeout = 330;
          on-timeout = "hyprctl dispatch dpms off";
          on-resume = "hyprctl dispatch dpms on";
        }
        {
          timeout = 1800;
          on-timeout = "systemctl suspend";
        }
      ];
    };
  };

  # ─── Hyprpaper ──────────────────────────────────────────────────────────
  services.hyprpaper = {
    enable = true;
    settings = {
      ipc = "on";
      splash = false;
      preload = [ "~/.config/hypr/wallpaper.jpg" ];
      wallpaper = [ ",~/.config/hypr/wallpaper.jpg" ];
    };
  };

  # ─── Yazi ───────────────────────────────────────────────────────────────
  programs.yazi = {
    enable = true;
    enableNushellIntegration = true;
    settings = {
      manager = {
        show_hidden = false;
        sort_by = "natural";
        sort_dir_first = true;
      };
      preview = {
        max_width = 1000;
        max_height = 1000;
      };
    };
  };

  # ─── Ghostty ────────────────────────────────────────────────────────────
  programs.ghostty = {
    enable = true;
    settings = {
      theme = "Dracula";
      font-family = "JetBrainsMono Nerd Font";
      font-size = 12;
      background-opacity = 0.95;
      window-padding-x = 8;
      window-padding-y = 8;
    };
  };

  # ─── Helix ──────────────────────────────────────────────────────────────
  programs.helix = {
    enable = true;
    settings = {
      theme = "onedark";
      editor = {
        line-number = "relative";
        mouse = false;
        cursor-shape = {
          insert = "bar";
          normal = "block";
          select = "underline";
        };
        file-picker.hidden = false;
      };
      keys.normal."C-y" = [
        ":sh rm -f /tmp/unique-file"
        ":insert-output yazi \"%{buffer_name}\" --chooser-file=/tmp/unique-file"
        ":sh printf \"\\x1b[?1049h\\x1b[?2004h\" > /dev/tty"
        ":open %sh{cat /tmp/unique-file}"
        ":redraw"
      ];
    };
    languages = {
      language-server.ruff = {
        command = "ruff";
        args = [ "server" ];
      };
      language-server.ty = {
        command = "ty";
        args = [ "server" ];
        config = {
          inlayHints.callArgumentNames = false;
          experimental.rename = true;
          experimental.autoImport = true;
        };
      };
      language-server.emmet-lsp = {
        command = "emmet-language-server";
        args = [ "--stdio" ];
      };
      language = [
        {
          name = "python";
          language-servers = [ "ty" "ruff" ];
        }
        {
          name = "html";
          roots = [ ".git" ];
          language-servers = [ "emmet-lsp" ];
        }
        {
          name = "markdown";
          formatter = {
            command = "dprint";
            args = [ "fmt" "--stdin" "md" ];
          };
        }
      ];
    };
  };

  # ─── Git ────────────────────────────────────────────────────────────────
  programs.git = {
    enable = true;
    settings = {
      user = {
        name = "Jerry Joe";
        email = "jerry@sequoiaat.com";
      };
      pull.rebase = true;
      init.defaultBranch = "main";
      url."git@github.com:".insteadOf = "https://github.com/";
    };
  };

  # ─── SSH ────────────────────────────────────────────────────────────────
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    matchBlocks = {
      "*" = {
        addKeysToAgent = "yes";
        compression = true;
        serverAliveInterval = 60;
        serverAliveCountMax = 3;
      };
      "github.com" = {
        hostname = "github.com";
        user = "git";
        identityFile = "~/.ssh/git_id_bw";
        addressFamily = "inet";
      };
      "git-seq" = {
        hostname = "github.com";
        user = "git";
        identityFile = "~/.ssh/git_id_seq";
        addressFamily = "inet";
      };
    };
  };

  # ─── Other tools ────────────────────────────────────────────────────────
  programs.zellij.enable = true;

  programs.starship = {
    enable = true;
    enableNushellIntegration = true;
    enableBashIntegration = true;
  };

  programs.zoxide = {
    enable = true;
    enableNushellIntegration = true;
    enableBashIntegration = true;
  };

  programs.fzf = {
    enable = true;
    enableBashIntegration = true;
  };

  programs.bat.enable = true;

  programs.bash = {
    enable = true;
    shellAliases = {
      ls = "eza --color=auto";
      grep = "rg --color=auto";
      rebuild = "sudo nixos-rebuild switch --flake ~/nixos-config#nitro17";
    };
    historyFileSize = 20000;
    historySize = 10000;
    historyControl = [ "ignoredups" "ignorespace" ];
  };
}
