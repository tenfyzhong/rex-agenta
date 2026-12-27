# rex-agenta

Open the [Agenta](https://github.com/tenfyzhong/agenta) live dashboard from Rex.
Press your prefix (normally `Ctrl+S`), release it, then press `a`. The shortcut
works in both normal and terminal mode. You can also run **Open Agenta
Dashboard** from the command palette.

- With no open dashboard in this Rex session, the shortcut opens and selects
  a new tab running `agenta dashboard`. Agenta can select a matching team or show
  its team list. Press `q` to close the dashboard.
- With one dashboard, the shortcut goes back to that tab. This includes tabs
  opened automatically by Agenta when it dispatches tasks.
- With several dashboards, select one in the Rex picker. Cancel to stay put.

## Configure with rexpack

Place this repository at `~/.config/rex/dev/rex-agenta`. Install an Agenta
build that supports `agenta dashboard`. The shortcut uses the `prefix` and
`terminal_prefix` modes from
[rex-tmux-keybinds](https://github.com/tenfyzhong/rex-tmux-keybinds).

Save the following as `~/.config/rex/plugins/rex-agenta.lua` in a
[rexpack](https://github.com/tenfyzhong/rexpack) configuration that loads
the `plugins` directory.

```lua
return {
    name = "rex-agenta",
    dir = "dev/rex-agenta",
    dependencies = {"rex-tmux-keybinds"},
    config = function()
        require("rex-agenta").setup({
            key = "a",
            executable = "/opt/homebrew/bin/agenta",
        })
    end,
}
```

Set `executable` to your Agenta binary, or omit it to look up `agenta` on
the Rex server's PATH. Change `key` to a free key after the prefix. For
an action-only setup, set `key = false` and remove the dependency if you
do not use rex-tmux-keybinds. Bind `agenta_dashboard` to a key of your choice.

Remove any earlier standalone dashboard script from your Rex startup
configuration to avoid registering the action twice. Run the following
commands to load the plugin and inspect both bindings.

```fish
rex config check
rex config reload
rex keymap | grep agenta_dashboard
```

## Tests

Run `make test-deps` with LuaRocks, then `make test` with LuaJIT or
`make test LUA=lua5.1`. The unit tests use a local LuaUnit installation.

With Python 3, Rex and Agenta on PATH, `make integration` starts a disposable
Rex server, checks the rendered dashboard, and verifies that the second
shortcut reuses its tab. It reads your local Agenta service. To check your
installed rexpack configuration in the disposable server, run

```fish
env REX_AGENTA_TEST_CONFIG="$HOME/.config/rex/init.lua" make integration
```
