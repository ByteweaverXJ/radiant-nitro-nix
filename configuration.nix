{ config, pkgs, inputs, ... }:

{
  imports = [
    ./hardware-configuration.nix
  ];

  # ─── Boot ────────────────────────────────────────────────────────────────
  boot.loader.systemd-boot.enable = true;
  boot.loader.systemd-boot.configurationLimit = 10;
  boot.loader.efi.canTouchEfiVariables = true;
  # Adjust if you keep the split /efi + /boot layout from the desktop.
  # If the installer mounted the ESP at /boot (the default), delete this line.
  boot.loader.efi.efiSysMountPoint = "/efi";

  # 26.05 ships Linux 6.18 LTS by default, which fully covers the Nitro's
  # Ryzen iGPU and ACPI -- the explicit _latest pin from the 25.11 draft is
  # no longer needed. Uncomment to ride the newest kernel anyway:
  # boot.kernelPackages = pkgs.linuxPackages_latest;

  # btrfs on root: enable the kernel module + scrub timer
  boot.supportedFilesystems = [ "btrfs" ];
  services.btrfs.autoScrub = {
    enable = true;
    interval = "monthly";
    fileSystems = [ "/" ];
  };

  zramSwap = {
    enable = true;
    algorithm = "zstd";
    memoryPercent = 25;
  };

  # ─── Networking ──────────────────────────────────────────────────────────
  networking.hostName = "nitro17";
  networking.networkmanager.enable = true;

  # ─── Locale / time ───────────────────────────────────────────────────────
  # Only keep true if this laptop dual-boots Windows (Nitros ship with it).
  # Set to false if you wiped Windows.
  time.hardwareClockInLocalTime = true;
  time.timeZone = "Asia/Kolkata";

  i18n.defaultLocale = "en_IN";
  i18n.extraLocaleSettings = {
    LC_ADDRESS = "en_IN";
    LC_IDENTIFICATION = "en_IN";
    LC_MEASUREMENT = "en_IN";
    LC_MONETARY = "en_IN";
    LC_NAME = "en_IN";
    LC_NUMERIC = "en_IN";
    LC_PAPER = "en_IN";
    LC_TELEPHONE = "en_IN";
    LC_TIME = "en_IN";
  };

  # ─── Display / desktop ───────────────────────────────────────────────────
  services.displayManager.sddm = {
    enable = true;
    wayland.enable = true;
  };

  programs.hyprland = {
    enable = true;
    package = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.hyprland;
    portalPackage = inputs.hyprland.packages.${pkgs.stdenv.hostPlatform.system}.xdg-desktop-portal-hyprland;
  };

  programs.firejail.enable = true;

  environment.sessionVariables = {
    NIXOS_OZONE_WL = "1";
  };

  services.xserver.xkb.layout = "us";

  nix.settings = {
    experimental-features = [ "nix-command" "flakes" ];
    substituters = [
      "https://cache.nixos.org"
      "https://hyprland.cachix.org"
    ];
    trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="
    ];
  };

  # ─── Graphics: AMD iGPU primary, RTX 4060 as offload-only ────────────────
  #
  # Design: Hyprland (and everything else) renders on the Ryzen 7's Radeon
  # iGPU via the open-source amdgpu/mesa stack. The 4060 stays powered down
  # (D3cold) until you explicitly run something with `nvidia-offload <cmd>`.
  # This sidesteps every Hyprland-on-NVIDIA quirk and gives you laptop-class
  # battery life, while CUDA/NVENC/games remain available on demand.

  hardware.graphics = {
    enable = true;
    enable32Bit = true;   # 32-bit mesa/vulkan for Steam / Wine
  };

  # Loads the proprietary NVIDIA kernel/userspace stack. amdgpu loads
  # automatically from the kernel; it does not need to be listed.
  services.xserver.videoDrivers = [ "nvidia" ];

  hardware.nvidia = {
    # Kernel modesetting is mandatory for Wayland.
    modesetting.enable = true;

    # Ada Lovelace (RTX 40xx) should use the open kernel modules.
    open = true;

    # Runtime PM: lets the dGPU fully power off when idle.
    powerManagement.enable = true;
    # Fine-grained PM is supported on Turing+ and is what actually gets you
    # D3cold on an offload laptop.
    powerManagement.finegrained = true;

    # Dynamic Boost shifts the power budget between CPU and dGPU on
    # supported laptops. The Nitro 17 advertises it; disable if you see
    # nvidia-powerd errors in the journal.
    dynamicBoost.enable = true;

    prime = {
      offload = {
        enable = true;
        enableOffloadCmd = true;  # provides the `nvidia-offload` wrapper
      };

      # ─── FILL THESE IN AFTER FIRST BOOT ───────────────────────────────
      # Run:  lspci | grep -Ei 'vga|3d|display'
      # You'll get something like:
      #   05:00.0 VGA compatible controller: AMD ... (the iGPU)
      #   01:00.0 VGA compatible controller: NVIDIA ... (the 4060)
      # lspci prints HEX. The values below must be DECIMAL, in the form
      # "PCI:bus:device:function". e.g. lspci "0a:00.0" -> "PCI:10:0:0".
      amdgpuBusId = "PCI:5:0:0";    # <-- placeholder, verify
      nvidiaBusId = "PCI:1:0:0";    # <-- placeholder, verify
    };
  };

  # Optional: a boot entry where the dGPU drives everything (external
  # monitors wired to the NVIDIA card, gaming sessions). Shows up in
  # systemd-boot as "nitro17-dgpu-sync". Delete if you don't want it.
  specialisation.dgpu-sync.configuration = {
    hardware.nvidia = {
      prime.offload.enable = pkgs.lib.mkForce false;
      prime.offload.enableOffloadCmd = pkgs.lib.mkForce false;
      prime.sync.enable = true;
      powerManagement.finegrained = pkgs.lib.mkForce false;
    };
  };

  # ─── Power management (laptop) ───────────────────────────────────────────
  # power-profiles-daemon integrates with amd-pstate. Use TLP instead if you
  # want charge thresholds etc. -- but never both at once.
  services.power-profiles-daemon.enable = true;

  # ─── Audio ───────────────────────────────────────────────────────────────
  services.pulseaudio.enable = false;
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    alsa.support32Bit = true;
    pulse.enable = true;
  };

  # ─── Printing ────────────────────────────────────────────────────────────
  services.printing.enable = true;

  # ─── User ────────────────────────────────────────────────────────────────
  users.users.vayne = {
    isNormalUser = true;
    description = "Vayne";
    shell = pkgs.nushell;
    extraGroups = [
      "networkmanager"
      "wheel"
      "podman"
      "video"
    ];
  };

  environment.shells = [ pkgs.nushell ];

  # ─── Containers: Podman only (Docker disabled) ───────────────────────────
  virtualisation.containers.enable = true;
  virtualisation.docker.enable = false;
  virtualisation.podman = {
    enable = true;
    dockerCompat = true;
    dockerSocket.enable = true;
    defaultNetwork.settings.dns_enabled = true;
    autoPrune = {
      enable = true;
      dates = "weekly";
    };
  };

  # NVIDIA GPU passthrough into containers (CUDA workloads via
  # `podman run --device nvidia.com/gpu=all ...`). Replaces the ROCm
  # sandbox plumbing from the desktop config.
  hardware.nvidia-container-toolkit.enable = true;

  # ─── Fonts ───────────────────────────────────────────────────────────────
  fonts = {
    fontconfig.enable = true;
    packages = with pkgs; [
      corefonts
      noto-fonts
      noto-fonts-color-emoji
      nerd-fonts.jetbrains-mono
      nerd-fonts.fira-code
    ];
  };

  # ─── System packages ─────────────────────────────────────────────────────
  environment.systemPackages = with pkgs; [
    # Container tooling
    docker-compose
    podman-compose
    nushell

    # Build essentials
    gnumake
    gcc
    pkg-config

    # Archive / disk
    unzip
    zip
    unrar
    ntfs3g

    # btrfs userspace
    btrfs-progs
    compsize

    # Wayland / Hyprland helpers
    ghostty
    wl-clipboard
    grim
    slurp
    brightnessctl
    polkit_gnome

    # GPU inspection
    pciutils          # lspci -- you need it to fill in the bus IDs above
    vulkan-tools      # vulkaninfo: verify which GPU Hyprland is using
    nvtopPackages.full  # side-by-side AMD + NVIDIA utilization monitor
  ];

  systemd.user.services.polkit-gnome-authentication-agent-1 = {
    description = "polkit-gnome-authentication-agent-1";
    wantedBy = [ "graphical-session.target" ];
    wants = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    serviceConfig = {
      Type = "simple";
      ExecStart = "${pkgs.polkit_gnome}/libexec/polkit-gnome-authentication-agent-1";
      Restart = "on-failure";
      RestartSec = 1;
      TimeoutStopSec = 10;
    };
  };

  # ─── Browser ─────────────────────────────────────────────────────────────
  # Zen is installed and set as default via home-manager (home.nix), using
  # the zen-browser flake input. Firefox removed; re-add
  # `programs.firefox.enable = true;` if you want it as a fallback.

  # ─── Thunar helpers ──────────────────────────────────────────────────────
  programs.thunar = {
    enable = true;
    plugins = with pkgs.xfce; [
      thunar-archive-plugin
      thunar-volman
    ];
  };
  services.gvfs.enable = true;
  services.tumbler.enable = true;

  # ─── Nix housekeeping ────────────────────────────────────────────────────
  nix.gc = {
    automatic = true;
    dates = "weekly";
    options = "--delete-older-than 14d";
  };
  nix.optimise.automatic = true;

  # Fresh install on 26.05, so the stateVersion is 26.05. Rule for later:
  # this value records the release you FIRST installed with and should
  # never be bumped on upgrades.
  system.stateVersion = "26.05";
}
