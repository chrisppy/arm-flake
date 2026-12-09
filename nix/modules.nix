# SPDX-FileCopyrightText: 2026 Chris Palmer <chris@red-oxide.org>
# SPDX-License-Identifier: MIT

# Exports the module. It lives in ../modules because devfmt loads every file
# in this directory as a flake-parts module.
_: {
  flake.nixosModules = rec {
    arm = ../modules/nixos.nix;
    default = arm;
  };
}
