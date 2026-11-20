# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

This is a Nix flakes + home-manager dotfiles repository. It manages user
environments (shell, git, neovim, CLI tools) — not full NixOS systems.

## Commands

```sh
# Apply a configuration (standalone home-manager)
home-manager switch --flake .#ocean            # personal host (NixOS)
home-manager switch --flake .#terra            # personal host, niri desktop (NixOS)
home-manager switch --flake .#island           # personal MacBook (macOS, aarch64-darwin)

# The `hms` zsh function wraps this: hms       -> the config named after this host
#                                    hms terra -> explicit target

# Build/evaluate without activating
nix build .#homeConfigurations.terra.activationPackage
nix flake check                        # builds every host of this system
nix flake check --all-systems --no-build   # evaluates all hosts, no builds

# Format Nix files (nixfmt, via the flake's formatter)
nix fmt
```

There is no test suite. Validation = every host evaluates and builds
(`nix flake check`, through the `checks` output).

**Flake gotcha**: Nix flakes ignore untracked files. Any new file added to the
repo must be staged (`git add <file>`) before `nix build` or
`home-manager switch` will see it.

## Architecture

`flake.nix` is the single entry point:

- **`homeConfigurations`** — standalone `homeManagerConfiguration`s applied
  with `home-manager switch --flake`. Each is built by `mkConfig`, which
  layers `common` + the host module.
- **`checks`** — each host's activation package, under the host's system.
- **`formatter`** — `nixfmt-tree`, for `nix fmt`.
- **`homeManagerModules.common`, `lib.pkgsFor`** — for private flakes that take
  this repo as an input and add their own hosts. Don't rename them lightly, and
  keep anything employer-specific out of this public repo.

These are standalone configs only — there is no NixOS-integrated path. NixOS
hosts just install the `home-manager` CLI and apply these configs out-of-band.

The layering that every config goes through:

1. `home/common.nix` — the bulk of the environment: zsh (with keybindings and
   auto-`exec zellij`), oh-my-posh, fzf, atuin, zoxide (aliased to `cd`), eza,
   zellij, ssh/gpg agents. It `imports` `./git` and `./vim`.
2. `home/hosts/<host>` — host-specific extras. The personal hosts (ocean,
   terra, island) share `home/personal.nix` for identity (username,
   homeDirectory, stateVersion — `lib.mkDefault`, so a host can override),
   git user/email, atuin sync and `claude-code` (unfree).

`island` is the only macOS host (`aarch64-darwin`, standalone home-manager —
not nix-darwin) and overrides `homeDirectory` to `/Users/loeffner`. The shared
`common.nix` services (`ssh-agent`, `gpg-agent`) work on Darwin too —
home-manager wires them via `launchd.agents` there instead of systemd.
`terra` imports `home/desktop` for a niri desktop environment.

Unfree packages are gated by an `allowUnfreePredicate` allowlist set in
`pkgsFor` (flake.nix), which reads `home/unfree.nix`. To allow a new unfree
package, add its name there.

### Shell config

`home/.zsh-aliases` is the shared, host-agnostic alias/function file, sourced
from `common.nix`. zsh `initContent` is assembled with
`lib.mkBefore`/`mkAfter` ordering — e.g. the `exec zellij` guard must run last
(`mkAfter`).

### Desktop (`home/desktop`)

Imported by hosts that run the **niri** desktop (currently `terra`).
Contains: niri config (hand-written KDL, split by concern across `niri/` —
`default.nix` assembles `settings.nix` + `binds.nix` into `config.kdl`, plus
the packaged helper scripts: shell-restart, run-or-raise,
the filtered cliphist store, swaylock-themed — the lock
wrapper that injects the bar's current accent), the mushell desktop shell (a flake input,
see below), Wofi (app launcher, `wofi.nix`), Kitty
(terminal), swaylock (screen lock — Mod+Escape / control-center button / idle
timeout / before-sleep; carries `swaylock-auto-submit.patch` for unlocking
without pressing Enter; needs `security.pam.services.swaylock = { };` plus
`.nodelay = true` on the NixOS side, see `default.nix` — and
`.enableGnomeKeyring = true` so the startup lock unlocks gnome-keyring — greetd
autologins, so PAM can't at login; the `login` keyring password must equal the
user password),
cursor theme, and the
swaybg wallpaper + swayidle autostarts. All styled with Gruvbox dark.

The **desktop shell is mushell** — its own repo and flake
(`github:loeffner/mushell`, checkout at `~/proj/mushell`, input `mushell`).
`home/desktop/default.nix` imports `mushell.homeManagerModules.default` and sets
`programs.mushell.enable`; the module deploys the QML tree to
`~/.config/quickshell` and installs what the shell runs (quickshell, dgop,
cliphist, wtype, the icon font, …). This repo keeps only the glue in `niri/`:
it spawns `${programs.mushell.package}/bin/qs` and the hold-Super cheatsheet
watcher (`programs.mushell.cheatsheetWatcher`, autostarted in a restart loop in
`settings.nix`), binds the popouts over `qs ipc`, and builds `swaylock-themed`
from `programs.mushell.palette`. Shell changes happen in mushell (read its
README); pick them up with `nix flake update mushell`, or test a local checkout
with `--override-input mushell ~/proj/mushell`. Only `home/desktop` touches the
input, so flakes reusing `homeManagerModules.common` never evaluate it (they can
drop it with `inputs.dotfiles.inputs.mushell.follows = "";`).

The cheatsheet watcher reads the keyboard through a **scoped `uaccess` udev rule
for the AKKO (`0c45:7638`) in terra's NixOS config (`~/terra`) — NOT the `input`
group**, which grants rw to every input device (the YubiKey's keystrokes, event
injection). Without the rule the watcher backs off harmlessly and only the
`Mod+/` toggle works.

Convention: use the home-manager module for an app where the module works well
(type-checked options, themes). Fall back to `xdg.configFile` with a
hand-written config only where the module is broken or limiting. Current
exception deployed verbatim via `xdg.configFile`: the niri KDL
(`niri/config.kdl`).

### Neovim (`home/vim`)

A from-scratch Neovim config with **no plugin manager**: plugins come from
`pkgs.vimPlugins` and load eagerly. `default.nix` declares plugins, LSP
servers, and formatters; the Lua tree under `home/vim/lua/` is symlinked to
`~/.config/nvim/lua/` and split into `config/` (options, keymaps, autocmds,
lsp) and `plugins/` (one file per plugin).

Treesitter wiring is the tricky part and is documented in detail in
`home/vim/README.md` — read it before touching parser/query handling. Summary:
current nixpkgs ships the main-branch nvim-treesitter rewrite, which ships
**no compiled parsers** and nests queries under `runtime/queries/`. So
`default.nix` symlinks parsers from
`nvim-treesitter.passthru.builtGrammars` (renaming each `parser` ELF to
`<lang>.so`) and bridges queries from `runtime/queries` into `queries`.
Sourcing parsers from `builtGrammars` (not `pkgs.tree-sitter`) keeps them
version-matched to the bundled queries. To add a language, add an entry to the
`tsParsers` list.
