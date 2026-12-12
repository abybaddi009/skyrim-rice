#!/usr/bin/env python3
"""SKYRIM RICE control center.

A single-instance GTK4 toplevel. Hyprland's imgborders plugin draws the same
stone frame around it as every other window. Volume, battery, Wi-Fi,
Bluetooth, brightness, and microphone are read live; the Wi-Fi and Bluetooth
chevrons open the GTK4 connection panes.
"""
from __future__ import annotations

import os
import re
import subprocess
import sys
import threading
from pathlib import Path

import gi

gi.require_version("Gdk", "4.0")
gi.require_version("Gtk", "4.0")
gi.require_version("Pango", "1.0")
from gi.repository import Gdk, GLib, Gtk, Pango  # noqa: E402

CONFIG_HOME = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
SKYRIM = CONFIG_HOME / "skyrim-rice"
WIFI = SKYRIM / "scripts" / "connect-dialog.sh"

APP_ID = "org.skyrim.ControlCenter"

ICON_VOLUME = "\U000f057e"
ICON_BATTERY = "\U000f0079"
ICON_WIFI = "\U000f0928"
ICON_BLUETOOTH = "\U000f00af"
ICON_BLUETOOTH_OFF = "\U000f00b2"
ICON_BRIGHTNESS = "\U000f00e0"
ICON_MIC = "\U000f036c"
ICON_CHEVRON = "\U000f0142"


