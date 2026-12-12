#!/usr/bin/env python3
"""SKYRIM RICE connection dialogs.

Two GTK4 toplevels share this file:

    connect_dialog.py wifi        scanned networks, inline PSK entry
    connect_dialog.py bluetooth   known devices, scan, connect/disconnect

Rofi stays for the launcher, window switcher and reference pages. The pane is
an undecorated floating toplevel, so Hyprland's imgborders frames it exactly
like the control center and calendar.
"""
from __future__ import annotations

import os
import re
import subprocess
import sys
import threading
from dataclasses import dataclass
from pathlib import Path

import gi

gi.require_version("Gdk", "4.0")
gi.require_version("Gtk", "4.0")
gi.require_version("Pango", "1.0")
from gi.repository import Gdk, GLib, Gtk, Pango  # noqa: E402

CONFIG_HOME = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
SKYRIM = CONFIG_HOME / "skyrim-rice"
APP_IDS = {"wifi": "org.skyrim.WifiDialog", "bluetooth": "org.skyrim.BluetoothDialog"}
ICON_WIFI = "\U000f0928"
ICON_BLUETOOTH = "\U000f00af"
ICON_SCAN = "\U000f0437"
ICON_POWER = "\U000f0425"


def run(args: list[str], timeout: float = 4.0) -> subprocess.CompletedProcess | None:
    try:
        return subprocess.run(args, capture_output=True, text=True, timeout=timeout)
    except (OSError, subprocess.TimeoutExpired):
        return None


def current_theme() -> str:
    try:
        theme = (SKYRIM / "theme").read_text().strip()
    except OSError:
        theme = ""
    return theme if theme in ("realistic", "pixel") else "realistic"


def ui_asset(name: str) -> Path:
    return SKYRIM / "themes" / current_theme() / "assets" / "ui" / name


def css_path() -> Path:
    live = CONFIG_HOME / "connect-dialog" / "style.css"
    if live.exists():
        return live
    return SKYRIM / "themes" / current_theme() / ".config" / "connect-dialog" / "style.css"


@dataclass(frozen=True)
class Network:
    ssid: str
    signal: int
    security: str
    active: bool


@dataclass(frozen=True)
class Device:
    mac: str
    name: str
    connected: bool


# ---------------------------------------------------------------------------
# NetworkManager
# ---------------------------------------------------------------------------

_FIELD = re.compile(r"(?<!\\):")


def nmcli_fields(line: str) -> list[str]:
    return [field.replace("\\:", ":").replace("\\\\", "\\") for field in _FIELD.split(line)]


def wifi_radio_on() -> bool:
    result = run(["nmcli", "-t", "-f", "WIFI", "radio"])
    return result is not None and result.returncode == 0 and result.stdout.strip() == "enabled"


def wifi_device() -> str | None:
    result = run(["nmcli", "-t", "-f", "DEVICE,TYPE", "device", "status"])
    for line in (result.stdout.splitlines() if result else []):
        device, _, kind = line.partition(":")
        if kind == "wifi" and not device.startswith("p2p-"):
            return device
    return None


def wifi_networks() -> list[Network]:
    if not wifi_radio_on():
        return []
    result = run(
        ["nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list", "--rescan", "yes"],
        timeout=15.0,
    )
    if result is None or result.returncode != 0:
        return []
    pooled: dict[str, Network] = {}
    for line in result.stdout.splitlines():
        fields = nmcli_fields(line)
        if len(fields) < 4:
            continue
        in_use, ssid, signal, security = fields[0], fields[1], fields[2], ":".join(fields[3:])
        if not ssid:
            continue
        try:
            strength = int(signal)
        except ValueError:
            strength = 0
        active = in_use.strip() == "*"
        guard = "" if security.strip() in ("", "--") else security.strip()
        previous = pooled.get(ssid)
        if previous is None:
            pooled[ssid] = Network(ssid, strength, guard, active)
        elif strength > previous.signal:
            pooled[ssid] = Network(ssid, strength, guard, previous.active or active)
        elif active and not previous.active:
            pooled[ssid] = Network(previous.ssid, previous.signal, previous.security, True)
    return sorted(pooled.values(), key=lambda net: (not net.active, -net.signal, net.ssid.lower()))


