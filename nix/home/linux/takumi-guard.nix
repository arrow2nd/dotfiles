{ lib, osConfig, pkgs, ... }:

let
  tokenPath = osConfig.services.onepassword-secrets.secretPaths.takumiGuardToken;
in
{
  home.sessionVariables = {
    UV_DEFAULT_INDEX = "https://pypi.flatt.tech/simple/"; # あんまつかわんのでトークンなし
    GOPROXY = "https://golang.flatt.tech";
  };

  # bun はトークン不要なので宣言的に
  home.file.".bunfig.toml".text = ''
    [install]
    registry = "https://npm.flatt.tech/"
  '';

  # トークンを store に入れないよう、opnix が展開したファイルから activation 時に生成する
  home.activation.takumiGuard = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    run ${pkgs.python3}/bin/python3 -I ${./sync-takumi-guard.py} ${lib.escapeShellArg tokenPath}
  '';
}
