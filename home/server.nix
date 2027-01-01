{ pkgs, ... }: {
  imports = [
    ./common.nix
    ./git.nix
    ./llm-agents.nix
    ./claude.nix
    ./antigravity.nix
  ];

  # サーバ環境で必要な最小限のユーティリティ（git は programs.git.enable により自動導入）
  home.packages = with pkgs; [
    jq
  ];

  dotfiles.antigravity = {
    enableTurbo = true;
    officialPlugins = [
      "gmail@antigravity-plugins-official"
      "gsheets@antigravity-plugins-official"
      "gcalendar@antigravity-plugins-official"
      "gdrive@antigravity-plugins-official"
    ];
  };
}
