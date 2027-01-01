{ config, lib, ... }:
let
  cfg = config.dotfiles.git;
in {
  options.dotfiles.git.enableWslTools =
    lib.mkEnableOption "WSL2 向けの Git 拡張設定（nvim / ghq / delta）";

  config.programs.git = {
    enable = true;
    signing.format = "openpgp";
    settings = {
      user = {
        name = "ryo-icy";
        email = "74962200+ryo-icy@users.noreply.github.com";
      };
      init.defaultBranch = "main";
      merge.conflictStyle = "zdiff3";
    } // lib.optionalAttrs cfg.enableWslTools {
      # SSH_AUTH_SOCK (npiperelay bridge) により 1Password SSH Agent を使用する
      core.editor = "nvim";

      # ghq のクローン先を ~/codes に固定
      ghq.root = "~/codes";

      # delta: git diff ビューア
      core.pager = "delta";
      interactive.diffFilter = "delta --color-only";
      delta = {
        navigate = true; # n/N でdiffセクション間を移動
        dark = true;
        side-by-side = true;
      };
    };
  };
}
