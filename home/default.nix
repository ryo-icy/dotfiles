{ ... }: {
  imports = [
    ./common.nix
    ./packages.nix
    ./llm-agents.nix
    ./shell.nix
    ./git.nix
    ./hunk.nix
    ./starship.nix
    ./ssh.nix
    ./wsl.nix
    ./claude.nix
    ./antigravity.nix
    ./agent-skills.nix
    ./nvim.nix
    ./yazi.nix
    ./lazygit.nix
    ./tmux.nix
  ];

  dotfiles = {
    git.enableWslTools = true;
    llmAgents.enableExtra = true;
    claude = {
      enableWslMcp = true;
      enableWslHooks = true;
    };
    antigravity.enableWslMcp = true;
  };
}
