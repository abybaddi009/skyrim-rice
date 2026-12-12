#!/usr/bin/env python3
"""SKYRIM RICE calendar.

A single-instance GTK4 toplevel opened from the Waybar date widget. The
compositor's imgborders frame is the outer stone edge; the sheet in
``control-center/style.css`` paints the interior. Today starts selected.
"""
from __future__ import annotations

import datetime
import os
from pathlib import Path

import gi

gi.require_version("Gdk", "4.0")
gi.require_version("Gtk", "4.0")
from gi.repository import Gdk, GLib, Gtk  # noqa: E402

CONFIG_HOME = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
SKYRIM = CONFIG_HOME / "skyrim-rice"
APP_ID = "org.skyrim.Calendar"

MONTHS = [
    "Morning Star", "Sun's Dawn", "First Seed", "Rain's Hand",
    "Second Seed", "Mid Year", "Sun's Height", "Last Seed",
    "Hearthfire", "Frostfall", "Sun's Dusk", "Evening Star",
]


def ordinal(n: int) -> str:
    if 10 <= n % 100 <= 20:
        return f"{n}th"
    return f"{n}{ {1: 'st', 2: 'nd', 3: 'rd'}.get(n % 10, 'th') }"


def tamrielic_date(today: datetime.date) -> str:
    day_of_year = today.timetuple().tm_yday
    day = (day_of_year * 360 // 366) % 30 + 1
    month = (day_of_year * 12 // 366) % 12
    return f"{ordinal(day)} of {MONTHS[month]}, 4E 201"


def theme_name() -> str:
    try:
        theme = (SKYRIM / "theme").read_text().strip()
    except OSError:
        theme = ""
    return theme if theme in ("realistic", "pixel") else "realistic"


def ui_asset(name: str) -> Path:
    return SKYRIM / "themes" / theme_name() / "assets" / "ui" / name


def css_path() -> Path:
    live = CONFIG_HOME / "control-center" / "style.css"
    if live.exists():
        return live
    return SKYRIM / "themes" / theme_name() / ".config" / "control-center" / "style.css"


PHASES = (
    "NEW MOON", "WAXING CRESCENT", "FIRST QUARTER", "WAXING GIBBOUS",
    "FULL MOON", "WANING GIBBOUS", "LAST QUARTER", "WANING CRESCENT",
)


def moon_phase(today: datetime.date) -> int:
    reference = datetime.date(2000, 1, 6)
    period = 29.530588853
    age = ((today - reference).days % period + period) % period
    return int(round(age / period * 8)) % 8


class CalendarWindow(Gtk.ApplicationWindow):
    def __init__(self, application: Gtk.Application) -> None:
        super().__init__(application=application)
        self.set_title("Calendar")
        self.set_default_size(430, 390)
        self.set_resizable(False)
        self.set_decorated(False)
        self.add_css_class("calendar-window")

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        root.add_css_class("calendar-box")
        self.set_child(root)

        title = Gtk.Label(label="CALENDAR")
        title.add_css_class("calendar-title")
        title.set_xalign(0)
        root.append(title)

        today = datetime.date.today()
        date_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        subtitle = Gtk.Label(label=tamrielic_date(today))
        subtitle.add_css_class("calendar-subtitle")
        subtitle.set_xalign(0)
        subtitle.set_hexpand(True)
        date_row.append(subtitle)
        phase = moon_phase(today)
        moon = ui_asset(f"moon-{phase}.png")
        if moon.is_file():
            image = Gtk.Image.new_from_file(str(moon))
            image.set_pixel_size(20)
            image.set_tooltip_text(PHASES[phase])
            date_row.append(image)
        root.append(date_row)

        calendar = Gtk.Calendar()
        calendar.add_css_class("calendar-grid")
        calendar.set_show_heading(True)
        calendar.set_show_day_names(True)
        calendar.set_show_week_numbers(False)
        calendar.set_vexpand(True)
        calendar.set_date(GLib.DateTime.new_now_local())
        root.append(calendar)

        key = Gtk.EventControllerKey()
        key.connect("key-pressed", self._on_key)
        self.add_controller(key)
        self.connect("notify::is-active", self._on_active_changed)

    def _on_active_changed(self, window: Gtk.Window, _pspec) -> None:
        if not window.get_property("is-active") and window.get_visible():
            window.close()

    def _on_key(self, _controller, keyval, _keycode, _state) -> bool:
        if keyval == Gdk.KEY_Escape:
            self.close()
            return True
        return False


class Calendar(Gtk.Application):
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
            window = CalendarWindow(self)
        window.present()


def main() -> int:
    app = Calendar()
    return app.run([])


if __name__ == "__main__":
    raise SystemExit(main())
