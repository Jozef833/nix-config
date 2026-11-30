{
  flake.modules.homeManager.workstation =
    {
      config,
      inputs,
      lib,
      osConfig,
      pkgs,
      ...
    }:
    let
      nameOf = p: p.pname or (lib.getName p);

      # A stock NixOS-WSL system and an empty Home Manager config, from the same inputs as this one.
      baselineSystem = inputs.nixpkgs.lib.nixosSystem {
        inherit (pkgs.stdenv.hostPlatform) system;
        modules = [
          inputs.nixos-wsl.nixosModules.default
          {
            system.stateVersion = osConfig.system.stateVersion;
            wsl.enable = true;
          }
        ];
      };
      baselineHome = inputs.home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules = [
          {
            home = {
              inherit (config.home) homeDirectory stateVersion username;
            };
          }
        ];
      };
      baselineNames = map nameOf (
        baselineSystem.config.environment.systemPackages ++ baselineHome.config.home.packages
      );
      addedPackages = lib.filter (p: !lib.elem (nameOf p) baselineNames) (
        osConfig.environment.systemPackages ++ config.home.packages
      );

      context =
        pkgs.runCommand "agent-context.md"
          {
            text = config.my.agentContext;
            passAsFile = [ "text" ];
          }
          ''
            commands=$(
              for p in ${lib.escapeShellArgs (map lib.getBin addedPackages)}; do
                if [ -d "$p/bin" ]; then ls "$p/bin"; fi
              done | sort -u | sed 's/.*/`&`/' | paste -sd, - | sed 's/,/, /g'
            )
            substitute "$textPath" "$out" --replace-fail @globalCommands@ "$commands"
          '';
    in
    {
      options.my.agentContext = lib.mkOption {
        type = lib.types.lines;
        default = "";
        description = "Always-loaded environment facts for coding agents. Features append lines under the services heading.";
      };

      config = {
        my.agentContext = lib.mkBefore ''
          # Working environment

          This machine is NixOS running in WSL2 on a Windows host.

          - Outside a dev shell, Linux commands on PATH come from a default NixOS-WSL install (NixOS
            `environment.corePackages` and `environment.defaultPackages`, plus enabled modules such as `nix`, `sudo`
            and `openssh`) and from these, added by ~/nix-config: @globalCommands@.
          - For any other tool, start with `nix shell nixpkgs#<pkg> --command <cmd>` rather than a bare command, e.g.
            `nix shell nixpkgs#python3 --command python3 script.py`. If a tool is the best fit, use it this way rather
            than settling for an alternative. Only change ~/nix-config when a tool is needed permanently, and ask the
            user first.
          - For Python with libraries, build one environment:
            `nix shell --impure --expr 'let pkgs = (builtins.getFlake "nixpkgs").legacyPackages.''${builtins.currentSystem}; in pkgs.python3.withPackages (ps: [ ps.requests ])' --command python ...`
          - Repositories with their own dev shell should use it, which your shell might not have loaded.
            Check what it provides and run its tools through it. Use nixpkgs only for tools it lacks.
          - The Windows filesystem is fully accessible: C: is at `/mnt/c` (user profile
            `/mnt/c/Users/Jozef.Porubcin`), and other drives and network shares are under `/mnt`. It's slower than the
            Linux filesystem.
          - Windows programs on PATH run directly (`powershell.exe`, `cmd.exe`). `docker` and `npm` resolve to
            Windows programs; `podman` is the Linux container runtime. `xdg-open` opens URLs in the Windows browser.
          - Don't print secrets from `/run/secrets` or CLI credential files.

          ## Configured services
        '';

        programs.github-copilot-cli.context = context;

        # The Claude Code and OpenCode modules take only inline text or a literal path as context.
        home.file = lib.mkIf config.programs.claude-code.enable {
          "${config.programs.claude-code.configDir}/CLAUDE.md".source = context;
        };
        xdg.configFile = lib.mkIf config.programs.opencode.enable {
          "opencode/AGENTS.md".source = context;
        };
      };
    };
}
