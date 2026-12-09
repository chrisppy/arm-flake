# SPDX-FileCopyrightText: 2026 Chris Palmer <chris@red-oxide.org>
# SPDX-License-Identifier: MIT

{
  description = "arm-flake: Automatic Ripping Machine on Nix (a package, HandBrake with Intel QSV, and a NixOS module)";

  # No flake inputs: everything is pinned with tack in .tack/pins.toml
  # (`tack update` to move pins, `tack add` to add one). Using this flake
  # doesn't need tack; the resolver in .tack/default.nix reads the lock.
  #
  # The packages and the module build with the caller's pkgs, so this
  # flake's own nixpkgs only matters for its checks and `nix build`.
  outputs =
    { self, ... }@args:
    let
      pins = (import ./.tack) { overrides = args.tackOverrides or { }; };
      # What devfmt's mkFlake (flake-parts) expects: flake-style inputs and self.
      inputs =
        removeAttrs pins [
          "__functor"
          "_meta"
          "_patched"
        ]
        // {
          inherit self;
        };
    in
    inputs.devfmt.lib.mkFlake { inherit inputs; } {
      imports = [
        (inputs.devfmt.lib.importTree ./nix)
      ];
    };
}
