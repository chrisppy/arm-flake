# SPDX-FileCopyrightText: 2026 Chris Palmer <chris@red-oxide.org>
# SPDX-License-Identifier: MIT

# services.arm: Automatic Ripping Machine as NixOS services.
#
#   arm-setup.service   writes arm.yaml (Nix settings over what the web UI
#                       saved), abcde.conf and apprise.yaml, as root
#   arm-ui.service      the web UI
#   arm-rip@srN.service one rip, started by udev when a disc goes in
#
# ARM keeps everything under dataDir, which is also the arm user's home
# (MakeMKV keeps its settings and key in ~/.MakeMKV).
{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.arm;
  yaml = pkgs.formats.yaml { };
  share = "${cfg.package}/share/arm";

  configDir = "${cfg.dataDir}/config";
  configFile = "${configDir}/arm.yaml";

  settingsFile = yaml.generate "arm-settings.yaml" cfg.settings;

  # Merges, in order: ARM's template (only when there's no arm.yaml yet), the
  # arm.yaml the web UI saved, settings, then secretsFile. ARM adds any keys
  # a new version introduces itself, from its template, when it loads.
  setup =
    pkgs.writers.writePython3 "arm-setup"
      {
        libraries = [ pkgs.python3Packages.pyyaml ];
      }
      ''
        import os
        import shutil
        import sys

        import yaml

        config_file, settings_file, secrets_file, template = sys.argv[1:5]

        if not os.path.exists(config_file):
            shutil.copy(template, config_file)
        with open(config_file) as f:
            config = yaml.safe_load(f) or {}
        for extra in (settings_file, secrets_file):
            if extra:
                with open(extra) as f:
                    config.update(yaml.safe_load(f) or {})
        with open(config_file, "w") as f:
            yaml.safe_dump(config, f, sort_keys=False)
      '';

  setupScript = pkgs.writeShellScript "arm-setup" ''
    set -euo pipefail
    install -d -o ${cfg.user} -g ${cfg.group} -m 0750 ${configDir}

    ${setup} ${configFile} ${settingsFile} ${
      if cfg.secretsFile == null then "''" else lib.escapeShellArg cfg.secretsFile
    } ${share}/setup/arm.yaml

    # CD rips: abcde reads its output folder from abcde.conf.
    if [ ! -e ${configDir}/abcde.conf ]; then
      cp ${share}/setup/.abcde.conf ${configDir}/abcde.conf
    fi
    sed -i 's|^OUTPUTDIR=.*|OUTPUTDIR="${cfg.musicDir}/"|' ${configDir}/abcde.conf

    if [ ! -e ${configDir}/apprise.yaml ]; then
      cp ${share}/setup/apprise.yaml ${configDir}/apprise.yaml
    fi

    chown ${cfg.user}:${cfg.group} ${configDir}/*
    chmod 0640 ${configDir}/*
  '';

  serviceEnv = {
    ARM_CONFIG_FILE = configFile;
    HOME = cfg.dataDir;
  };

  # setuid mount (ARM mounts discs as its own user) and MakeMKV, ahead of the
  # package's own tools.
  servicePath = [
    "/run/wrappers"
    cfg.makemkvPackage
  ];

  mediaDir = "${cfg.dataDir}/media";
in
{
  options.services.arm = {
    enable = lib.mkEnableOption "Automatic Ripping Machine";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ../pkgs/arm.nix { handbrake = cfg.handbrakePackage; };
      defaultText = lib.literalExpression "arm-flake's ARM, with handbrakePackage";
      description = "ARM to run.";
    };

    handbrakePackage = lib.mkOption {
      type = lib.types.package;
      default =
        if pkgs.stdenv.hostPlatform.isx86_64 then
          pkgs.callPackage ../pkgs/handbrake-qsv.nix { }
        else
          pkgs.handbrake;
      defaultText = lib.literalExpression "HandBrake with Intel QSV on x86_64, else pkgs.handbrake";
      description = ''
        HandBrake for ARM's transcodes. The default builds nixpkgs' HandBrake
        with Intel Quick Sync Video. QSV also needs the GPU runtime:
        `hardware.graphics.extraPackages = [ pkgs.vpl-gpu-rt ]`.
      '';
    };

    makemkvPackage = lib.mkOption {
      type = lib.types.package;
      default = pkgs.makemkv;
      defaultText = lib.literalExpression "pkgs.makemkv";
      description = "MakeMKV (unfree) for ripping DVDs and Blu-rays.";
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = "arm";
      description = "User ARM runs as. Created if left as `arm`.";
    };

    group = lib.mkOption {
      type = lib.types.str;
      default = "arm";
      description = "Group ARM runs as. Created if left as `arm`.";
    };

    dataDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/arm";
      description = "ARM's home: config, database, logs, rips in progress.";
    };

    drives = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "sr0" ];
      description = "Optical drives ARM watches, by kernel name.";
    };

    musicDir = lib.mkOption {
      type = lib.types.str;
      default = "${cfg.dataDir}/music";
      defaultText = lib.literalExpression ''"''${dataDir}/music"'';
      description = "Where ripped CDs go (abcde's OUTPUTDIR).";
    };

    completedDirs = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        movies = "/mnt/media/Movies";
        tv = "/mnt/media/TV Shows";
      };
      description = ''
        Library folders for finished rips. ARM files each job under
        COMPLETED_PATH in `movies`, `tv` or `unidentified`; each entry here
        makes that subfolder a symlink to the given folder.
      '';
    };

    settings = lib.mkOption {
      inherit (yaml) type;
      default = { };
      example = {
        METADATA_PROVIDER = "omdb";
        HB_ARGS_BD = "--subtitle scan -F -e qsv_av1 -q 28";
      };
      description = ''
        arm.yaml settings (see ARM's setup/arm.yaml). They're applied over
        whatever the web UI saved each time ARM starts, so settings set here
        win; anything not set here stays editable in the UI. Paths default
        to folders under dataDir.
      '';
    };

    secretsFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "/run/secrets/arm.yaml";
      description = ''
        YAML file of further settings, such as OMDB_API_KEY or
        TMDB_API_KEY, applied after settings. Read as root, so it can come
        from sops-nix or agenix.
      '';
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Open the web UI's port (settings.WEBSERVER_PORT).";
    };
  };

  config = lib.mkIf cfg.enable {
    services.arm.settings = lib.mapAttrs (_: lib.mkDefault) {
      INSTALLPATH = "${share}/";
      RAW_PATH = "${mediaDir}/raw/";
      TRANSCODE_PATH = "${mediaDir}/transcode/";
      COMPLETED_PATH = "${mediaDir}/completed/";
      LOGPATH = "${cfg.dataDir}/logs/";
      DBFILE = "${cfg.dataDir}/db/arm.db";
      ABCDE_CONFIG_FILE = "${configDir}/abcde.conf";
      APPRISE = "${configDir}/apprise.yaml";
      WEBSERVER_IP = "0.0.0.0";
      WEBSERVER_PORT = 8080;
    };

    users.users = lib.mkIf (cfg.user == "arm") {
      arm = {
        isSystemUser = true;
        inherit (cfg) group;
        home = cfg.dataDir;
        # cdrom: the drives (sr*, sg*); video and render: the GPU.
        extraGroups = [
          "cdrom"
          "video"
          "render"
        ];
      };
    };
    users.groups = lib.mkIf (cfg.group == "arm") { arm = { }; };

    # MakeMKV reaches drives through /dev/sg*.
    boot.kernelModules = [ "sg" ];

    # ARM mounts a disc as its own user to read its label and files, at
    # /mnt/dev/<drive> like its container does.
    fileSystems = lib.listToAttrs (
      map (drive: {
        name = "/mnt/dev/${drive}";
        value = {
          device = "/dev/${drive}";
          fsType = "udf,iso9660";
          options = [
            "noauto"
            "users"
            "ro"
            "utf8"
          ];
        };
      }) cfg.drives
    );

    systemd.tmpfiles.settings.arm =
      let
        dir = {
          d = {
            inherit (cfg) user group;
            mode = "0750";
          };
        };
      in
      lib.genAttrs [
        cfg.dataDir
        "${cfg.dataDir}/db"
        "${cfg.dataDir}/logs"
        "${cfg.dataDir}/logs/progress"
        mediaDir
        "${mediaDir}/raw"
        "${mediaDir}/transcode"
        "${mediaDir}/completed"
      ] (_: dir)
      // lib.optionalAttrs (lib.hasPrefix "${cfg.dataDir}/" cfg.musicDir) {
        ${cfg.musicDir} = dir;
      }
      // lib.mapAttrs' (
        name: target: lib.nameValuePair "${mediaDir}/completed/${name}" { "L+".argument = target; }
      ) cfg.completedDirs
      // lib.genAttrs (map (drive: "/mnt/dev/${drive}") cfg.drives) (_: {
        d.mode = "0755";
      });

    # A disc going in is a `change` on the drive with media present. The
    # template is a no-op while that drive's rip is still running.
    services.udev.extraRules = lib.concatMapStrings (drive: ''
      ACTION=="change", SUBSYSTEM=="block", KERNEL=="${drive}", ENV{ID_CDROM_MEDIA}=="1", RUN+="${config.systemd.package}/bin/systemctl --no-block start arm-rip@${drive}.service"
    '') cfg.drives;

    systemd.services = {
      arm-setup = {
        description = "Automatic Ripping Machine config";
        after = [ "systemd-tmpfiles-setup.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = setupScript;
        };
        restartTriggers = [
          settingsFile
          cfg.package
        ];
      };

      arm-ui = {
        description = "Automatic Ripping Machine web UI";
        wantedBy = [ "multi-user.target" ];
        requires = [ "arm-setup.service" ];
        after = [
          "arm-setup.service"
          "network-online.target"
        ];
        wants = [ "network-online.target" ];
        restartTriggers = [ settingsFile ];
        environment = serviceEnv;
        path = servicePath;
        serviceConfig = {
          User = cfg.user;
          Group = cfg.group;
          WorkingDirectory = cfg.dataDir;
          ExecStart = lib.getExe' cfg.package "arm-ui";
          Restart = "always";
          RestartSec = 3;
          KillSignal = "SIGTERM";
        };
      };

      "arm-rip@" = {
        description = "Automatic Ripping Machine: rip the disc in %i";
        # The UI creates and migrates ARM's database.
        requires = [ "arm-setup.service" ];
        wants = [ "arm-ui.service" ];
        after = [
          "arm-setup.service"
          "arm-ui.service"
        ];
        environment = serviceEnv;
        path = servicePath;
        serviceConfig = {
          Type = "exec";
          User = cfg.user;
          Group = cfg.group;
          WorkingDirectory = cfg.dataDir;
          ExecStart = "${lib.getExe' cfg.package "arm-ripper"} -d %i";
          # A Blu-ray rip and transcode takes hours.
          TimeoutStartSec = "infinity";
          Nice = 5;
        };
      };
    };

    networking.firewall.allowedTCPPorts = lib.mkIf cfg.openFirewall [ cfg.settings.WEBSERVER_PORT ];
  };
}
