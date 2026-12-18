{ pkgs, inputs, lib, config, ... }:
let
  llm = inputs.llm-agents.packages.${pkgs.stdenv.hostPlatform.system};

  claudeRepo = "${config.dotfiles.path}/.claude";
  claudeHome = "${config.home.homeDirectory}/.claude";
  linkRepo = path: {
    source = config.lib.file.mkOutOfStoreSymlink "${claudeRepo}/${path}";
  };

  codexBin = "${llm.codex}/bin/codex";
  codex = pkgs.writeShellScriptBin "codex" ''
    exec ${codexBin} \
      --config 'tui.status_line=["context-used","five-hour-limit","weekly-limit"]' \
      --config 'tui.status_line_use_colors=false' \
      "$@"
  '';

  # 各 CLI や Orca も設定を更新するため、フックを維持して同期する。
  syncSettings = ''
    run mkdir -p "${claudeHome}/bin"
    run ln -sfn ${pkgs.shfmt}/bin/shfmt "${claudeHome}/bin/shfmt"
    run ln -sfn ${pkgs.python3}/bin/python3 "${claudeHome}/bin/python3"
    run ${pkgs.python3}/bin/python3 "${config.dotfiles.path}/nix/home/common/sync-agent-settings.py" \
      "${claudeRepo}/settings.json"
  '';

  # XXX: ディレクトリごと symlink すると終わるのでディレクトリを切ってファイルのリンクを貼る
  syncStaticDirs = ''
    for subdir in agents commands hooks output-styles rules skills; do
      dst_dir="${claudeHome}/$subdir"
      run mkdir -p "$dst_dir"
      # リポジトリから消えた項目のリンク切れを掃除
      run find "$dst_dir" -maxdepth 1 -type l ! -exec test -e {} \; -delete
      for src in "${claudeRepo}/$subdir"/*; do
        [ -e "$src" ] || continue
        dst="$dst_dir/$(basename "$src")"
        # 実ディレクトリが残っていると ln -sfn がその中にリンクを作ってしまうので飛ばす
        if [ -d "$dst" ] && [ ! -L "$dst" ]; then
          echo "warning: $dst is a real directory, skipping" >&2
          continue
        fi
        run ln -sfn "$src" "$dst"
      done
    done
  '';

  syncCodexSkills = ''
    run mkdir -p "${config.home.homeDirectory}/.agents/skills"
    run find "${config.home.homeDirectory}/.agents/skills" -maxdepth 1 -type l ! -exec test -e {} \; -delete
    for src in "${claudeRepo}/skills"/*; do
      [ -e "$src" ] || continue
      run ln -sfn "$src" "${config.home.homeDirectory}/.agents/skills/$(basename "$src")"
    done
  '';
in
{
  options.llmAgents.enableGui = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "GUI や音声入力に依存するエージェント関連ツールを含めるか";
  };

  options.llmAgents.enableNonClaude = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Claude 以外のエージェント CLI（Codex、Antigravity）を入れるか";
  };

  config = {
    home.packages =
      [
        llm.claude-code
        llm.agent-browser
        llm.orca
      ]
      ++ lib.optionals config.llmAgents.enableNonClaude [
        codex
        llm.antigravity-cli
      ]
      ++ lib.optionals (pkgs.stdenv.hostPlatform.isLinux && config.llmAgents.enableNonClaude) [
        pkgs.bubblewrap # Codex のサンドボックス用
      ]
      ++ lib.optionals config.llmAgents.enableGui [
        pkgs.sox # Claude Code のマイク用
      ];

    # 静的設定は直接 symlink
    home.file =
      {
        ".claude/CLAUDE.md" = linkRepo "CLAUDE.md";
        ".claude/statusline-command" = linkRepo "statusline-command";
      }
      // lib.optionalAttrs config.llmAgents.enableNonClaude {
        ".codex/AGENTS.md" = linkRepo "CLAUDE.md";
      };

    home.activation = {
      claudeSettings = lib.hm.dag.entryAfter [ "claudeStaticDirs" ] syncSettings;
      claudeStaticDirs = lib.hm.dag.entryAfter [ "writeBoundary" ] syncStaticDirs;
      codexSkills = lib.mkIf config.llmAgents.enableNonClaude (
        lib.hm.dag.entryAfter [ "writeBoundary" ] syncCodexSkills
      );
    };
  };
}
