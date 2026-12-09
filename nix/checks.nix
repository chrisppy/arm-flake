# SPDX-FileCopyrightText: 2026 Chris Palmer <chris@red-oxide.org>
# SPDX-License-Identifier: MIT

# handbrake-qsv is checked by how it's linked (CI has no GPU, and HandBrake
# only lists QSV encoders when it finds one). The module runs in a VM, with a
# stand-in MakeMKV so the checks never build or cache unfree software.
{ self, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      config,
      ...
    }:
    let
      arm = config.packages.automatic-ripping-machine;
      # ARMInfo is the first thing a rip builds; run it as the ripper would.
      armInfo = pkgs.writeShellScript "arm-info-check" ''
        cd /var/lib/arm
        export ARM_CONFIG_FILE=/var/lib/arm/config/arm.yaml HOME=/var/lib/arm
        export PYTHONPATH=${arm}/share/arm
        exec ${arm.passthru.python.interpreter} ${pkgs.writeText "arm-info-check.py" ''
          import arm.config.config as cfg
          from arm.ripper.ARMInfo import ARMInfo

          info = ARMInfo(cfg.arm_config["INSTALLPATH"], cfg.arm_config["DBFILE"])
          assert info.git_branch == "${arm.version}", info.git_branch
        ''}
      '';
    in
    {
      checks = {
        reuse = pkgs.runCommand "arm-flake-reuse-lint" { nativeBuildInputs = [ pkgs.reuse ]; } ''
          cd ${self}
          reuse lint
          touch $out
        '';
      }
      // lib.optionalAttrs pkgs.stdenv.hostPlatform.isx86_64 {
        handbrake-qsv =
          pkgs.runCommand "arm-flake-handbrake-qsv-check"
            {
              nativeBuildInputs = [
                pkgs.binutils
                config.packages.handbrake-qsv
              ];
            }
            ''
              readelf -d ${lib.getExe config.packages.handbrake-qsv} | grep -q 'libvpl'
              # Built with QSV, HandBrake probes for it on start and logs
              # "qsv: ..." (here: not available). Without, there's no probe.
              HOME=$TMPDIR HandBrakeCLI --help 2>&1 | grep -q 'qsv: '
              touch $out
            '';

        module = pkgs.testers.runNixOSTest {
          name = "arm";
          nodes.machine = {
            imports = [ self.nixosModules.default ];
            services.arm = {
              enable = true;
              package = config.packages.automatic-ripping-machine;
              makemkvPackage = pkgs.writeShellScriptBin "makemkvcon" "exit 0";
              settings = {
                METADATA_PROVIDER = "tmdb";
                # So the test can open pages that need a login.
                DISABLE_LOGIN = true;
              };
              secretsFile = "/etc/arm-secrets.yaml";
              completedDirs.movies = "/srv/Movies";
            };
            environment.etc."arm-secrets.yaml".text = "TMDB_API_KEY: secret-key\n";
            virtualisation.memorySize = 1024;
          };
          testScript = ''
            machine.wait_for_unit("arm-ui.service")
            machine.wait_for_open_port(8080)

            # The UI is up, and created and migrated its database.
            machine.succeed("curl -fsSL -o /tmp/login.html http://localhost:8080/login")
            machine.succeed("grep -qi 'arm' /tmp/login.html")
            machine.succeed("test -s /var/lib/arm/db/arm.db")

            # The settings page (which once asked a missing git for a hash).
            machine.succeed("curl -fsSL -o /tmp/settings.html http://localhost:8080/settings")
            machine.succeed("grep -qi 'ripper' /tmp/settings.html")

            # Settings and secrets landed in arm.yaml, over ARM's template.
            # (ARM rewrites the file with its comments and quotes strings.)
            config = machine.succeed("cat /var/lib/arm/config/arm.yaml")
            assert 'METADATA_PROVIDER: "tmdb"' in config, config
            assert 'TMDB_API_KEY: "secret-key"' in config, config
            assert 'RAW_PATH: "/var/lib/arm/media/raw/"' in config, config
            machine.succeed("grep -q '^OUTPUTDIR=\"/var/lib/arm/music/\"' /var/lib/arm/config/abcde.conf")

            # Library folders are symlinks under COMPLETED_PATH.
            machine.succeed("test \"$(readlink /var/lib/arm/media/completed/movies)\" = /srv/Movies")

            # What the ripper does first: read its config and the install's
            # version info (once a `git log` that crashed it).
            machine.succeed("su -s /bin/sh arm -c ${armInfo}")

            # The ripper imports and reads its config as the arm user.
            machine.succeed(
                "su -s /bin/sh arm -c 'ARM_CONFIG_FILE=/var/lib/arm/config/arm.yaml HOME=/var/lib/arm "
                "${lib.getExe' config.packages.automatic-ripping-machine "arm-ripper"} --help'"
            )
          '';
        };
      };
    };
}
