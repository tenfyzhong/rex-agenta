"""Exercise the Rex action with a disposable Rex server and Agenta daemon."""

import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest


ROOT = Path(__file__).resolve().parents[1]


class LiveDashboard(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(dir="/tmp", prefix="rex-agenta-")
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        socket = root / "rex.sock"
        self.endpoint = "unix://" + str(socket)
        self.env = {k: v for k, v in os.environ.items() if not k.startswith(("REX_", "AGENTA_"))}
        self.env["REX_SERVER"] = self.endpoint
        self.env["AGENTA_HOME"] = str(root / "agenta")
        self.env["XDG_DATA_HOME"] = str(root / "data")
        self.env["XDG_CONFIG_HOME"] = str(root / "config")
        paths = json.loads(subprocess.check_output(["agenta", "paths"], env=self.env, timeout=5))
        self.assertEqual(Path(paths["data"]), root / "agenta")
        self.assertFalse(self.daemon_running())
        # Cleanups run in reverse order. Close Rex before stopping the daemon.
        self.addCleanup(self.stop_daemon)
        config = os.environ.get("REX_AGENTA_TEST_CONFIG")
        if not config:
            config = root / "init.lua"
            executable = shutil.which("agenta")
            module = ROOT / "lua/rex-agenta/init.lua"
            config.write_text(
                'rex.mode("prefix", {exclusive = true})\n'
                'rex.mode("terminal_prefix", {exclusive = true})\n'
                f'local plugin = dofile({json.dumps(str(module))})\n'
                f'plugin.setup({{executable = {json.dumps(executable)}}})\n'
            )
        self.server = subprocess.Popen([
            "rex", "server", "run", "--listen", self.endpoint, "--log-level", "warn",
            "--state-dir", root / "state", "--config", config, "--restore=false", "--max-sessions", "1",
        ], env=self.env)
        self.addCleanup(self.stop_server)
        self.wait_for(socket.exists, "Rex did not start")

    def daemon_running(self):
        status = subprocess.check_output(["agenta", "status", "--json"], env=self.env, timeout=5)
        return json.loads(status)["running"]

    def stop_daemon(self):
        subprocess.check_output(["agenta", "stop"], env=self.env, timeout=5)
        until = time.monotonic() + 5
        while self.daemon_running():
            if time.monotonic() >= until:
                self.fail("The temporary Agenta daemon did not stop")
            time.sleep(0.1)

    def stop_server(self):
        self.server.terminate()
        try:
            self.server.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.server.kill()
            self.server.wait()

    def wait_for(self, predicate, message):
        until = time.monotonic() + 10
        while self.server.poll() is None and time.monotonic() < until:
            if predicate():
                return
            time.sleep(0.1)
        self.fail(message)

    def cli(self, *args):
        return subprocess.check_output(
            ["rex", "--autostart=false", "-S", self.endpoint, *args],
            env=self.env, text=True, timeout=12,
        )

    def api(self, method, **args):
        return json.loads(self.cli("api", "call", method, json.dumps(args)))

    def test_open_and_reuse(self):
        session = json.loads(self.cli("new", "rex-agenta-test", "--json", "--shell=none", "--", "/bin/sleep", "60"))
        sid = session["session_id"]
        source = session["initial_windows"][0]["block_ids"][0]
        bindings = json.loads(self.cli("keymap", "--json"))["bindings"]
        for mode in ("prefix", "terminal_prefix"):
            # Start both the create and reuse paths from the original tab.
            self.api("session.focus_block", session_id=sid, block_id=source)
            self.assertEqual(self.api("session.view", session_id=sid)["active_window_id"],
                             session["initial_windows"][0]["window_id"])
            binding = next(b for b in bindings if b.get("mode") == mode and b["keys"] == ["a"])
            self.assertEqual(binding["action"], "agenta_dashboard")
            result = self.api("client.action", action=binding["action"], origin="key", session_id=sid, block_id=source)
            blocks = self.api("session.list_blocks", session_id=sid)["blocks"]
            self.assertEqual(len(blocks), 2)
            tab, = [b for b in blocks if b["label"] == "Agenta Dashboard: Team picker"]
            self.assertEqual(result["client_actions"], [{
                "action": "session.select", "args": {"session_id": sid, "window_id": tab["window_id"]},
            }])
            view = self.api("session.view", session_id=sid)
            self.assertEqual(view["active_window_id"], tab["window_id"], mode)
            active = next(w for w in view["windows"] if w["window_id"] == view["active_window_id"])
            self.assertEqual(active["focused_block_id"], tab["block_id"])
            if mode == "prefix":
                original = tab["block_id"]
                self.wait_for(
                    lambda: "Agenta / " in self.cli("capture", "-s", sid, "-b", original),
                    "The Agenta dashboard did not render",
                )

                def terminal(method):
                    return self.api("com.superlogical.terminal." + method, session_id=sid,
                                    block_id=original, args={})

                self.assertEqual(terminal("title")["title"], "Agenta Dashboard")
                self.assertTrue(self.daemon_running())
                rows = self.cli("capture", "-s", sid, "-b", original).splitlines()
                self.assertEqual(len(rows), terminal("size")["rows"])
                self.assertTrue(rows[-1].strip(), "The last terminal row must contain shortcuts")
            else:
                self.assertEqual(tab["block_id"], original)


if __name__ == "__main__":
    unittest.main()
