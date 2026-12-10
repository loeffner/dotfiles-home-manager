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
  # Login shells then run /etc/zprofile, whose path_helper moves the Nix dirs
  # behind /usr/bin (so `vim` would be Apple's). Put them back in front.
  programs.zsh.profileExtra = ''
    typeset -U path
    path=("$HOME/.nix-profile/bin" /nix/var/nix/profiles/default/bin $path)
  '';

  # Kitty — same look as terra (home/desktop), tuned for macOS.
  programs.kitty = {
    enable = true;
    font = {
      name = "MesloLGS Nerd Font";
      size = 14; # Retina display: terra's 11 is tiny here
    };
    themeFile = "gruvbox-dark";
    settings = {
      background_opacity = "0.80";
      enable_audio_bell = "no";
      confirm_os_window_close = 0;
      macos_option_as_alt = "yes"; # Option acts as Alt, for zellij's Alt binds
    };
  };

  # Remote hosts usually lack kitty's terminfo, so ssh claims a common TERM.
  home.shellAliases.ssh = "TERM=xterm-256color ssh";
}