def wifi_profiles() -> list[str]:
    result = run(["nmcli", "-t", "-f", "UUID,TYPE", "connection", "show"])
    profiles = []
    for line in (result.stdout.splitlines() if result else []):
        uuid, _, kind = line.partition(":")
        if kind == "802-11-wireless":
            profiles.append(uuid)
    return profiles


def profile_for(ssid: str) -> str | None:
    for uuid in wifi_profiles():
        result = run(["nmcli", "-t", "-g", "802-11-wireless.ssid", "connection", "show", uuid], timeout=2.0)
        if result is not None and result.returncode == 0 and result.stdout.strip() == ssid:
            return uuid
    return None


def profile_key_mgmt(uuid: str) -> str:
    result = run(
        ["nmcli", "-t", "-g", "802-11-wireless-security.key-mgmt", "connection", "show", uuid],
        timeout=2.0,
    )
    return result.stdout.strip() if result is not None and result.returncode == 0 else ""


def connect_wifi(ssid: str, password: str | None) -> tuple[bool, str]:
    """Write the PSK into the profile, then activate.

    `nmcli device wifi connect` reuses an existing profile without replacing an
    agent-owned PSK; with no keyring that activation stalls at need-auth. The
    dialog always stores the secret the user just typed.
    """
    uuid = profile_for(ssid)
    if uuid is not None:
        if password:
            prop = "wifi-sec.sae-password" if profile_key_mgmt(uuid) == "sae" else "wifi-sec.psk"
            saved = run(["nmcli", "connection", "modify", uuid, prop, password], timeout=5.0)
            if saved is None or saved.returncode != 0:
                return False, "COULD NOT SAVE THE PASSWORD"
        result = run(["nmcli", "connection", "up", uuid], timeout=45.0)
    else:
        command = ["nmcli", "device", "wifi", "connect", ssid]
        if password:
            command += ["password", password]
        result = run(command, timeout=45.0)
    if result is None:
        return False, "NETWORKMANAGER DID NOT ANSWER"
    if result.returncode == 0:
        return True, ""
    detail = (result.stderr or result.stdout).strip().splitlines()
    return False, detail[-1] if detail else "CONNECTION FAILED"


def disconnect_wifi() -> tuple[bool, str]:
    device = wifi_device()
    if device is None:
        return False, "NO WI-FI DEVICE"
    result = run(["nmcli", "device", "disconnect", device], timeout=10.0)
    if result is not None and result.returncode == 0:
        return True, ""
    return False, "COULD NOT DISCONNECT"


def set_wifi_radio(on: bool) -> bool:
    result = run(["nmcli", "radio", "wifi", "on" if on else "off"], timeout=5.0)
    return result is not None and result.returncode == 0


# ---------------------------------------------------------------------------
# BlueZ
# ---------------------------------------------------------------------------


def bluetooth_state() -> bool | None:
    result = run(["bluetoothctl", "show"], timeout=3.0)
    if result is None or "Powered:" not in result.stdout:
        return None
    return "Powered: yes" in result.stdout


def bluetooth_connected(mac: str) -> bool:
    result = run(["bluetoothctl", "info", mac], timeout=2.0)
    return result is not None and "Connected: yes" in result.stdout


def bluetooth_devices() -> list[Device]:
    result = run(["bluetoothctl", "devices"], timeout=3.0)
    devices = []
    for line in (result.stdout.splitlines() if result else []):
        match = re.match(r"Device ([0-9A-Fa-f:]{17}) (.+)$", line)
        if match:
            devices.append(Device(match.group(1), match.group(2), bluetooth_connected(match.group(1))))
    return sorted(devices, key=lambda device: (not device.connected, device.name.lower()))


