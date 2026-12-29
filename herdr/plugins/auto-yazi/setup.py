"""Split the invoking pane: left keeps the shell (optionally runs a command),
right runs yazi. Invoked by Herdr as `setup.py <mode>` via uv (tomllib needs Python 3.11+)."""

import fcntl
import json
import os
import shlex
import shutil
import subprocess
import sys
import tomllib

HERDR = os.environ.get("HERDR_BIN_PATH", "herdr")
HERE = os.path.dirname(os.path.abspath(__file__))

DEFAULTS = {
    "layout": {"enabled": True, "left_ratio": 0.65, "direction": "right"},
    "terminal_yazi": {"left_command": "", "right_command": "yazi"},
    "claude_yazi": {"left_command": "claude", "right_command": "yazi"},
    "behavior": {"focus_left": True},
}
MODES = ("terminal_yazi", "claude_yazi")


def herdr(*args):
    out = subprocess.run([HERDR, *args], capture_output=True, text=True)
    if out.returncode != 0:
        raise RuntimeError(f"herdr {' '.join(args)}: {out.stderr.strip() or out.stdout.strip()}")
    return json.loads(out.stdout)["result"] if out.stdout.strip() else {}


def notify(title, body=""):
    subprocess.run([HERDR, "notification", "show", title, "--body", body], capture_output=True)


def config_path():
    d = os.environ.get("HERDR_PLUGIN_CONFIG_DIR")
    if d and os.path.exists(os.path.join(d, "config.toml")):
        return os.path.join(d, "config.toml")
    return os.path.join(HERE, "config.toml")


def load_config(path):
    """Merge user config over DEFAULTS. Bad values fall back to the default and are reported."""
    try:
        with open(path, "rb") as f:
            user = tomllib.load(f)
    except FileNotFoundError:
        user = {}
    except tomllib.TOMLDecodeError as e:
        return DEFAULTS, [f"{path}: {e}"]

    cfg, problems = {}, []
    for section, defaults in DEFAULTS.items():
        given = user.get(section, {})
        cfg[section] = {}
        for key, default in defaults.items():
            value = given.get(key, default) if isinstance(given, dict) else default
            if type(value) is not type(default) and not (isinstance(default, float) and type(value) is int):
                problems.append(f"{section}.{key}: expected {type(default).__name__}")
                value = default
            cfg[section][key] = value

    ratio = float(cfg["layout"]["left_ratio"])
    if not 0.2 <= ratio <= 0.8:
        problems.append(f"layout.left_ratio {ratio} not in 0.2-0.8")
        ratio = DEFAULTS["layout"]["left_ratio"]
    cfg["layout"]["left_ratio"] = ratio
    if cfg["layout"]["direction"] not in ("right", "down"):
        problems.append(f"layout.direction {cfg['layout']['direction']!r} not right/down")
        cfg["layout"]["direction"] = "right"
    return cfg, problems


def pane_busy(pane_id):
    info = herdr("pane", "process-info", "--pane", pane_id)["process_info"]
    return info["foreground_process_group_id"] != info["shell_pid"]


def foreground_name(pane_id):
    procs = herdr("pane", "process-info", "--pane", pane_id)["process_info"]["foreground_processes"]
    return procs[0]["name"] if procs else ""


def neighbor(pane_id, direction):
    try:
        return herdr("pane", "neighbor", "--pane", pane_id, "--direction", direction)["neighbor"].get("neighbor_pane_id")
    except RuntimeError:
        return None


def missing_binary(command):
    return command and not shutil.which(shlex.split(command)[0]) and shlex.split(command)[0]


def execute(mode, cfg, pane_id):
    layout, commands = cfg["layout"], cfg[mode]
    left, right = commands["left_command"].strip(), commands["right_command"].strip()

    for cmd in (left, right):
        if name := missing_binary(cmd):
            notify("auto-yazi", f"'{name}' not found in PATH. Nothing changed.")
            return

    # Duplicate guard: the pane already has the right-hand tool next to it.
    other = neighbor(pane_id, layout["direction"])
    if right and other and foreground_name(other) == os.path.basename(shlex.split(right)[0]):
        notify("auto-yazi", f"{shlex.split(right)[0]} is already open next to this pane.")
        return

    # Never type into a pane that is running something other than its shell.
    if left and pane_busy(pane_id):
        notify("auto-yazi", "This pane is busy. Run it from an idle shell.")
        return

    cwd = herdr("pane", "get", pane_id)["pane"]["cwd"]
    focus = "--no-focus" if cfg["behavior"]["focus_left"] else "--focus"
    # Herdr's ratio is the share kept by the original (left/top) pane.
    new = herdr("pane", "split", pane_id, "--direction", layout["direction"],
                "--ratio", str(layout["left_ratio"]), "--cwd", cwd, focus)["pane"]["pane_id"]

    if right:
        herdr("pane", "run", new, right)
    if left:
        herdr("pane", "run", pane_id, left)


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in MODES:
        sys.exit(f"usage: setup.py {{{'|'.join(MODES)}}}")
    mode = sys.argv[1]

    pane_id = os.environ.get("HERDR_PANE_ID")
    if not pane_id:
        ctx = json.loads(os.environ.get("HERDR_PLUGIN_CONTEXT_JSON") or "{}")
        pane_id = (ctx.get("focused_pane") or ctx.get("pane") or {}).get("pane_id")
    if not pane_id:
        sys.exit("auto-yazi: no pane in invocation context")

    cfg, problems = load_config(config_path())
    if problems:
        notify("auto-yazi: config problem, using defaults", "; ".join(problems))
    if not cfg["layout"]["enabled"]:
        return

    # Lock so a double key press cannot split twice.
    state = os.environ.get("HERDR_PLUGIN_STATE_DIR") or HERE
    os.makedirs(state, exist_ok=True)
    with open(os.path.join(state, "lock"), "w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        execute(mode, cfg, pane_id)


if __name__ == "__main__":
    main()