def run(args: list[str], timeout: float = 2.0) -> subprocess.CompletedProcess | None:
    try:
        return subprocess.run(
            args,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None


def pulse_state(kind: str) -> tuple[int | None, bool]:
    target = "@DEFAULT_SINK@" if kind == "sink" else "@DEFAULT_SOURCE@"
    volume = run(["pactl", f"get-{kind}-volume", target])
    mute = run(["pactl", f"get-{kind}-mute", target])
    if volume is None or volume.returncode != 0:
        return None, False
    match = re.search(r"(\d+)%", volume.stdout)
    percentage = int(match.group(1)) if match else None
    muted = bool(mute and mute.returncode == 0 and "Mute: yes" in mute.stdout)
    return percentage, muted


def battery_state() -> tuple[int | None, str | None]:
    for supply in sorted(Path("/sys/class/power_supply").glob("BAT*")):
        try:
            percentage = int((supply / "capacity").read_text().strip())
            status = (supply / "status").read_text().strip()
        except (OSError, ValueError):
            continue
        return percentage, status
    return None, None


def brightness_state() -> int | None:
    result = run(["brightnessctl", "-m"], timeout=1.0)
    if result is None or result.returncode != 0:
        return None
    fields = result.stdout.strip().split(",")
    if len(fields) < 5:
        return None
    try:
        return int(fields[-1])
    except ValueError:
        return None


def wifi_state() -> tuple[str | None, str | None, int | None, bool]:
    radio = run(["nmcli", "-t", "-f", "WIFI", "radio"])
    enabled = radio is not None and radio.returncode == 0 and radio.stdout.strip() == "enabled"
    status = run(["nmcli", "-t", "-f", "DEVICE,TYPE,STATE", "device", "status"])
    if status is None or status.returncode != 0:
        return None, None, None, enabled
    device = None
    connected = False
    for line in status.stdout.splitlines():
        fields = line.split(":")
        if len(fields) >= 3 and fields[1] == "wifi" and not fields[0].startswith("p2p-"):
            device = fields[0]
            connected = fields[2] == "connected"
            if connected:
                break
    if device is None:
        return None, None, None, enabled
    if not connected:
        return device, None, None, enabled

    # ``nmcli device wifi list`` can block for seconds while it scans. The
    # association already knows its SSID and signal; ask the driver instead.
    link = run(["iw", "dev", device, "link"], timeout=1.0)
    ssid = None
    signal = None
    if link is not None and link.returncode == 0:
        for line in link.stdout.splitlines():
            line = line.strip()
            if line.startswith("SSID:") and ssid is None:
                ssid = line.split(":", 1)[1].strip()
            elif line.startswith("signal:"):
                try:
                    dbm = int(line.split(":", 1)[1].split()[0])
                except (IndexError, ValueError):
                    continue
                signal = max(0, min(100, 2 * (dbm + 100)))
    if ssid is not None:
        return device, ssid, signal, enabled
    return device, "Connected", None, enabled


def bluetooth_state() -> tuple[bool | None, int]:
    show = run(["bluetoothctl", "show"])
    if show is None or show.returncode != 0 or "Powered:" not in show.stdout:
        return None, 0
    powered = not re.search(r"Powered:\s*no", show.stdout)
    if not powered:
        return False, 0
    devices = run(["bluetoothctl", "devices", "Connected"])
    count = 0
    if devices is not None and devices.returncode == 0:
        count = sum(1 for line in devices.stdout.splitlines() if line.startswith("Device "))
    return True, count


def css_path() -> Path:
    live = CONFIG_HOME / "control-center" / "style.css"
    if live.exists():
        return live
    theme = "realistic"
    theme_file = SKYRIM / "theme"
    try:
        theme = (theme_file.read_text().strip() or theme)
    except OSError:
        pass
    return SKYRIM / "themes" / theme / ".config" / "control-center" / "style.css"


class ControlCenterWindow(Gtk.ApplicationWindow):
    def __init__(self, application: Gtk.Application) -> None:
        super().__init__(application=application)
        self.set_title("Control Center")
        self.set_default_size(430, 560)
        self.set_resizable(False)
        self.set_decorated(False)
        self.add_css_class("control-center-window")
        self._updating = False
        self._probe_running = False
        self._timers: dict[str, int] = {}

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        root.add_css_class("control-center-box")
        self.set_child(root)

        self._build_header(root)
        self._build_rows(root)

        self._wire_sliders()

        key = Gtk.EventControllerKey()
        key.connect("key-pressed", self._on_key)
        self.add_controller(key)
        self.connect("notify::is-active", self._on_active_changed)

        GLib.timeout_add_seconds(2, self._refresh)

    def _build_header(self, root: Gtk.Box) -> None:
        handle = Gtk.WindowHandle()
        header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        header.add_css_class("control-header")
        title = Gtk.Label(label="CONTROL CENTER")
        title.add_css_class("control-title")
        title.set_xalign(0)
        title.set_hexpand(True)
        header.append(title)
        handle.set_child(header)
        root.append(handle)

    def _on_active_changed(self, window: Gtk.Window, _pspec) -> None:
        if not window.get_property("is-active") and window.get_visible():
            window.close()

    def _add_row(
        self,
        root: Gtk.Box,
        icon: str,
        title: str,
        chevron: tuple[str, Path, str] | None = None,
        slider: bool = False,
        bar: bool = False,
        switch: bool = False,
    ) -> tuple[Gtk.Label, Gtk.Scale | None, Gtk.ProgressBar | None, Gtk.Switch | None]:
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=5)
        box.add_css_class("control-row")

        head = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        icon_label = Gtk.Label(label=icon)
        icon_label.add_css_class("control-icon")
        icon_label.set_xalign(0.5)
        icon_label.set_size_request(22, -1)

        title_label = Gtk.Label(label=title)
        title_label.add_css_class("control-label")
        title_label.set_xalign(0)

        value = Gtk.Label(label="—")
        value.add_css_class("control-value")
        value.set_xalign(1)
        value.set_hexpand(True)
        value.set_ellipsize(Pango.EllipsizeMode.END)
        value.set_max_width_chars(28)

        head.append(icon_label)
        head.append(title_label)
        head.append(value)

        switch_button = None
        if switch:
            switch_button = Gtk.Switch()
            switch_button.add_css_class("control-switch")
            switch_button.set_valign(Gtk.Align.CENTER)
            head.append(switch_button)

        if chevron is not None:
            tooltip, script, mode = chevron
            button = Gtk.Button(label=ICON_CHEVRON)
            button.add_css_class("control-chevron")
            button.set_has_frame(False)
            button.set_tooltip_text(tooltip)
            button.connect("clicked", lambda _button, s=script, m=mode: self._spawn(s, m))
            head.append(button)

        box.append(head)

        scale = None
        if slider:
            scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 1)
            scale.add_css_class("control-slider")
            scale.set_draw_value(False)
            scale.set_hexpand(True)
            scale.set_size_request(-1, 18)
            box.append(scale)

        progress = None
        if bar:
            progress = Gtk.ProgressBar()
            progress.add_css_class("control-battery")
            progress.set_show_text(False)
            box.append(progress)

        root.append(box)
        return value, scale, progress, switch_button

    def _build_rows(self, root: Gtk.Box) -> None:
        self.volume_value, self.volume_scale, _, _ = self._add_row(
            root, ICON_VOLUME, "VOLUME", slider=True
        )
        self.battery_value, _, self.battery_bar, _ = self._add_row(
            root, ICON_BATTERY, "BATTERY", bar=True
        )
        self.wifi_value, _, _, self.wifi_switch = self._add_row(
            root,
            ICON_WIFI,
            "WI-FI",
            chevron=("Open Wi-Fi networks", WIFI, "wifi"),
            switch=True,
        )
        self.bluetooth_value, _, _, self.bluetooth_switch = self._add_row(
            root,
            ICON_BLUETOOTH,
            "BLUETOOTH",
            chevron=("Open Bluetooth devices", WIFI, "bluetooth"),
            switch=True,
        )
        self.brightness_value, self.brightness_scale, _, _ = self._add_row(
            root, ICON_BRIGHTNESS, "BRIGHTNESS", slider=True
        )
        self.mic_value, self.mic_scale, _, _ = self._add_row(
            root, ICON_MIC, "MICROPHONE", slider=True
        )

        self.wifi_switch.connect("state-set", self._on_wifi_switch)
        self.bluetooth_switch.connect("state-set", self._on_bluetooth_switch)

    def _wire_sliders(self) -> None:
        assert self.volume_scale is not None
        assert self.brightness_scale is not None
        assert self.mic_scale is not None
        self.volume_scale.connect("value-changed", self._on_volume)
        self.brightness_scale.connect("value-changed", self._on_brightness)
        self.mic_scale.connect("value-changed", self._on_mic)

    def _queue(self, key: str, action) -> None:
        previous = self._timers.pop(key, None)
        if previous is not None:
            GLib.source_remove(previous)

        def fire() -> bool:
            self._timers.pop(key, None)
            action()
            return False

        self._timers[key] = GLib.timeout_add(80, fire)

    def _toggle(self, commands: list[list[str]]) -> None:
        def worker() -> None:
            for command in commands:
                run(command, timeout=8.0)
            GLib.idle_add(self._kick_refresh)

        threading.Thread(target=worker, daemon=True).start()

    def _kick_refresh(self) -> bool:
        self._refresh()
        return GLib.SOURCE_REMOVE

    def _on_wifi_switch(self, _switch: Gtk.Switch, state: bool) -> bool:
        if not self._updating:
            self._toggle([["nmcli", "radio", "wifi", "on" if state else "off"]])
        return False

    def _on_bluetooth_switch(self, _switch: Gtk.Switch, state: bool) -> bool:
        if not self._updating:
            if state:
                # A soft rfkill block survives suspend and session restarts;
                # the switch owns the radio, so lift it before BlueZ commits.
                self._toggle([
                    ["rfkill", "unblock", "bluetooth"],
                    ["bluetoothctl", "power", "on"],
                ])
            else:
                self._toggle([["bluetoothctl", "power", "off"]])
        return False

    def _on_volume(self, scale: Gtk.Scale) -> None:
        if self._updating:
            return
        value = int(scale.get_value())
        self.volume_value.set_text(f"{value}%")
        self._queue(
            "volume",
            lambda: run(["pactl", "set-sink-volume", "@DEFAULT_SINK@", f"{value}%"]),
        )

    def _on_mic(self, scale: Gtk.Scale) -> None:
        if self._updating:
            return
        value = int(scale.get_value())
        self.mic_value.set_text(f"{value}%")
        self._queue(
            "mic",
            lambda: run(["pactl", "set-source-volume", "@DEFAULT_SOURCE@", f"{value}%"]),
        )

    def _on_brightness(self, scale: Gtk.Scale) -> None:
        if self._updating:
            return
        value = int(scale.get_value())
        self.brightness_value.set_text(f"{value}%")
        self._queue("brightness", lambda: run(["brightnessctl", "set", f"{value}%"]))

    def _spawn(self, script: Path, mode: str) -> None:
        try:
            subprocess.Popen(
                [str(script), mode],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
        except OSError:
            pass

    def _on_key(self, _controller, keyval, _keycode, _state) -> bool:
        if keyval == Gdk.KEY_Escape:
            self.close()
            return True
        return False

    def _refresh(self) -> bool:
        if self._probe_running:
            return True
        self._probe_running = True
        threading.Thread(target=self._probe_worker, daemon=True).start()
        return True

    def _initial_refresh(self) -> bool:
        self._refresh()
        return GLib.SOURCE_REMOVE

    def _probe_worker(self) -> None:
        state = {
            "volume": pulse_state("sink"),
            "battery": battery_state(),
            "wifi": wifi_state(),
            "bluetooth": bluetooth_state(),
            "brightness": brightness_state(),
            "mic": pulse_state("source"),
        }
        GLib.idle_add(self._apply_state, state)

    def _apply_state(self, state: dict[str, tuple]) -> bool:
        self._probe_running = False
        if not self.get_visible():
            return GLib.SOURCE_REMOVE
        self._updating = True
        try:
            volume, volume_muted = state["volume"]
            if volume is None:
                self.volume_value.set_text("Unavailable")
            else:
                suffix = " · muted" if volume_muted else ""
                self.volume_value.set_text(f"{volume}%{suffix}")
                if not self.volume_scale.has_focus():
                    self.volume_scale.set_value(volume)

            capacity, status = state["battery"]
            if capacity is None:
                self.battery_value.set_text("No battery")
                self.battery_bar.set_fraction(0.0)
            else:
                suffix = f" · {status}" if status else ""
                self.battery_value.set_text(f"{capacity}%{suffix}")
                self.battery_bar.set_fraction(max(0.0, min(1.0, capacity / 100)))

            _device, ssid, signal, wifi_on = state["wifi"]
            self.wifi_switch.set_active(wifi_on)
            self.wifi_switch.set_sensitive(_device is not None)
            if not wifi_on:
                self.wifi_value.set_text("Off")
            elif _device is None:
                self.wifi_value.set_text("No Wi-Fi")
            elif ssid is None:
                self.wifi_value.set_text("Disconnected")
            else:
                strength = f" · {signal}%" if signal is not None else ""
                self.wifi_value.set_text(f"{ssid}{strength}")

            powered, connections = state["bluetooth"]
            self.bluetooth_switch.set_active(bool(powered))
            self.bluetooth_switch.set_sensitive(powered is not None)
            if powered is None:
                self.bluetooth_value.set_text("No controller")
            elif not powered:
                self.bluetooth_value.set_text("Off")
            elif connections:
                self.bluetooth_value.set_text(f"On · {connections} connected")
            else:
                self.bluetooth_value.set_text("On")

            brightness = state["brightness"]
            if brightness is None:
                self.brightness_value.set_text("Unavailable")
                self.brightness_scale.set_sensitive(False)
            else:
                self.brightness_value.set_text(f"{brightness}%")
                self.brightness_scale.set_sensitive(True)
                if not self.brightness_scale.has_focus():
                    self.brightness_scale.set_value(brightness)

            mic, mic_muted = state["mic"]
            if mic is None:
                self.mic_value.set_text("Unavailable")
                self.mic_scale.set_sensitive(False)
            else:
                suffix = " · muted" if mic_muted else ""
                self.mic_value.set_text(f"{mic}%{suffix}")
                self.mic_scale.set_sensitive(True)
                if not self.mic_scale.has_focus():
                    self.mic_scale.set_value(mic)
        finally:
            self._updating = False
        return GLib.SOURCE_REMOVE


class ControlCenter(Gtk.Application):
    def __init__(self) -> None:
        super().__init__(application_id=APP_ID)

    def do_startup(self) -> None:
        Gtk.Application.do_startup(self)
        path = css_path()
        if path.exists():
            provider = Gtk.CssProvider()
            provider.load_from_path(str(path))
            display = Gdk.Display.get_default()
            if display is not None:
                Gtk.StyleContext.add_provider_for_display(
                    display, provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
                )

    def do_activate(self) -> None:
        window = self.props.active_window
        if window is None:
            window = ControlCenterWindow(self)
        window.present()
        GLib.timeout_add(50, window._initial_refresh)


def main() -> int:
    app = ControlCenter()
    return app.run(sys.argv)


if __name__ == "__main__":
    raise SystemExit(main())
