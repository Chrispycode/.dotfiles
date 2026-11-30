# .dotfiles and setup

## Neovim toolchain

Link `~/.config/nvim` to this checkout's `nvim/`. From the **dotfiles root**:

```sh
mise trust      # after reviewing mise.toml
mise install --locked
mise run nvim:install
mise run nvim:check
```

Mise pins Node, Ruby and LuaLS; npm uses `nvim/package-lock.json`. Bundler creates a local, ignored `Gemfile.lock` on first install and reuses it on subsequent installs. Fresh checkouts can resolve different gem versions. The Ruby gems live under `nvim/.bundle/`; neither your personal `~/Gemfile` nor the project's bundle is changed. Keep `nvim` and Qt's `qmlls6` available on PATH. `:Pkg` (or `<leader>lp`) runs the same tasks from the editor, including a sessionizer-started instance, or updates plugins via `vim.pack`.

For intentional upgrades change the relevant manifest, refresh its lockfile, review the diff, then rerun install/check. `mise.lock` covers Linux x64 and macOS arm64/x64; regenerate it with `mise lock` after changing a runtime pin. The package tasks do not update manifests.

![preview](./others/preview.png) 

