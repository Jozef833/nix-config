{
  description = "agent-policy development shell";

  inputs = {
    flake-parts.url = "github:hercules-ci/flake-parts";
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "x86_64-linux"
      ];

      perSystem =
        { pkgs, ... }:
        {
          # go.mod's go directive is a minimum, so nixpkgs' default toolchain satisfies it.
          devShells.default = pkgs.mkShell {
            packages = with pkgs; [
              go
              gopls
            ];
          };

          formatter = pkgs.nixfmt;
        };
    };
}
