{ config, lib, llm-agents, ... }:
let
  cfg = config.dotfiles.llmAgents;
in {
  options.dotfiles.llmAgents.enableExtra =
    lib.mkEnableOption "追加の LLM エージェント（codex / copilot-cli / ccusage）";

  config.home.packages = [
    llm-agents.claude-code
    llm-agents.antigravity-cli
  ] ++ lib.optionals cfg.enableExtra [
    llm-agents.codex
    llm-agents.copilot-cli
    llm-agents.ccusage
  ];
}
