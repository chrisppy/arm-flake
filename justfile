# SPDX-FileCopyrightText: 2026 Chris Palmer <chris@red-oxide.org>
# SPDX-License-Identifier: MIT

set dotenv-load := false

dev := if env("IN_NIX_SHELL", "") == "" { "nix develop --command " } else { "" }

# List available recipes
default:
    @just --list

# Build ARM (and HandBrake with QSV, which it uses)
build:
    nix build .#automatic-ripping-machine

# Build HandBrake with QSV on its own
handbrake:
    nix build .#handbrake-qsv

# Run the flake checks: HandBrake's QSV, the module in a VM, reuse lint
check:
    nix flake check

# Format everything
fmt:
    nix fmt

# Update the pins (tack): all, or the ones named
update *names:
    {{ dev }}tack update {{ names }}
