{ ... }: {
  programs.agent-skills = {
    enable = true;
    sources.base = {
      path = ../config/agents/skills;
    };

    # すべてのスキルを有効化
    skills.enableAll = true;

    # Claude / Codex / Antigravity (App & CLI) / GitHub Copilot 向けに配信
    # upstream: https://github.com/Kyure-A/agent-skills-nix
    targets = {
      # ~/.agents/skills: 共通規格パス（Antigravity App / CLI・Codex が自動で参照する）
      agents.enable = true;
      codex.enable = true;
      claude.enable = true;
      copilot.enable = true;
    };
  };
}
