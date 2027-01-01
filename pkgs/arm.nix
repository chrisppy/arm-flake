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
      # nixpkgs marks Flask-WTF 1.3 broken until it has WTForms 3.3.
      flask-wtf =
        if ps.flask-wtf.meta.broken or false then ps.callPackage ./flask-wtf.nix { } else ps.flask-wtf;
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
    # ARM logs the git branch and commit it runs from, and crashes when
    # `git log` has nothing to say. A store path isn't a checkout, so
    # report the release instead.
    substituteInPlace arm/ripper/ARMInfo.py \
      --replace-fail 'git_output = ProcessHandler.arm_subprocess(cmd, True)' \
                     'git_output = "* ${finalAttrs.version}\n\ncommit release"'
    # The settings page asks git for the commit hash too, and only expects
    # git to fail, not to be missing.
    substituteInPlace arm/ui/utils.py \
      --replace-fail 'except subprocess.CalledProcessError as e:' \
                     'except (subprocess.CalledProcessError, OSError) as e:'
    # Flask-Login dropped the LOGIN_DISABLED setting that ARM's DISABLE_LOGIN
    # relies on, which left the login on whatever arm.yaml said. Do the same
    # here, before the pages are imported and take their copy of the decorator.
    substituteInPlace arm/ui/__init__.py \
      --replace-fail "app.config['LOGIN_DISABLED'] = cfg.arm_config['DISABLE_LOGIN']" \
                     "import flask_login; flask_login.login_required = (lambda view: view) if cfg.arm_config['DISABLE_LOGIN'] else flask_login.login_required"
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
