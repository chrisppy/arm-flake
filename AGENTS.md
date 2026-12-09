<!--
SPDX-FileCopyrightText: 2026 Chris Palmer <chris@red-oxide.org>
SPDX-License-Identifier: MIT
-->

# AGENTS.md

## Layout

- `pkgs/arm.nix`: ARM, installed to `share/arm` (its INSTALLPATH), with
  `arm-ui` and `arm-ripper` wrappers
- `pkgs/handbrake-qsv.nix`: nixpkgs' HandBrake with `--enable-qsv`
- `pkgs/pydvdid.nix`: a Python dependency missing from nixpkgs; `pkgs/flask-wtf.nix`:
  an older Flask-WTF for while nixpkgs marks its own broken
- `modules/nixos.nix`: `services.arm`
- `nix/`: flake parts, loaded through devfmt's `mkFlake` and `importTree`
- `.tack/`: every pin (the flake has no inputs). `pins.toml` is ours;
  `default.nix` and `pins.lock.json` are written by tack, don't edit them

## Rules

- Never build, wrap in or cache MakeMKV (unfree): the module adds it to the
  services' PATH, and checks use a stand-in.
- Patch ARM with `substituteInPlace --replace-fail` in `postPatch`, so an ARM
  update that moves the code fails loudly.
- Checks run the module in a VM; keep them working without a GPU or a drive.
- Formatting fixes go in red-oxide/devfmt, not per-repo overrides.
- Add and move pins with `tack add` / `tack update`, never by adding flake
  inputs.
- Every file needs an SPDX header (or an entry in REUSE.toml).
