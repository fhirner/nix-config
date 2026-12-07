{
  description = "Darwin configuration";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-darwin.url = "github:nix-darwin/nix-darwin";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";
    nix-homebrew.url = "github:zhaofengli/nix-homebrew";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };
    homebrew-jackielii = {
      url = "github:jackielii/homebrew-tap";
      flake = false;
    };
    homebrew-sofka = {
      url = "github:nklmilojevic/homebrew-sofka";
      flake = false;
    };
    homebrew-orca = {
      url = "github:stablyai/homebrew-orca";
      flake = false;
    };
  };

  outputs =
    inputs@{
      self,
      home-manager,
      nix-darwin,
      nix-homebrew,
      nixpkgs,
      ...
    }:
    let
      system = "aarch64-darwin";

      # every `homebrew-*` input becomes a tap named "<owner>/<repo>", taken from flake.lock
      lock = builtins.fromJSON (builtins.readFile ./flake.lock);
      homebrewTaps = builtins.listToAttrs (
        map (
          name:
          let
            src = lock.nodes.${lock.nodes.root.inputs.${name}}.original;
          in
          {
            name = "${src.owner}/${src.repo}";
            value = inputs.${name};
          }
        ) (builtins.filter (nixpkgs.lib.hasPrefix "homebrew-") (builtins.attrNames inputs))
      );

      # shared modules live in ./darwin and ./home, host-specific ones in ./hosts/<hostname>
      mkDarwin =
        {
          hostname,
          user ? "fh",
        }:
        let
          vars = { inherit user hostname; };
        in
        nix-darwin.lib.darwinSystem {
          inherit system;
          specialArgs = {
            inherit inputs;
            inherit vars;
          };
          modules = [
            ./darwin
            ./hosts/${hostname}
            (
              { pkgs, ... }:
              {
                nixpkgs = {
                  config.allowUnfree = true;
                  hostPlatform = "aarch64-darwin";
                };

                system = {
                  stateVersion = 6;
                  primaryUser = vars.user;
                  configurationRevision = self.rev or self.dirtyRev or null;
                };

                users.knownUsers = [ vars.user ];
                users.users.${vars.user} = {
                  name = vars.user;
                  uid = 501;
                  home = "/Users/${vars.user}";
                  shell = pkgs.fish;
                };

                networking = {
                  computerName = vars.hostname;
                  hostName = vars.hostname;
                  localHostName = vars.hostname;
                };

                nix = {
                  settings.experimental-features = "nix-command flakes";
                  nixPath = [ "nixpkgs=${inputs.nixpkgs}" ];
                };
              }
            )
            nix-homebrew.darwinModules.nix-homebrew
            {
              nix-homebrew = {
                enable = true;
                user = vars.user;

                taps = homebrewTaps;
                mutableTaps = false;
              };
            }
            home-manager.darwinModules.home-manager
            {
              home-manager = {
                useGlobalPkgs = true;
                useUserPackages = true;
                extraSpecialArgs = { inherit inputs; };
                users.${vars.user} =
                  { ... }:
                  {
                    imports = [ ./home ];
                    home.stateVersion = "25.05";
                  };
                backupFileExtension = "backup-before-hm";
              };
            }
          ];
        };
    in
    {
      formatter.${system} = nixpkgs.legacyPackages.${system}.nixfmt;

      darwinConfigurations = {
        fh-workmac = mkDarwin { hostname = "fh-workmac"; };
        fh-mac = mkDarwin { hostname = "fh-mac"; };
      };
    };
}
