{
  description = "NixOS System Flake";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";

    home-manager.url = "github:nix-community/home-manager/release-26.05";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    lanzaboote.url = "github:nix-community/lanzaboote/v1.2.0";
    lanzaboote.inputs.nixpkgs.follows = "nixpkgs";

    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";

    nix-flatpak.url = "github:gmodena/nix-flatpak/v0.8.0";

    plasma-manager = {
      url = "github:nix-community/plasma-manager"; # no release-26.05, use trunk
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    nixvim.url = "github:nix-community/nixvim/nixos-26.05";

    opencode = {
      # NOT v2.2.5..v2.3.2 (wrong opencode-node_modules FOD hash upstream; builds verified locally
      # 2026-11-16/23, all mismatch) and NOT v2.4.0, v2.4.2..v2.5.1: builds verified locally
      # (2026-11-30 / 2026-12-14), all ship a wrong nix/hashes.json nodeModules sha256 for x86_64-linux:
      #   v2.4.0 specified 1YrR3eb2… got sdMjb/l8…
      #   v2.4.2 specified LhAICCt8… got RXrwbOwb…
      #   v2.4.3 specified LhAICCt8… got IQmeXlaB…
      #   v2.5.1 specified LhAICCt8… got DnYqeOBQ… (2026-12-14; v2.4.2..v2.5.1 all still specify LhAICCt8…)
      # v2.4.1 is the only tag whose specified hash (sdMjb/l8…) matches its real build, and the
      # newest one that builds. Re-bump once upstream fixes the node_modules hash again.
      url = "github:anomalyco/opencode/v2.4.1";
    };
  };

  outputs = inputs @ {
    self,
    nixpkgs,
    home-manager,
    ...
  }: let
    specialArgs = {inherit inputs self;};
  in {
    # Formatter outputs for `nix fmt`
    formatter.x86_64-linux = nixpkgs.legacyPackages.x86_64-linux.alejandra;

    # Reusable overlays (pure final: prev functions)
    overlays = {
      unstable = import ./overlays/unstable.nix inputs;
      default = self.overlays.unstable;
    };

    nixosConfigurations."hades" = nixpkgs.lib.nixosSystem {
      inherit specialArgs;
      modules = [
        ./hardware/hades.nix
        {networking.hostName = "hades";}
        ./.
      ];
    };
  };
}
