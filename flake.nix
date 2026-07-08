{
  description = "Nitro17 laptop system";

  inputs = {
    # 26.05 "Yarara" -- current stable. 25.11 hit end-of-life on
    # 2026-06-30, so staying there was never an option.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

    home-manager = {
      url = "github:nix-community/home-manager/release-26.05";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Hyprland from upstream. hyprland.cachix.org (configuration.nix)
    # provides prebuilt binaries so you don't compile it locally.
    hyprland.url = "github:hyprwm/Hyprland";

    # Zen browser is NOT in nixpkgs; this is the maintained community flake.
    # Deliberately NOT setting inputs.nixpkgs.follows: Zen tracks the latest
    # Firefox and its packaging expects nixpkgs-unstable libraries. Letting
    # it use its own locked nixpkgs costs some disk but avoids breakage on
    # your stable pin.
    zen-browser.url = "github:0xc000022070/zen-browser-flake";
  };

  outputs = { nixpkgs, home-manager, hyprland, zen-browser, ... }@inputs:
  let
    system = "x86_64-linux";
  in
  {
    nixosConfigurations.nitro17 = nixpkgs.lib.nixosSystem {
      inherit system;
      specialArgs = { inherit inputs; };

      modules = [
        ./configuration.nix

        {
          # Required: the proprietary NVIDIA userspace driver is unfree.
          nixpkgs.config.allowUnfree = true;
        }

        home-manager.nixosModules.home-manager
        {
          home-manager.useGlobalPkgs = true;
          home-manager.useUserPackages = true;
          home-manager.extraSpecialArgs = { inherit inputs; };
          home-manager.users.vayne = import ./home.nix;
        }
      ];
    };
  };
}
