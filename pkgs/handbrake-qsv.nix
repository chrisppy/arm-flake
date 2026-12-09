# SPDX-FileCopyrightText: 2026 Chris Palmer <chris@red-oxide.org>
# SPDX-License-Identifier: MIT

# nixpkgs' HandBrake with Intel Quick Sync Video (qsv_av1, qsv_h265, ...).
# nixpkgs builds HandBrake without QSV: it strips HandBrake's bundled
# contribs, libvpl among them, so --enable-qsv needs nixpkgs' libvpl put
# where HandBrake looks for it. ffmpeg-hb (nixpkgs' ffmpeg_8-full) already
# has QSV, so only HandBrake itself rebuilds.
#
# At run time the libvpl dispatcher loads the GPU runtime (vpl-gpu-rt) from
# /run/opengl-driver/lib, so add it to hardware.graphics.extraPackages.
{
  lib,
  handbrake,
  libvpl,
  libva,
  libdrm,
}:
handbrake.overrideAttrs (old: {
  pname = "handbrake-qsv";

  # QSV on Linux goes through VA-API (libhb includes va/va_drm.h).
  buildInputs = old.buildInputs ++ [
    libvpl
    libva
    libdrm
  ];

  configureFlags = old.configureFlags ++ [ "--enable-qsv" ];

  env = old.env // {
    # libhb includes <mfx.h> from contrib's include/vpl, and HandBrakeCLI
    # gets libvpl through the (removed) contrib module's link flags.
    NIX_CFLAGS_COMPILE = toString [
      (old.env.NIX_CFLAGS_COMPILE or "")
      "-I${lib.getDev libvpl}/include/vpl"
    ];
    NIX_LDFLAGS = toString [
      (old.env.NIX_LDFLAGS or "")
      "-lvpl"
      "-lva"
      "-lva-drm"
    ];
  };

  meta = old.meta // {
    description = "${old.meta.description}, with Intel Quick Sync Video";
    platforms = [ "x86_64-linux" ];
  };
})
