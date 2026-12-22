{
  config,
  dotfilesPath,
  lib,
  pkgs,
  ...
}:
let
  # zsh parses a plugin's source on every start unless a compiled .zwc sits next to it,
  # and nothing can write one into the read-only store later.
  compiled =
    plugin:
    plugin.overrideAttrs (old: {
      nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ pkgs.zsh ];
      postFixup = (old.postFixup or "") + ''
        find $out \( -name '*.zsh' -o -name '*.zsh-theme' \) -exec \
          zsh -fc 'for f; do zcompile -R -- $f.zwc $f || exit 1; done' zsh {} +
      '';
    });

  # Before 0.13 the plugin forks a subshell for each of the ~50 widgets it defines, a
  # quarter of the startup time. Look them up in $widgets instead, as upstream does now.
  zsh-vi-mode = pkgs.zsh-vi-mode.overrideAttrs (old: {
    patches =
      (old.patches or [ ]) ++ lib.optional (lib.versionOlder old.version "0.13") ./zsh-vi-mode.patch;
  });

  powerlevel10k = compiled pkgs.zsh-powerlevel10k;
in
{
  programs.zsh = {
    enable = true;
    autocd = true;
    autosuggestion.enable = true;
    syntaxHighlighting = {
      enable = true;
      package = compiled pkgs.zsh-syntax-highlighting;
    };

    # Trust the completion dump without looking for new completions. They arrive with a
    # switch, which deletes the dump (home.activation.zcompdump below).
    completionInit = "autoload -Uz compinit && compinit -C";

    history = {
      size = 50000;
      save = 50000;
      share = false;
      extended = true;
      ignoreDups = true;
      ignoreSpace = true;
      findNoDups = true;
      saveNoDups = true;
      expireDuplicatesFirst = true;
    };

    shellAliases = {
      ll = "ls -l";
      la = "ls -la";
      gs = "git status";
      gc = "git commit";
      gp = "git push";
      gl = "git pull";
    };

    plugins = [
      {
        name = "zsh-vi-mode";
        src = compiled zsh-vi-mode;
        file = "share/zsh-vi-mode/zsh-vi-mode.plugin.zsh";
      }
    ];

    initContent = lib.mkMerge [
      # Powerlevel10k keeps one cache per user and deletes it when a shell with another
      # SSH state, terminal program or locale starts. On a dev box, SSH and local shells
      # would evict each other and always start cold, so each kind gets its own directory.
      # The instant prompt then draws the cached prompt before the rest of this file runs.
      # `p10k configure` looks for this exact `source` line, and adds its own if it is gone.
      (lib.mkBefore ''
        p10k_cache=''${XDG_CACHE_HOME:-$HOME/.cache}/p10k/''${SSH_CONNECTION:+ssh-}''${TERM_PROGRAM:+$TERM_PROGRAM-}''${LC_ALL:-''${LC_COLLATE:-$LANG}}
        () {
          local XDG_CACHE_HOME=$p10k_cache
          if [[ -r $XDG_CACHE_HOME/p10k-instant-prompt-''${(%):-%n}.zsh ]]; then
            source "''${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-''${(%):-%n}.zsh"
          fi
        }
      '')

      ''
        setopt HIST_VERIFY INC_APPEND_HISTORY_TIME AUTO_PUSHD PUSHD_IGNORE_DUPS PUSHD_MINUS

        zstyle ':completion:*' menu select
        zstyle ':completion:*' matcher-list 'm:{a-zA-Z}={A-Za-z}'

        bindkey '^[[A' up-line-or-search
        bindkey '^[[B' down-line-or-search
        bindkey '^[[H' beginning-of-line
        bindkey '^[[F' end-of-line
        bindkey '^[[3~' delete-char
        bindkey '^[[1;5C' forward-word
        bindkey '^[[1;5D' backward-word

        () {
          local XDG_CACHE_HOME=$p10k_cache
          source ${powerlevel10k}/share/zsh-powerlevel10k/powerlevel10k.zsh-theme
        }
        unset p10k_cache
        source ~/.p10k.zsh
        # The gcloud segment blocks the prompt on the gcloud CLI (~0.4 s) when its cache is cold.
        # Dropped here because `p10k configure` puts it back in ~/.p10k.zsh.
        POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS=(''${POWERLEVEL9K_RIGHT_PROMPT_ELEMENTS:#gcloud})
      ''
    ];
  };

  programs.fzf = {
    enable = true;
    defaultOptions = [
      "--height 40%"
      "--layout=reverse"
      "--border"
    ];
    historyWidget.options = [
      "--sort"
      "--exact"
    ];
  };

  home = {
    # `p10k configure` follows the link, so it edits the file in the checkout.
    file.".p10k.zsh".source =
      config.lib.file.mkOutOfStoreSymlink "${dotfilesPath}/config/p10k/p10k.zsh";

    activation.zcompdump = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run rm -f "$HOME/.zcompdump"
    '';

    sessionVariables = {
      CLICOLOR = "1";
      LSCOLORS = "ExFxBxDxCxegedabagacad";
    };
  };
}
