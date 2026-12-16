#!/usr/bin/env python3
# Adapted from d1rshan/supershell (MIT, Copyright (c) 2026 d1rshan).
"""Run a BlueZ action with an interactive pairing agent; JSON lines for QML."""
import json
import os
import pty
import re
import selectors
import signal
import subprocess
import sys
import time

ANSI = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")


def emit(kind, **values):
    print(json.dumps(dict(kind=kind, **values)), flush=True)


def run_cli(*args, interactive=False):
    master, slave = pty.openpty()
    command = ["bluetoothctl", "--agent", "KeyboardDisplay"] if interactive else ["bluetoothctl", *args]
    process = subprocess.Popen(
        command,
        stdin=slave, stdout=slave, stderr=slave,
        env=dict(os.environ, LC_ALL="C", TERM="dumb"),
    )
    os.close(slave)
    output = ""
    pending = ""
    awaiting_reply = False
    input_open = interactive
    command_sent = False
    quit_sent = False
    selector = selectors.DefaultSelector()
    selector.register(master, selectors.EVENT_READ, "output")
    if interactive:
        try:
            selector.register(sys.stdin, selectors.EVENT_READ, "input")
        except PermissionError:
            # Noninteractive launchers may supply /dev/null as stdin.
            input_open = False
    deadline = time.monotonic() + 75
    try:
        while time.monotonic() < deadline:
            for key, _ in selector.select(0.2):
                if key.data == "input":
                    line = sys.stdin.readline()
                    if not line:
                        selector.unregister(sys.stdin)
                        input_open = False
                        if awaiting_reply:
                            raise RuntimeError("Pairing cancelled.")
                        continue
                    reply = json.loads(line).get("reply", "")
                    # Only agent answers go to the terminal; never CLI commands.
                    if reply in ("yes", "no") or re.fullmatch(r"[0-9]{1,16}", reply):
                        os.write(master, (reply + "\n").encode())
                        awaiting_reply = False
                        emit("prompt", text="", input=False)
                    continue
                try:
                    data = os.read(master, 65536)
                except OSError:
                    data = b""
                if not data:
                    selector.unregister(master)
                    continue
                clean = ANSI.sub("", data.decode(errors="replace")).replace("\r", "")
                output += clean
                pending += clean
                # In command mode bluetoothctl may issue Pair before its agent
                # has registered. Wait for registration in an interactive session.
                if interactive and not command_sent and "Agent registered" in output:
                    os.write(master, (" ".join(args) + "\n").encode())
                    command_sent = True
                if interactive and command_sent and not quit_sent and (
                    "Pairing successful" in output or "Failed to pair" in output
                    or re.search(r"Device [^\n]+ not available", output)
                ):
                    os.write(master, b"quit\n")
                    quit_sent = True
                # Agent questions do not end with a newline. Inspect chunks,
                # retaining partial questions until their complete prompt arrives.
                question = re.search(r"(?:\[agent\]\s*)?((?:Confirm passkey|Authorize service|Accept pairing|Request authorization)[^\n]*\(yes/no\):\s*)", pending, re.I)
                pin = re.search(r"(?:\[agent\]\s*)?(Enter (?:PIN code|passkey)[^\n]*:\s*)", pending, re.I)
                display = re.search(r"\[agent\]\s*(?:PIN code|Passkey):\s*([^\n]+)\n", pending)
                if interactive and (question or pin):
                    if not input_open:
                        raise RuntimeError("Pairing cancelled.")
                    awaiting_reply = True
                    match = question or pin
                    emit("prompt", text=match.group(1).strip(), input=bool(pin))
                    pending = pending[match.end():]
                elif interactive and display:
                    emit("display", text="Enter on your device: " + display.group(1).strip())
                    pending = pending[display.end():]
                elif len(pending) > 8192:
                    pending = pending[-4096:]
            if process.poll() is not None and master not in [k.fd for k in selector.get_map().values()]:
                break
        else:
            raise RuntimeError("Timed out. Wake the device or put it in pairing mode, then retry.")
        process.wait(timeout=2)
        failures = re.findall(r"(?:Failed to [^\n]+|Device [^\n]+ not available|No default controller available)", output)
        if process.returncode or failures:
            detail = failures[-1] if failures else "Bluetooth command failed."
            if "Authentication" in detail or "Authentication" in output:
                detail = "Pairing rejected. Put the device in pairing mode and disconnect it from other phones or laptops, then retry."
            elif "not available" in detail or "page-timeout" in detail:
                detail = "Device unavailable. Bring it nearby and wake it, then retry."
            raise RuntimeError(detail)
        return output
    finally:
        if process.poll() is None:
            process.terminate()
            try:
                process.wait(timeout=2)
            except subprocess.TimeoutExpired:
                process.kill()
                process.wait()
        selector.close()
        os.close(master)


def main():
    action, address = sys.argv[1:]
    if action not in ("pair", "connect", "disconnect", "remove") or not re.fullmatch(r"(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}", address):
        raise RuntimeError("Invalid Bluetooth action.")
    if action == "pair":
        emit("status", text="Pairing…")
        run_cli("pair", address, interactive=True)
        # Paired may describe a temporary key. Bonded confirms that BlueZ
        # stored the pairing for the next connection.
        info = run_cli("info", address)
        if "Bonded: yes" not in info:
            raise RuntimeError("Pairing was not saved. Put the device in pairing mode and retry.")
        emit("status", text="Connecting…")
        run_cli("trust", address)
        # Connected only means the ACL link is up. Connect is still required
        # to establish audio/HID profiles after Pair's service discovery.
        run_cli("connect", address)
    elif action == "connect":
        emit("status", text="Connecting…")
        run_cli("trust", address)
        run_cli("connect", address)
    else:
        emit("status", text="Disconnecting…" if action == "disconnect" else "Forgetting…")
        run_cli(action, address)
    emit("done")


if __name__ == "__main__":
    def terminate(_signum, _frame):
        raise RuntimeError("Cancelled.")
    signal.signal(signal.SIGTERM, terminate)
    try:
        main()
    except (RuntimeError, ValueError, OSError) as error:
        emit("error", text=str(error))
        sys.exit(1)
