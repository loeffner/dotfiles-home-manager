{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = {
    # A from-scratch Neovim configuration.
    # No LazyVim, no lazy.nvim, no plugin manager.
    # Plugins come from nixpkgs and are loaded eagerly; each is configured
    # in its own lua file under ./lua/plugins/.
    #

    programs.neovim = {
      enable = true;
      defaultEditor = true;
      viAlias = true;
      vimAlias = true;
      withRuby = false;
      withPython3 = false;

      extraPackages = with pkgs; [
        # Build / parser tools
        tree-sitter
        gcc

        # Debugger backend for nvim-dap (GDB >= 14 speaks DAP natively via
        # `gdb --interpreter=dap`).
        gdb

        # Telescope deps
        ripgrep
        fd

        # LSP servers
        lua-language-server
        nil # Nix LSP
        clang-tools # clangd + clang-format
        pyright
        rust-analyzer

        # Fallback Rust toolchain. extraPackages are *suffixed* to nvim's PATH,
        # so a project's own toolchain (devshell, rustup) always wins; this only
        # makes rust-analyzer work from a plain shell. nixpkgs' rustc ships no
        # rust-src, so lsp.lua hands rust-analyzer `rustLibSrc` when (and only
        # when) this rustc is the one in use.
        cargo
        rustc
        clippy
        # Test runner for neotest (plugins/test.lua): rustaceanvim switches to
        # it when present. One process per test plus a JUnit report gives
        # reliable per-test results; `cargo test --nocapture` interleaves
        # parallel tests' panic output and drops failures.
        cargo-nextest

        # Formatters
        stylua
        nixfmt
        black
        ruff
        prettierd
        rustfmt
      ];

      plugins = with pkgs.vimPlugins; [
        # Colorscheme — VS Code Dark Modern syntax on a gruvbox background
        vscode-nvim

        # UI
        bufferline-nvim
        colorful-winsep-nvim
        lualine-nvim
        nvim-web-devicons
        nvim-scrollbar
        nvim-hlslens
        noice-nvim
        nvim-notify

        # Color codes
        nvim-colorizer-lua

        # Editor
        mini-nvim
        flash-nvim
        which-key-nvim
        rainbow-delimiters-nvim
        todo-comments-nvim
        indent-blankline-nvim
        grug-far-nvim

        # Treesitter
        nvim-treesitter
        nvim-treesitter-textobjects

        # Telescope
        plenary-nvim
        telescope-nvim
        telescope-fzf-native-nvim
        telescope-frecency-nvim

        # Git
        gitsigns-nvim
        diffview-nvim
        git-conflict-nvim

        # LSP + completion
        nvim-lspconfig
        nvim-cmp
        cmp-nvim-lsp
        cmp-buffer
        cmp-path
        cmp_luasnip
        luasnip
        friendly-snippets

        # Debugging (DAP) — breakpoints, stepping and a UI driven by GDB
        nvim-dap
        nvim-dap-ui
        nvim-nio # required by nvim-dap-ui
        nvim-dap-virtual-text

        # Rust: rustaceanvim owns the rust-analyzer client; neotest runs tests
        # (via rustaceanvim's adapter) and shows their results in the gutter.
        rustaceanvim
        neotest

        # Format
        conform-nvim

        # Markdown
        render-markdown-nvim

        # File explorer (sidebar)
        neo-tree-nvim
        nui-nvim
      ];

      initLua = ''
        vim.g.nix_rust = { rustc = "${pkgs.rustc}/bin/rustc", src = "${pkgs.rustPlatform.rustLibSrc}" }
        require("config.options")
        require("config.keymaps")
        require("config.autocmds")
        require("plugins")
      '';
    };

    # Treesitter parsers — symlinked into runtimepath as ~/.config/nvim/parser/.
    #
    # Main-branch nvim-treesitter (the rewrite shipped in current nixpkgs) does
    # NOT compile parsers; its `withPlugins` output contains only queries under
    # `runtime/queries/`. So we source the compiled `<lang>.so` files from
    # `pkgs.tree-sitter.withPlugins` instead. Queries come from the
    # `nvim-treesitter` plugin already on runtimepath.
    # Treesitter parsers — sourced from nvim-treesitter's *own* pinned grammars
    # (`passthru.builtGrammars`). Using these (instead of `pkgs.tree-sitter`'s
    # independently-versioned grammars) guarantees the parsers match the
    # queries the plugin ships with — no `Invalid field name "operator"` style
    # crashes from version drift.
    #
    # Each `builtGrammars.<lang>` derivation has the layout:
    #   $out/parser           ← the compiled ELF (single file, not a dir)
    #   $out/queries/<lang>/  ← upstream queries (we ignore these; the plugin
    #                           ships a curated set under runtime/queries/)
    #
    # Neovim looks up `parser/<lang>.so` on the runtimepath, so we rename each
    # `parser` ELF to `<lang>.so` in a small derivation.
    xdg.configFile."nvim/parser".source =
      let
        grammars = pkgs.vimPlugins.nvim-treesitter.passthru.builtGrammars;
        tsParsers = [
          "bash"
          "c"
          "cpp"
          "lua"
          "nix"
          "python"
          "rust"
          "markdown"
          "markdown_inline"
          "vim"
          "vimdoc"
          "yaml"
          "json"
          "toml"
          "cmake"
        ];
      in
      pkgs.runCommand "nvim-ts-parsers" { } ''
        mkdir -p $out
        ${lib.concatMapStringsSep "\n" (name: "ln -s ${grammars.${name}}/parser $out/${name}.so") tsParsers}
      '';

    # Treesitter queries — main-branch nvim-treesitter ships them under
    # `<plugin>/runtime/queries/`, but Neovim only searches `<plugin>/queries/`.
    # Bridge that gap with a direct symlink.
    xdg.configFile."nvim/queries".source = "${pkgs.vimPlugins.nvim-treesitter}/runtime/queries";

    # Lua config tree.
    xdg.configFile."nvim/lua".source = ./lua;
  };
}