def bluetooth_scan() -> None:
    run(["bluetoothctl", "--timeout", "8", "scan", "on"], timeout=12.0)


def bluetooth_toggle(device: Device) -> tuple[bool, str]:
    verb = "disconnect" if device.connected else "connect"
    result = run(["bluetoothctl", verb, device.mac], timeout=20.0 if verb == "connect" else 6.0)
    if result is None:
        return False, "BLUETOOTH DID NOT ANSWER"
    text = f"{result.stdout}\n{result.stderr}"
    if "Failed" in text or "not available" in text:
        detail = [line for line in text.splitlines() if "Failed" in line or "not available" in line]
        return False, detail[0] if detail else "DEVICE ACTION FAILED"
    return True, ""


def power_bluetooth() -> bool:
    run(["rfkill", "unblock", "bluetooth"], timeout=2.0)
    result = run(["bluetoothctl", "power", "on"], timeout=5.0)
    return result is not None and result.returncode == 0


# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------


class ConnectWindow(Gtk.ApplicationWindow):
    def __init__(self, application: Gtk.Application, mode: str) -> None:
        super().__init__(application=application)
        self.mode = mode
        self._busy = False
        self._idle_status = "LOADING…"
        self._was_active = False
        self.set_title("Wi-Fi" if mode == "wifi" else "Bluetooth")
        self.set_default_size(470, 560)
        self.set_resizable(False)
        self.set_decorated(False)
        self.add_css_class("connect-window")

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        root.add_css_class("connect-box")
        self.set_child(root)
        self._build_header(root)

        self.stack = Gtk.Stack()
        self.stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE)
        self.stack.set_vexpand(True)

        list_page = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.scrolled = Gtk.ScrolledWindow()
        self.scrolled.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        self.scrolled.set_vexpand(True)
        self.list_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.list_box.add_css_class("connect-list")
        self.scrolled.set_child(self.list_box)
        list_page.append(self.scrolled)
        self.stack.add_named(list_page, "list")
        self.stack.add_named(self._build_auth_page(), "auth")
        root.append(self.stack)

        footer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        footer.add_css_class("connect-footer")
        self.status = Gtk.Label(label="LOADING…")
        self.status.add_css_class("connect-status")
        self.status.set_xalign(0)
        self.status.set_hexpand(True)
        self.status.set_wrap(True)
        footer.append(self.status)
        self.spinner = Gtk.Spinner()
        self.spinner.set_visible(False)
        footer.append(self.spinner)
        root.append(footer)

        key = Gtk.EventControllerKey()
        key.connect("key-pressed", self._on_key)
        self.add_controller(key)
        self.connect("notify::is-active", self._on_active_changed)

    # -- construction -----------------------------------------------------

    def _build_header(self, root: Gtk.Box) -> None:
        handle = Gtk.WindowHandle()
        header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        header.add_css_class("connect-header")
        header.append(self._image("wifi-24.png" if self.mode == "wifi" else "bluetooth-24.png",
                                  ICON_WIFI if self.mode == "wifi" else ICON_BLUETOOTH, 24))
        title = Gtk.Label(label="WI-FI" if self.mode == "wifi" else "BLUETOOTH")
        title.add_css_class("connect-title")
        title.set_xalign(0)
        title.set_hexpand(True)
        header.append(title)
        self.scan_button = Gtk.Button()
        self.scan_button.add_css_class("connect-icon")
        self.scan_button.set_has_frame(False)
        self.scan_button.set_tooltip_text("Scan again")
        self.scan_button.set_child(self._image("scan-24.png", ICON_SCAN, 24))
        self.scan_button.connect("clicked", self._on_scan)
        header.append(self.scan_button)
        handle.set_child(header)
        root.append(handle)
        rule = ui_asset("rule-ornament.png")
        if rule.is_file():
            ornament = Gtk.Picture.new_for_filename(str(rule))
            ornament.set_content_fit(Gtk.ContentFit.SCALE_DOWN)
            ornament.set_can_shrink(True)
            ornament.set_size_request(-1, 14)
            ornament.set_hexpand(True)
            ornament.set_can_target(False)
            ornament.add_css_class("connect-rule")
            root.append(ornament)

    def _build_auth_page(self) -> Gtk.Box:
        page = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        page.add_css_class("connect-auth")
        self.auth_title = Gtk.Label(label="PASSWORD")
        self.auth_title.add_css_class("connect-subtitle")
        self.auth_title.set_xalign(0)
        page.append(self.auth_title)
        self.password = Gtk.Entry()
        self.password.add_css_class("connect-entry")
        self.password.set_visibility(False)
        self.password.set_input_purpose(Gtk.InputPurpose.PASSWORD)
        self.password.set_placeholder_text("PASSWORD")
        self.password.connect("activate", self._on_password)
        page.append(self.password)
        buttons = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        back = Gtk.Button(label="BACK")
        back.add_css_class("connect-action")
        back.connect("clicked", lambda _button: self._show_list())
        buttons.append(back)
        confirm = Gtk.Button(label="CONNECT")
        confirm.add_css_class("connect-action")
        confirm.set_hexpand(True)
        confirm.connect("clicked", self._on_password)
        buttons.append(confirm)
        page.append(buttons)
        self.auth_error = Gtk.Label(label="")
        self.auth_error.add_css_class("connect-error")
        self.auth_error.set_xalign(0)
        self.auth_error.set_wrap(True)
        page.append(self.auth_error)
        return page

    def _image(self, asset: str, fallback: str, size: int) -> Gtk.Widget:
        path = ui_asset(asset)
        if path.is_file():
            image = Gtk.Image.new_from_file(str(path))
            image.set_pixel_size(size)
            return image
        label = Gtk.Label(label=fallback)
        label.add_css_class("connect-icon-fallback")
        return label

    def _action_row(self, asset: str, label: str, handler) -> None:
        button = Gtk.Button()
        button.add_css_class("connect-action-row")
        button.set_has_frame(False)
        inner = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        inner.append(self._image(asset, ICON_POWER, 24))
        text = Gtk.Label(label=label)
        text.add_css_class("connect-action-label")
        text.set_xalign(0)
        inner.append(text)
        button.set_child(inner)
        button.connect("clicked", lambda _button: handler())
        self.list_box.append(button)

    def _row_button(self, name: str, meta: str, active: bool, handler) -> Gtk.Button:
        button = Gtk.Button()
        button.add_css_class("connect-row")
        button.set_has_frame(False)
        body = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        title = Gtk.Label(label=name)
        title.add_css_class("connect-name")
        if active:
            title.add_css_class("active")
        title.set_xalign(0)
        title.set_ellipsize(Pango.EllipsizeMode.END)
        caption = Gtk.Label(label=meta)
        caption.add_css_class("connect-meta")
        if active:
            caption.add_css_class("active")
        caption.set_xalign(0)
        body.append(title)
        body.append(caption)
        button.set_child(body)
        button.connect("clicked", handler)
        return button

    # -- loading ------------------------------------------------------------

    def refresh(self, scan: bool = False) -> None:
        if self._busy:
            return
        self._busy = True
        self.spinner.set_visible(True)
        self.spinner.start()
        self.scan_button.set_sensitive(False)
        self.status.set_text("SCANNING…" if scan else "READING…")
        threading.Thread(target=self._worker, args=(scan,), daemon=True).start()

    def _worker(self, scan: bool) -> None:
        if self.mode == "wifi":
            radio = wifi_radio_on()
            state = {
                "kind": "wifi",
                "radio": radio,
                "device": wifi_device(),
                "nets": wifi_networks() if radio else [],
            }
        else:
            powered = bluetooth_state()
            if scan and powered:
                bluetooth_scan()
                powered = bluetooth_state()
            state = {
                "kind": "bluetooth",
                "powered": powered,
                "devices": bluetooth_devices() if powered else [],
            }
        GLib.idle_add(self._apply, state)

    def _clear(self) -> None:
        child = self.list_box.get_first_child()
        while child is not None:
            following = child.get_next_sibling()
            self.list_box.remove(child)
            child = following

    def _apply(self, state: dict) -> bool:
        self._busy = False
        self.spinner.stop()
        self.spinner.set_visible(False)
        self._clear()
        if state["kind"] == "wifi":
            self._apply_wifi(state)
        else:
            self._apply_bluetooth(state)
        return GLib.SOURCE_REMOVE

    def _apply_wifi(self, state: dict) -> None:
        radio = state["radio"]
        device = state["device"]
        self.scan_button.set_sensitive(radio and device is not None)
        if not radio:
            self._set_status("WI-FI IS OFF")
            self._action_row("power-24.png", "TURN ON WI-FI", lambda: self._power_wifi())
            return
        if device is None:
            self._set_status("NO WI-FI DEVICE")
            return
        networks = state["nets"]
        if not networks:
            self._set_status("NO NETWORKS IN RANGE")
            return
        active = next((network for network in networks if network.active), None)
        self._set_status(f"ACTIVE · {active.ssid}" if active else "SELECT A NETWORK")
        for network in networks:
            meta = f"{network.signal}%  ·  {network.security or 'OPEN'}"
            if network.active:
                meta += "  ·  CONNECTED"
            self.list_box.append(
                self._row_button(network.ssid, meta, network.active,
                                 lambda _button, net=network: self._on_network(net))
            )

    def _apply_bluetooth(self, state: dict) -> None:
        powered = state["powered"]
        self.scan_button.set_sensitive(bool(powered))
        if powered is None:
            self._set_status("NO BLUETOOTH CONTROLLER")
            return
        if not powered:
            self._set_status("BLUETOOTH IS OFF")
            self._action_row("power-24.png", "TURN ON BLUETOOTH", self._power_bluetooth)
            return
        devices = state["devices"]
        connected = sum(1 for device in devices if device.connected)
        if devices:
            suffix = f" · {connected} CONNECTED" if connected else ""
            self._set_status(f"{len(devices)} KNOWN{suffix}")
        else:
            self._set_status("NO KNOWN DEVICES · SCAN")
        for device in devices:
            meta = device.mac + ("  ·  CONNECTED" if device.connected else "")
            self.list_box.append(
                self._row_button(device.name, meta, device.connected,
                                 lambda _button, dev=device: self._toggle_device(dev))
            )

    def _set_status(self, text: str) -> None:
        self._idle_status = text
        self.status.set_text(text)

    # -- actions ------------------------------------------------------------

    def _on_scan(self, _button: Gtk.Button) -> None:
        self.refresh(scan=True)

    def _on_network(self, network: Network) -> None:
        if self._busy:
            return
        if network.active:
            self._start(disconnect_wifi, self._after_disconnect, f"DISCONNECTING · {network.ssid}")
        elif not network.security:
            self._start(lambda: connect_wifi(network.ssid, None), self._after_connect,
                        f"CONNECTING · {network.ssid}")
        else:
            self.auth_title.set_text(f"PASSWORD · {network.ssid}")
            self.auth_error.set_text("")
            self.password.set_text("")
            self.stack.set_visible_child_name("auth")
            self.scan_button.set_sensitive(False)
            self.status.set_text(f"CONNECT TO {network.ssid}")
            self.password.grab_focus()

    def _on_password(self, _widget) -> None:
        if self._busy:
            return
        ssid = self.auth_title.get_text().removeprefix("PASSWORD · ")
        password = self.password.get_text()
        if not password:
            self.auth_error.set_text("ENTER THE NETWORK PASSWORD")
            return
        self.auth_error.set_text("")
        self._start(lambda: connect_wifi(ssid, password), self._after_connect,
                    f"CONNECTING · {ssid}")

    def _start(self, work, report, status: str) -> None:
        if self._busy:
            return
        self._busy = True
        self.spinner.set_visible(True)
        self.spinner.start()
        self.scan_button.set_sensitive(False)
        self.status.set_text(status)

        def worker() -> None:
            GLib.idle_add(self._finish, report, work())

        threading.Thread(target=worker, daemon=True).start()

    def _finish(self, report, result) -> bool:
        self._busy = False
        self.spinner.stop()
        self.spinner.set_visible(False)
        self.scan_button.set_sensitive(True)
        report(result)
        return GLib.SOURCE_REMOVE

    def _after_connect(self, result: tuple[bool, str]) -> None:
        ok, detail = result
        if ok:
            self.close()
            return
        self.status.set_text(detail)
        if self.stack.get_visible_child_name() == "auth":
            self.auth_error.set_text(detail)

    def _after_disconnect(self, result: tuple[bool, str]) -> None:
        ok, detail = result
        if not ok:
            self.status.set_text(detail)
            return
        self.refresh()

    def _toggle_device(self, device: Device) -> None:
        if self._busy:
            return
        verb = "DISCONNECTING" if device.connected else "CONNECTING"
        self._start(lambda: bluetooth_toggle(device), self._after_device, f"{verb} · {device.name}")

    def _after_device(self, result: tuple[bool, str]) -> None:
        ok, detail = result
        if not ok:
            self.status.set_text(detail)
        self.refresh()

    def _power_wifi(self) -> None:
        self._busy = True
        self.spinner.start()
        self.status.set_text("TURNING WI-FI ON…")

        def worker() -> None:
            set_wifi_radio(True)
            GLib.idle_add(self._finish, lambda _result: self.refresh(), True)

        threading.Thread(target=worker, daemon=True).start()

    def _power_bluetooth(self) -> None:
        self._busy = True
        self.spinner.start()
        self.status.set_text("TURNING BLUETOOTH ON…")

        def worker() -> None:
            power_bluetooth()
            GLib.idle_add(self._finish, lambda _result: self.refresh(), True)

        threading.Thread(target=worker, daemon=True).start()

    # -- navigation ---------------------------------------------------------

    def _show_list(self) -> None:
        self.stack.set_visible_child_name("list")
        self.scan_button.set_sensitive(True)
        self.password.set_text("")
        self.auth_error.set_text("")
        self.status.set_text(self._idle_status)

    def _on_key(self, _controller, keyval, _keycode, _state) -> bool:
        if keyval != Gdk.KEY_Escape:
            return False
        if self.stack.get_visible_child_name() == "auth":
            self._show_list()
        else:
            self.close()
        return True

    def _on_active_changed(self, window: Gtk.Window, _pspec) -> None:
        if window.get_property("is-active"):
            self._was_active = True
        elif self._was_active and window.get_visible():
            window.close()


class ConnectApp(Gtk.Application):
    def __init__(self, mode: str) -> None:
        super().__init__(application_id=APP_IDS[mode])
        self.mode = mode

    def do_startup(self) -> None:
        Gtk.Application.do_startup(self)
        path = css_path()
        if path.exists():
            provider = Gtk.CssProvider()
            provider.load_from_path(str(path))
            display = Gdk.Display.get_default()
            if display is not None:
                Gtk.StyleContext.add_provider_for_display(
                    display, provider, Gtk.STYLE_PROVIDER_PRIORITY_USER + 1
                )

    def do_activate(self) -> None:
        window = self.props.active_window
        if window is None:
            window = ConnectWindow(self, self.mode)
        window.present()
        window.refresh()


def main() -> int:
    mode = sys.argv[1] if len(sys.argv) > 1 else ""
    if mode not in APP_IDS:
        print("usage: connect_dialog.py wifi|bluetooth", file=sys.stderr)
        return 2
    return ConnectApp(mode).run([sys.argv[0]])


if __name__ == "__main__":
    raise SystemExit(main())
