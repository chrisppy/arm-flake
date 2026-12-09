# SPDX-FileCopyrightText: 2026 Chris Palmer <chris@red-oxide.org>
# SPDX-License-Identifier: MIT

# The packages three ways: per system (packages.<system>.*), as an overlay
# (pkgs.automatic-ripping-machine, pkgs.handbrake-qsv), and in the module,
# which builds them with the system's own pkgs.
_:
let
  packages = pkgs: rec {
    handbrake-qsv = pkgs.callPackage ../pkgs/handbrake-qsv.nix { };
    automatic-ripping-machine = pkgs.callPackage ../pkgs/arm.nix {
      handbrake = if pkgs.stdenv.hostPlatform.isx86_64 then handbrake-qsv else pkgs.handbrake;
    };
  };
in
{
  flake.overlays.default = final: _: packages final;

  perSystem =
    { pkgs, ... }:
    {
      packages = rec {
        inherit (packages pkgs) automatic-ripping-machine;
        default = automatic-ripping-machine;
      }
      // pkgs.lib.optionalAttrs pkgs.stdenv.hostPlatform.isx86_64 {
        inherit (packages pkgs) handbrake-qsv;
      };
    };
}
