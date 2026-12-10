#!/usr/bin/env python3
"""Waybar/lock clock: maps today's real date onto the Tamrielic calendar.

Default output is the realistic long form; ``--short`` is the pixel-bar
form.  Both themes share this one script.
"""
import datetime
import sys

MONTHS = [
    "Morning Star", "Sun's Dawn", "First Seed", "Rain's Hand",
    "Second Seed", "Mid Year", "Sun's Height", "Last Seed",
    "Hearthfire", "Frostfall", "Sun's Dusk", "Evening Star",
]


def ordinal(n: int) -> str:
    if 10 <= n % 100 <= 20:
        return f"{n}th"
    return f"{n}{ {1: 'st', 2: 'nd', 3: 'rd'}.get(n % 10, 'th') }"


def main() -> None:
    today = datetime.date.today()
    # 360-day year, 30-day months
    day_of_year = today.timetuple().tm_yday
    day = (day_of_year * 360 // 366) % 30 + 1
    month = (day_of_year * 12 // 366) % 12
    year = 201  # 4E 201 — the year the dragon returns

    if "--short" in sys.argv[1:]:
        print(f"{day:02d} {MONTHS[month].upper()} · 4E {year}")
    else:
        print(f"{ordinal(day)} of {MONTHS[month]}, 4E {year}")


if __name__ == "__main__":
    main()
