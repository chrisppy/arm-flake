<!--
SPDX-FileCopyrightText: 2026 Chris Palmer <chris@red-oxide.org>
SPDX-License-Identifier: MIT
-->

# arm-flake

> [!IMPORTANT]
> **Archived.** I replaced ARM with [linedrive](https://github.com/red-oxide/linedrive),
> my own disc ripper: nothing is ripped until you approve what each title becomes,
> and it tells TV episodes apart, which ARM couldn't. This flake still builds at
> its last pins but gets no more updates.

[Automatic Ripping Machine](https://github.com/automatic-ripping-machine/automatic-ripping-machine)
(ARM) on NixOS, without its container: a package, nixpkgs' HandBrake built with
Intel Quick Sync Video, and a NixOS module.

ARM's container is Ubuntu 22.04, whose Intel media stack can't drive newer
GPUs such as Arc B-series (Battlemage). Natively, ARM gets the system's
drivers, so HandBrake can encode with `qsv_av1` and friends.

## Using it

```nix
{
  imports = [ arm-flake.nixosModules.default ];

  services.arm = {
    enable = true;
    drives = [ "sr0" ];
    settings = {
      METADATA_PROVIDER = "omdb";
      HB_ARGS_DVD = "--subtitle scan -F -e qsv_av1 -q 30";
      HB_ARGS_BD = "--subtitle scan -F --subtitle-burned --audio-lang-list eng --all-audio -e qsv_av1 -q 28";
    };
    secretsFile = "/run/secrets/arm.yaml"; # OMDB_API_KEY: ...
    completedDirs = {
      movies = "/mnt/media/Movies";
      tv = "/mnt/media/TV Shows";
    };
  };

  # QSV's GPU runtime, and MakeMKV is unfree.
  hardware.graphics.extraPackages = [ pkgs.vpl-gpu-rt ];
  nixpkgs.config.allowUnfreePredicate = pkg: lib.getName pkg == "makemkv";
}
```

The web UI is on port 8080. `settings` are written into ARM's `arm.yaml` each
time it starts, over what the UI saved; anything not set in Nix stays editable
in the UI.

| Service | What it does |
| --------------------- | ------------------------------------------------------------- |
| `arm-setup.service` | Writes `arm.yaml`, `abcde.conf` and `apprise.yaml` |
| `arm-ui.service` | The web UI |
| `arm-rip@srN.service` | One rip, started by udev when a disc goes into drive `srN` |

Everything lives under `/var/lib/arm` (`dataDir`), which is also the `arm`
user's home, so MakeMKV's key is in `/var/lib/arm/.MakeMKV`.

### HandBrake

The module builds `handbrake-qsv` with the system's nixpkgs, so it compiles
HandBrake (not its FFmpeg) after each nixpkgs update. To reuse this flake's
build instead, set `services.arm.handbrakePackage = arm-flake.packages.x86_64-linux.handbrake-qsv`.

## Working on it

```sh
just          # list the recipes
just build    # nix build .#automatic-ripping-machine
just check    # nix flake check: HandBrake's QSV, the module in a VM, reuse lint
just update   # tack update
```

## License

MIT. ARM itself is MIT; MakeMKV is unfree and never built or cached here.
