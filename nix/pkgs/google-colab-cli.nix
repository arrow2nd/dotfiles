{ lib, fetchPypi, python3Packages }:

let
  inherit (python3Packages) buildPythonApplication buildPythonPackage;
in
let
  # google-colab-cli は filelock>=3.29.2 を要求する（nixpkgs は 3.20.3）
  filelock = buildPythonPackage {
    pname = "filelock";
    version = "3.29.2";
    format = "wheel";

    src = fetchPypi {
      pname = "filelock";
      version = "3.29.2";
      format = "wheel";
      dist = "py3";
      python = "py3";
      hash = "sha256-9dP+tEsriCSDJYdUOvUiaCL+hrrwhmeO3keqF3/kfKU=";
    };

    doCheck = false;
    pythonImportsCheck = [ "filelock" ];

    meta = {
      description = "Platform independent file lock for Python";
      homepage = "https://github.com/tox-dev/filelock";
      license = lib.licenses.unlicense;
    };
  };

  # google-colab-cli は typer>=0.24.1 を要求する（nixpkgs は 0.24.0）
  typer = buildPythonPackage {
    pname = "typer";
    version = "0.24.1";
    format = "wheel";

    src = fetchPypi {
      pname = "typer";
      version = "0.24.1";
      format = "wheel";
      dist = "py3";
      python = "py3";
      hash = "sha256-ESwfDOV4v7TKuf/avGjwMUFuvMIWU2YRuiHwTpqoTJ4=";
    };

    dependencies = with python3Packages; [
      annotated-doc
      click
      rich
      shellingham
    ];

    doCheck = false;
    pythonImportsCheck = [ "typer" ];

    meta = {
      description = "Library for building CLI applications";
      homepage = "https://typer.tiangolo.com/";
      license = lib.licenses.mit;
    };
  };

  # jupyter-kernel-client の依存。google-colab-cli 0.8.1 の uv.lock が固定する 0.2.0 に合わせる
  jupyter-mimetypes = buildPythonPackage {
    pname = "jupyter-mimetypes";
    version = "0.2.0";
    format = "wheel";

    src = fetchPypi {
      pname = "jupyter_mimetypes";
      version = "0.2.0";
      format = "wheel";
      dist = "py3";
      python = "py3";
      hash = "sha256-5tzZiSWOP8lENltlbZFzGRUX4OOTvYeOl85QDls4hSc=";
    };

    dependencies = with python3Packages; [
      pyarrow
      typing-extensions
    ];

    doCheck = false;
    pythonImportsCheck = [ "jupyter_mimetypes" ];

    meta = {
      description = "Jupyter Mime Types";
      homepage = "https://github.com/datalayer/jupyter-mimetypes";
      license = lib.licenses.bsd3;
    };
  };

  # Nixpkgs に無いパッケージ（PyPI には wheel のみ公開）
  jupyter-kernel-client = buildPythonPackage {
    pname = "jupyter-kernel-client";
    version = "0.9.0";
    format = "wheel";

    src = fetchPypi {
      pname = "jupyter_kernel_client";
      version = "0.9.0";
      format = "wheel";
      dist = "py3";
      python = "py3";
      hash = "sha256-d6y48vc42XYl1r0B7ozyHE1ZeQt7pGQQhxLbOHBBbyA=";
    };

    dependencies = [
      jupyter-mimetypes
    ]
    ++ (with python3Packages; [
      jupyter-client
      jupyter-core
      requests
      traitlets
      typing-extensions
      websocket-client
    ]);

    doCheck = false;
    pythonImportsCheck = [ "jupyter_kernel_client" ];

    meta = {
      description = "Jupyter Kernel Client through HTTP and WebSocket";
      homepage = "https://github.com/datalayer/jupyter-kernel-client";
      license = lib.licenses.bsd3;
    };
  };
in
buildPythonApplication rec {
  pname = "google-colab-cli";
  version = "0.8.1";
  format = "wheel";

  src = fetchPypi {
    pname = "google_colab_cli";
    inherit version;
    format = "wheel";
    dist = "py3";
    python = "py3";
    hash = "sha256-6ny4pqLsM6wCOU3HvorNEcofMUROH6UpgT6CmKHQsp4=";
  };

  dependencies = [
    filelock
    typer
    jupyter-kernel-client
  ]
  ++ (with python3Packages; [
    click
    google-auth
    google-auth-oauthlib
    html2text
    keyring
    nbformat
    packaging
    prompt-toolkit
    pydantic
    pygments
    requests
    rich
    typing-extensions
    websocket-client
  ]);

  doCheck = false;
  pythonImportsCheck = [ "colab_cli.cli" ];

  meta = {
    description = "CLI for interacting with Colab";
    homepage = "https://github.com/googlecolab/google-colab-cli";
    license = lib.licenses.asl20;
    mainProgram = "colab";
  };
}
