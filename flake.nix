{
  description = "FalkorDB graph database and FalkorDB Browser for Nix and NixOS";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      inherit (nixpkgs) lib;

      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      forAllSystems = f: lib.genAttrs systems (system: f system);

      pkgsFor =
        system:
        import nixpkgs {
          inherit system;
          overlays = [ self.overlays.default ];
          config.allowUnfreePredicate = pkg: lib.getName pkg == "falkordb-browser";
        };
    in
    {
      overlays.default = final: _prev: {
        falkordb = final.callPackage ./pkgs/falkordb/package.nix { };
        falkordb-browser = final.callPackage ./pkgs/falkordb-browser/package.nix { };
      };

      packages = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;
        in
        {
          inherit (pkgs) falkordb falkordb-browser;
          default = pkgs.falkordb;
        }
      );

      nixosModules = {
        falkordb =
          { lib, pkgs, ... }:
          {
            imports = [ ./nixos/modules/services/databases/falkordb.nix ];
            services.falkordb.package = lib.mkDefault self.packages.${pkgs.stdenv.hostPlatform.system}.falkordb;
          };
        default = self.nixosModules.falkordb;
      };

      checks = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;
        in
        {
          inherit (pkgs) falkordb falkordb-browser;
          nixos-test = pkgs.testers.runNixOSTest {
            imports = [ ./nixos/tests/falkordb.nix ];
            defaults.imports = [ self.nixosModules.falkordb ];
          };
        }
      );

      devShells = forAllSystems (
        system:
        let
          pkgs = pkgsFor system;
        in
        {
          default = pkgs.mkShellNoCC {
            packages = with pkgs; [
              nix-update
              nixfmt
              jq
              gh
            ];
          };
        }
      );

      formatter = forAllSystems (system: (pkgsFor system).nixfmt-tree);
    };
}
