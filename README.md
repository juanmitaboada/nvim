# My Neovim configuration

This is my daily-driver Neovim setup: a Lua configuration built around
[lazy.nvim](https://github.com/folke/lazy.nvim), native LSP, Treesitter and
Telescope, with a Python-first workflow (basedpyright + Ruff + mypy) and GitHub
Copilot integrated for AI assistance. It keeps the muscle memory of a classic
Vim setup (Enter to jump to a definition, `<C-p>` to open files, `F3`/`F4` for
the outline and the file tree) while giving you a modern IDE-like experience.
Functions that grow too complex get a colour-coded grade in the sign column
(cognitive complexity for Python, cyclomatic for C/C++), so you notice before
they need a rewrite — see [Complexity grades](#complexity-grades-in-the-sign-column).

## Screenshots

**LSP diagnostics — basedpyright + Ruff, inline and in a float**

Errors and warnings appear inline as you type; press `<leader>e` to open the
full message in a floating window, showing which server (and which rule)
reported each one.

![LSP diagnostics float](doc/img/lsp-diagnostics-float.png)

**Fuzzy file finder (Telescope, `<C-p>`)**

![Telescope find files](doc/img/telescope-find-files.png)

**Project-wide live grep (Telescope, `<leader>fg`)**

![Telescope live grep](doc/img/telescope-live-grep.png)

**Buffer switcher (Telescope, `Alt+Up`)**

![Telescope buffers](doc/img/telescope-buffers.png)

**File tree + symbol outline (nvim-tree `F4` + aerial `F3`)**

![Tree and outline](doc/img/tree-and-outline.png)

**On-demand mypy into the quickfix list (`<leader>m`)**

![Mypy quickfix](doc/img/mypy-quickfix.png)

**Copilot Chat (`<leader>cc`)**

![Copilot Chat](doc/img/copilot-chat.png)

**Keybinding discovery with which-key (press `<leader>` and wait)**

![which-key](doc/img/which-key.png)

## Requirements

- **Neovim >= 0.11.3** — the config relies on the builtin `unokai` colorscheme
  (added in 0.11) and the native LSP APIs `vim.lsp.enable()` / `vim.lsp.config()`
  (since 0.11.0), which the current nvim-lspconfig/mason-lspconfig require at
  0.11.3+. On an older Neovim you'll hit `E185: Cannot find color scheme 'unokai'`
  and `nil` `vim.lsp.*` errors. If your distro's package is older, use the
  [Neovim PPA](https://launchpad.net/~neovim-ppa/+archive/ubuntu/unstable)
  (`ppa:neovim-ppa/unstable`, needs sudo) or the official
  [AppImage](https://github.com/neovim/neovim/releases) into `~/.local/bin` (no
  sudo). The install script checks this for you.
- **git**, **make**, **gcc** — to clone plugins and build `telescope-fzf-native`.
- **Node.js + npm** — *only* if you enable GitHub Copilot (an optional feature,
  off by default — see [Optional features](#optional-features-copilot--wakatime)).
- **ripgrep** — Telescope live grep.
- **fd** — Telescope file finding (on Debian/Ubuntu the binary is `fdfind`; the
  install script bridges it to `fd`).
- **pipx** — installs `complexipy` and `lizard` for the complexity signs (neither
  is packaged in Debian/Ubuntu nor in Mason). The install script takes care of
  both.
- **A Nerd Font** — for the icons in the statusline, file tree and outline.
  Install one (e.g. *FiraCode Nerd Font*) and select it in your terminal.

LSP servers, formatters and linters are **not** system packages: Mason installs
them automatically on first launch (see below).

### Installing Neovim without sudo (AppImage)

If you only have a user account (no sudo) and the system Neovim is too old, grab
the official AppImage into `~/.local/bin`:

```sh
mkdir -p ~/.local/bin
curl -L https://github.com/neovim/neovim/releases/download/v0.11.4/nvim-linux-x86_64.appimage -o ~/.local/bin/nvim
chmod +x ~/.local/bin/nvim
```

Then make sure `~/.local/bin` comes **first** on your `PATH`, or a system
`nvim` in `/usr/bin` will keep shadowing it:

```sh
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.bashrc   # ~/.zshrc for zsh
source ~/.bashrc
hash -r                                    # drop the shell's cached nvim path
command -v nvim && nvim --version | head -1   # should print .../.local/bin/nvim and v0.11.4
```

`hash -r` matters: the shell caches where it first found `nvim`, so without it
you'd keep launching the old one even after fixing `PATH`. If `command -v nvim`
still points at `/usr/bin/nvim`, run `type -a nvim` to see the order. Once it
reports 0.11.4, (re-)run the bootstrap script below. (If the AppImage complains
about FUSE, run `~/.local/bin/nvim --appimage-extract` and use the extracted
`squashfs-root/usr/bin/nvim`.)

## Installation

Back up any existing Neovim config first:

    mv ~/.config/nvim ~/.config/nvim.backup 2>/dev/null || true

Then:

1. Clone this repository straight into your config directory:

   `git clone https://github.com/juanmitaboada/nvim ~/.config/nvim`

2. Run the bootstrap script. On Debian/Ubuntu it installs any *missing* system
   packages (nothing to install → it skips apt/sudo entirely), checks your
   Neovim version, links the repo into place, and pre-syncs the plugins. It
   also asks whether to enable the optional features (Copilot, WakaTime) on
   this machine — see [Optional features](#optional-features-copilot--wakatime):

   `~/.config/nvim/install-neovim.sh`

   It is safe to re-run anytime: it skips whatever is already in place and only
   does what's missing. (On other distros, install the same packages by hand and
   skip this step.)

3. Launch Neovim. Mason installs the LSP servers, formatters and linters on
   this first run — watch progress with `:Mason`:

   `nvim`

4. Authenticate Copilot (first time only, and **only if you enabled Copilot**):

   `:Copilot setup`

5. You are ready to go. Run `:checkhealth` anytime to verify everything.

## Shortcuts

`<leader>` is the **space bar**. These are the everyday shortcuts; there are a
few more in the config files.

| Shortcut            | Description                                                | Provided by  |
|:-------------------:|:-----------------------------------------------------------|:------------:|
| `*` / `#`           | Search word under the cursor forward / backward            | vim          |
| `n` / `N`           | Repeat search next / previous                              | vim          |
| `<C-p>`             | Open files (fuzzy finder)                                  | Telescope    |
| `<leader>ff`        | Find files                                                 | Telescope    |
| `<leader>fg`        | Live grep across the project (replaces `:Ack`)            | Telescope    |
| `<leader>fb` / `Alt+Up` | Switch between open buffers                            | Telescope    |
| `<leader>fh`        | Search the help                                            | Telescope    |
| `<leader>fr`        | Resume the last Telescope search                          | Telescope    |
| `Alt+Right` / `Alt+Left` | Next / previous buffer                                | vim          |
| `Alt+Down`          | Close current buffer                                       | vim          |
| `F3`                | Toggle the symbol outline                                  | aerial       |
| `F4`                | Toggle the file tree                                       | nvim-tree    |
| `F8`                | Save the session in the current folder                    | vim          |
| `Enter`             | Go to definition of the symbol under the cursor           | LSP          |
| `Backspace`         | Jump back (pop the tag stack)                              | vim          |
| `gd` / `gD`         | Go to definition / declaration                            | LSP          |
| `gr`                | List references                                            | LSP          |
| `gi`                | Go to implementation                                       | LSP          |
| `K`                 | Hover documentation                                       | LSP          |
| `<leader>rn`        | Rename symbol                                              | LSP          |
| `<leader>ca`        | Code action                                               | LSP          |
| `<leader>ws`        | Search workspace symbols                                   | LSP          |
| `]d` / `[d`         | Next / previous diagnostic                                | LSP          |
| `<leader>e`         | Show the diagnostic under the cursor in a float           | LSP          |
| `<leader>m`         | Run mypy on the current buffer (results to quickfix)      | mypy.lua     |
| `:ComplexityToggle` | Show / hide the complexity grades in the sign column      | complexity.lua |
| `<leader>gs`        | Git status                                                 | fugitive     |
| `<leader>gb`        | Git blame                                                  | fugitive     |
| `<leader>gd`        | Git diff (split)                                           | fugitive     |
| `Tab`               | Accept the inline Copilot suggestion                      | Copilot      |
| `F12`               | Open the Copilot panel with alternatives                  | Copilot      |
| `<leader>cc`        | Open Copilot Chat                                          | CopilotChat  |
| `<leader>ce`        | Explain the selection / buffer                            | CopilotChat  |
| `<leader>cr`        | Review the selection (visual mode)                        | CopilotChat  |
| `<leader>cf`        | Suggest a fix for the selection (visual mode)             | CopilotChat  |
| `<C-Up>` / `<C-Down>` | Move the current line / block up / down                 | vim          |
| `<C-Left>` / `<C-Right>` | Unindent / indent the current line / block            | vim          |
| `<C-j>`             | Reformat the buffer as JSON (`python -m json.tool`)      | vim          |
| `F2`                | Expand the snippet under the cursor (insert mode)         | LuaSnip      |
| `<C-b>` / `<C-z>`   | Jump forward / backward between snippet placeholders     | LuaSnip      |

## Snippets

Snippets are powered by [LuaSnip](https://github.com/L3MON4D3/LuaSnip) with the
[friendly-snippets](https://github.com/rafamadriz/friendly-snippets) collection,
so the usual triggers for many languages are available out of the box. In
Python, for example, type a trigger such as `def`, `class`, `for`, `while`,
`with`, `try` or `ifmain` and press `F2` to expand it, then use `<C-b>` / `<C-z>`
to jump between the placeholders.

## Optional features (Copilot & WakaTime)

Two plugins are tied to personal accounts, so they are **off by default** and
never load on a fresh checkout, a server, or anyone else's machine:

- **GitHub Copilot** (`copilot.vim` + `CopilotChat.nvim`) — needs a Copilot
  subscription, and Node.js + npm.
- **WakaTime** (`vim-wakatime`) — needs a WakaTime account and `~/.wakatime.cfg`.

The defaults live in `lua/features.lua`. A machine opts in by dropping a
git-ignored `local.lua` next to it — that is, at `lua/local.lua` inside your
config dir (usually **`~/.config/nvim/lua/local.lua`**) — which overrides them:

```lua
-- ~/.config/nvim/lua/local.lua  (not committed)
return {
  copilot = true,
  wakatime = true,
}
```

Each flag is independent — set only the ones you want. With a flag off, the
corresponding plugin is neither installed nor loaded (lazy.nvim skips it via
`enabled = false`) and its keybindings stay unmapped, so there is nothing to
disable and nothing phones home.

The easiest way is to let the bootstrap script create it (answer *yes* when it
asks). To do it by hand, or to change your mind later:

```sh
# enable both on this machine
echo 'return { copilot = true, wakatime = true }' > ~/.config/nvim/lua/local.lua
```

Then run `:Lazy sync` (or restart Neovim) to pull the plugins in — or delete the
file to go back to the defaults. This is the only file you manage per machine;
everything else is shared.

## AI assistance (Copilot)

> Copilot is an [optional feature](#optional-features-copilot--wakatime), off by
> default. The rest of this section applies once you've enabled it via
> `lua/local.lua`.

Inline suggestions from GitHub Copilot appear automatically while typing; press
`Tab` to accept one, or `F12` to open the panel with several alternatives. Run
`:Copilot setup` once to authenticate.

For a conversation about your code, open Copilot Chat with `<leader>cc`. Note
that the chat does **not** see your code unless you hand it some context:

- Add `#buffer` at the start of your message to include the whole current file,
  e.g. `#buffer why does line 4 fail?`.
- Or make a visual selection first and use `<leader>ce` (explain), `<leader>cf`
  (suggest a fix) or `<leader>cr` (review) — these act on the selection.

Without one of those, Copilot will only ask you to paste the relevant code.

## Per-project linting (pylint) and type checking (mypy)

To keep noise down, pylint and mypy are **opt-in per project** instead of
running everywhere:

- **pylint** runs through `nvim-lint` only when the project provides its own
  configuration (e.g. a `.pylintrc`), using the project's virtualenv when one is
  detected.
- **mypy** never runs automatically. Run it on demand with `<leader>m` (or the
  `:Mypy` command) on the current Python buffer; results land in the quickfix
  list, where `Enter` jumps to each error.

## Complexity grades in the sign column

Every function graded B or worse gets a letter in the sign column, on the
line where it starts, coloured by how complex it is (B green, C/D yellow,
E/F red). Grade A is not shown: a simple function needs no marker. The
grade is recomputed from the buffer contents when the file is opened and on
every save, asynchronously.

| Filetype    | Tool                                                   | Metric     | A   | B    | C     | D     | E     | F    |
|:------------|:-------------------------------------------------------|:-----------|:---:|:----:|:-----:|:-----:|:-----:|:----:|
| Python      | [complexipy](https://github.com/rohaquinlop/complexipy) | cognitive  | ≤5  | ≤10  | ≤15   | ≤25   | —     | >25  |
| C / C++     | [lizard](https://github.com/terryyin/lizard)            | cyclomatic | ≤5  | ≤10  | ≤20   | ≤30   | ≤40   | >40  |

- Cognitive complexity penalises nesting, so it tracks how hard a function is
  to *read*; cyclomatic complexity counts independent paths (how many tests
  full branch coverage needs).
- Complexipy anchors the grade on the first decorator when there is one, and
  nested functions count towards their parent. Lizard lists nested functions
  on their own.
- The grades are not diagnostics: they don't show up in `]d` / `[d` or the
  quickfix list, and they have the lowest sign priority, so a git or
  diagnostic sign on the same line hides them.
- The tools are looked up in the project's virtualenv first, then in Mason,
  then on `$PATH` / pipx's bin dir. Install them once with
  `pipx install complexipy` and `pipx install lizard`; if one is missing you
  get a single warning per session and nothing else happens.
- `:ComplexityToggle` switches the feature off / on for the session.
- To show grade A too (or hide B), change `MIN_GRADE` at the top of
  `lua/commands/complexity.lua`.
- Colours link to `DiagnosticOk` / `DiagnosticWarn` / `DiagnosticError`;
  override the `ComplexityA` … `ComplexityF` highlight groups to change them.

## Plugins in use

| Plugin | Description |
|:------|:------------|
| [lazy.nvim](https://github.com/folke/lazy.nvim) | Plugin manager (bootstrapped automatically) |
| [nvim-lspconfig](https://github.com/neovim/nvim-lspconfig) | Configuration for the native LSP client |
| [mason.nvim](https://github.com/williamboman/mason.nvim) | Installer for LSP servers, formatters and linters |
| [mason-lspconfig](https://github.com/williamboman/mason-lspconfig.nvim) | Bridges Mason and lspconfig |
| [mason-tool-installer](https://github.com/WhoIsSethDaniel/mason-tool-installer.nvim) | Auto-installs the configured tools |
| [nvim-cmp](https://github.com/hrsh7th/nvim-cmp) | Completion engine (with LSP, buffer, path and snippet sources) |
| [LuaSnip](https://github.com/L3MON4D3/LuaSnip) | Snippet engine |
| [friendly-snippets](https://github.com/rafamadriz/friendly-snippets) | Ready-made snippet collection for many languages |
| [copilot.vim](https://github.com/github/copilot.vim) | GitHub Copilot inline suggestions *(optional, off by default)* |
| [CopilotChat.nvim](https://github.com/CopilotC-Nvim/CopilotChat.nvim) | Conversational Copilot inside Neovim *(optional, off by default)* |
| [telescope.nvim](https://github.com/nvim-telescope/telescope.nvim) | Fuzzy finder for files, grep, buffers, symbols and more |
| [telescope-fzf-native](https://github.com/nvim-telescope/telescope-fzf-native.nvim) | Native fzf sorter for Telescope |
| [plenary.nvim](https://github.com/nvim-lua/plenary.nvim) | Lua utility library used by several plugins |
| [nvim-tree.lua](https://github.com/nvim-tree/nvim-tree.lua) | File system explorer |
| [aerial.nvim](https://github.com/stevearc/aerial.nvim) | Symbol outline / code structure view |
| [lualine.nvim](https://github.com/nvim-lualine/lualine.nvim) | Statusline |
| [nvim-web-devicons](https://github.com/nvim-tree/nvim-web-devicons) | File-type icons (needs a Nerd Font) |
| [gitsigns.nvim](https://github.com/lewis6991/gitsigns.nvim) | Git change signs in the gutter |
| [vim-fugitive](https://github.com/tpope/vim-fugitive) | Git commands from inside Neovim |
| [nvim-treesitter](https://github.com/nvim-treesitter/nvim-treesitter) | Syntax highlighting and parsing |
| [indent-blankline](https://github.com/lukas-reineke/indent-blankline.nvim) | Indentation guides |
| [conform.nvim](https://github.com/stevearc/conform.nvim) | Formatting (black, shfmt, …) |
| [nvim-lint](https://github.com/mfussenegger/nvim-lint) | Linting (pylint, shellcheck, yamllint, …) |
| [nvim-autopairs](https://github.com/windwp/nvim-autopairs) | Automatic closing of quotes, brackets, etc. |
| [vim-commentary](https://github.com/tpope/vim-commentary) | Comment / uncomment lines and blocks |
| [vim-surround](https://github.com/tpope/vim-surround) | Add, change and delete surrounding pairs |
| [vim-repeat](https://github.com/tpope/vim-repeat) | Makes `.` repeat supported plugin maps |
| [vim-unimpaired](https://github.com/tpope/vim-unimpaired) | Handy bracket mappings (`[`, `]`) |
| [which-key.nvim](https://github.com/folke/which-key.nvim) | Popup that shows the available keybindings |
| [vim-wakatime](https://github.com/wakatime/vim-wakatime) | Automatic coding-time tracking (wakatime.com) *(optional, off by default)* |

## Language servers and tools

Installed automatically by Mason on first launch:

- **LSP servers:** basedpyright, ruff, clangd, rust_analyzer, zls, bashls,
  yamlls, lua_ls, marksman, dockerls.
- **Formatters / linters:** black, mypy, shfmt, pylint, shellcheck, yamllint,
  hadolint.

## Author

[Juanmi Taboada](https://juanmitaboada.com/)
