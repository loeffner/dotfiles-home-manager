{ ... }:
{
  # Personal MacBook (Apple Silicon / aarch64-darwin). Runs standalone
  # home-manager on macOS, not nix-darwin.
  imports = [ ../personal.nix ];

  home.username = "loesela";
  home.homeDirectory = "/Users/loesela";

  # Apple's Terminal ignores OSC 52, so zellij's default clipboard copy never
  # reaches the macOS clipboard. Pipe selections to pbcopy instead.
  programs.zellij.settings.copy_command = "pbcopy";

  # macOS updates overwrite /etc/zshrc and drop the Nix installer's hook, which
  # leaves ~/.nix-profile/bin off PATH (and zellij autostart failing). Source it
  # from our own .zshenv so the shell doesn't depend on /etc/zshrc surviving.
  programs.zsh.envExtra = ''
    if [[ -e /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh ]]; then
      . /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh
    fi
  '';
}
