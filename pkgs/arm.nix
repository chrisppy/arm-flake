# SPDX-FileCopyrightText: 2026 Chris Palmer <chris@red-oxide.org>
# SPDX-License-Identifier: MIT

# Automatic Ripping Machine, laid out the way it expects to run from
# /opt/arm (INSTALLPATH), with two entry points:
#
#   arm-ui      the web UI (runui.py)
#   arm-ripper  one rip, `arm-ripper -d sr0` (ripper/main.py)
#
# Everything else ARM expects is a setting in arm.yaml, which the NixOS
# module writes. ARM_CONFIG_FILE says where that is.
#
# MakeMKV is unfree, so it isn't on these wrappers' PATH: the NixOS module
# adds it to the services, which keeps this package redistributable. The
# tools here are appended to PATH, not prepended, so the service's PATH
# wins: ARM mounts discs as its own user, which needs NixOS's setuid
# `mount` from /run/wrappers/bin, not util-linux's.
{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  makeWrapper,
  python3,
  # Tools ARM runs by name.
  handbrake,
  ffmpeg,
  abcde,
  lsdvd,
  util-linux,
  coreutils,
  findutils,
  gnugrep,
  gnused,
  curl,
  bash,
}:
let
  python = python3.withPackages (
    ps:
    let
      pydvdid = ps.callPackage ./pydvdid.nix { };
      # Flask-WTF 1.3 needs WTForms 3.3; until nixpkgs has both, it's
      # marked broken, so use 1.2.2 (ARM itself pins 1.1.1).
      flask-wtf =
        if ps.flask-wtf.meta.broken or false then
          ps.flask-wtf.overridePythonAttrs {
            version = "1.2.2";
            src = ps.fetchPypi {
              pname = "flask_wtf";
              version = "1.2.2";
              hash = "sha256-edLuHkNs9XC8y32RZTP6GHV6LxjCkKzP+rG5oLaEZms=";
            };
            meta = ps.flask-wtf.meta // {
              broken = false;
            };
            doCheck = false;
          }
        else
          ps.flask-wtf;
    in
    with ps;
    [
      alembic
      apprise
      bcrypt
      colorama
      discid
      flask
      flask-cors
      flask-login
      flask-migrate
      flask-sqlalchemy
      flask-wtf
      markdown
      musicbrainzngs
      netifaces
      prettytable
      psutil
      pydvdid
      pyudev
      pyyaml
      requests
      sqlalchemy
      waitress
      werkzeug
      wtforms
      xmltodict
    ]
  );

  path = lib.makeBinPath [
    handbrake
    ffmpeg
    abcde
    lsdvd
    util-linux # eject, mount
    coreutils
    findutils
    gnugrep
    gnused
    curl
    bash
  ];
in
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "automatic-ripping-machine";
  version = "2.24.4";

  src = fetchFromGitHub {
    owner = "automatic-ripping-machine";
    repo = "automatic-ripping-machine";
    tag = finalAttrs.version;
    hash = "sha256-P6+AuQXN9iDMX/ksB+DgViO1dMxXyvNjaWrL/8NxkVQ=";
  };

  nativeBuildInputs = [ makeWrapper ];

  dontConfigure = true;
  dontBuild = true;

  postPatch = ''
    # MakeMKV's settings live in the ARM user's home, wherever that is.
    substituteInPlace arm/ripper/makemkv.py \
      --replace-fail 'settings_file = "/home/arm/.MakeMKV/settings.conf"' \
                     'settings_file = os.path.expanduser("~/.MakeMKV/settings.conf")'
    substituteInPlace scripts/update_key.sh \
      --replace-fail 'MAKEMKV_DIR="/home/arm/.MakeMKV"' 'MAKEMKV_DIR="$HOME/.MakeMKV"' \
      --replace-fail '/home/arm/.MakeMKV/settings.conf' '"$SETTINGS_FILE"' \
      --replace-fail 'chown arm:arm "$MAKEMKV_DIR"' ':' \
      --replace-fail 'chown arm:arm "$SETTINGS_FILE"' ':'
    patchShebangs scripts
  '';

  installPhase = ''
    runHook preInstall

    share=$out/share/arm
    mkdir -p $share $out/bin
    cp -r arm scripts setup VERSION $share/

    makeWrapper ${python.interpreter} $out/bin/arm-ui \
      --add-flags $share/arm/runui.py \
      --suffix PATH : ${path} \
      --prefix PYTHONPATH : $share
    makeWrapper ${python.interpreter} $out/bin/arm-ripper \
      --add-flags $share/arm/ripper/main.py \
      --suffix PATH : ${path} \
      --prefix PYTHONPATH : $share

    runHook postInstall
  '';

  passthru = {
    inherit python handbrake;
  };

  meta = {
    description = "Automatic Ripping Machine: rips Blu-rays, DVDs and CDs as they're inserted";
    homepage = "https://github.com/automatic-ripping-machine/automatic-ripping-machine";
    changelog = "https://github.com/automatic-ripping-machine/automatic-ripping-machine/releases/tag/${finalAttrs.version}";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux;
    mainProgram = "arm-ui";
  };
})
