# SPDX-FileCopyrightText: 2026 Chris Palmer <chris@red-oxide.org>
# SPDX-License-Identifier: MIT

# Flask-WTF 1.2.2 for when nixpkgs' 1.3 is marked broken (it needs WTForms
# 3.3, which nixpkgs doesn't always have yet). ARM itself pins 1.1.1.
{
  lib,
  buildPythonPackage,
  fetchPypi,
  hatchling,
  flask,
  itsdangerous,
  wtforms,
}:
buildPythonPackage rec {
  pname = "flask-wtf";
  version = "1.2.2";
  pyproject = true;

  src = fetchPypi {
    pname = "flask_wtf";
    inherit version;
    hash = "sha256-edLuHkNs9XC8y32RZTP6GHV6LxjCkKzP+rG5oLaEZms=";
  };

  build-system = [ hatchling ];

  dependencies = [
    flask
    itsdangerous
    wtforms
  ];

  pythonImportsCheck = [ "flask_wtf" ];

  meta = {
    description = "Simple integration of Flask and WTForms";
    homepage = "https://github.com/pallets-eco/flask-wtf/";
    license = lib.licenses.bsd3;
  };
}
