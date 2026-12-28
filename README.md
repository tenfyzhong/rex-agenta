# rex-agenta

Open the [Agenta](https://github.com/tenfyzhong/agenta) live dashboard from Rex.
Press your prefix (normally `Ctrl+S`), release it, then press `a`. The shortcut
works in both normal and terminal mode. You can also run **Open Agenta
Dashboard** from the command palette.

- With no open dashboard in this Rex session, the shortcut opens and selects
  a new tab running `agenta dashboard`. The tab is titled **Agenta Dashboard**.
  Rex can prepend a tab number. Press `q` to close the dashboard.
- With one dashboard, the shortcut goes back to that tab. This includes tabs
  opened automatically by Agenta when it dispatches tasks.
- With several dashboards, select one in the Rex picker. Cancel to stay put.

Press `a` in a team's dashboard to see the team list. It initially shows
teams with running, waiting or blocked tasks. Press `h` to include past
teams, and press `h` again to hide them. Shortcuts appear on the last line.

The plugin waits briefly for the new terminal to have an owner and a title
before asking Rex to show the tab. It works with Remote Control disabled.

On current Agenta builds, opening the dashboard starts the local daemon
on demand. It exits after 30 minutes of inactivity by default. Run
`agenta status` to check its state without starting it. The shortcut clears
`AGENTA_TOKEN` so the dashboard opens as the local user even from a worker.

## Configure with rexpack

Install an Agenta build that supports `agenta dashboard`. The shortcut
uses the `prefix` and `terminal_prefix` modes from
[rex-tmux-keybinds](https://github.com/tenfyzhong/rex-tmux-keybinds). Declare
that plugin separately in rexpack.

Save the following as `~/.config/rex/plugins/rex-agenta.lua` in a
[rexpack](https://github.com/tenfyzhong/rexpack) configuration that loads
the `plugins` directory.

```lua
return {
    "tenfyzhong/rex-agenta",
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
rexpack install rex-agenta
rex config check
rex config reload
rex keymap | grep agenta_dashboard
```

For local development, clone the repository into `~/.config/rex/dev/rex-agenta`
and set `dev = { path = "dev" }` in rexpack's setup options. Rexpack prefers
the local checkout while it exists. Keep the same plugin declaration.

## Tests

Run `make test-deps` with LuaRocks, then `make test` with LuaJIT or
`make test LUA=lua5.1`. The unit tests use a local LuaUnit installation.

For `make integration`, put Python 3, Rex and an Agenta build with on-demand
startup and `agenta status --json` on PATH. The test starts a disposable Rex
server and uses a temporary `AGENTA_HOME`. It checks that opening the dashboard
starts the daemon, verifies the rendered dashboard and tab reuse, then stops
both processes and removes the temporary data.

To test an installed rexpack configuration, make sure its `executable` points
to the same Agenta build as the one on PATH, then run

```fish
env REX_AGENTA_TEST_CONFIG="$HOME/.config/rex/init.lua" make integration
```
