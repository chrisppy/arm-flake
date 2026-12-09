# SPDX-FileCopyrightText: 2026 Chris Palmer <chris@red-oxide.org>
# SPDX-License-Identifier: MIT

# ARM computes a DVD's ID with this to look titles up; not in nixpkgs.
{
  lib,
  buildPythonPackage,
  fetchPypi,
  setuptools,
}:
buildPythonPackage rec {
  pname = "pydvdid";
  version = "1.1";
  pyproject = true;

  src = fetchPypi {
    inherit pname version;
    hash = "sha256-o0lPK9qzJd4eHzRBrxNPjDwofAqjpU1Ky/qFeQDp2Nk=";
  };

  build-system = [ setuptools ];

  pythonImportsCheck = [ "pydvdid" ];

  meta = {
    description = "Pure Python implementation of the Windows API method IDvdInfo2::GetDiscID";
    homepage = "https://github.com/sjwood/pydvdid";
    license = lib.licenses.asl20;
  };
}
