#!/usr/bin/env python3
"""Waybar clock: maps today's real date onto the Tamrielic calendar."""
import datetime

MONTHS = [
    "Morning Star", "Sun's Dawn", "First Seed", "Rain's Hand",
    "Second Seed", "Mid Year", "Sun's Height", "Last Seed",
    "Hearthfire", "Frostfall", "Sun's Dusk", "Evening Star",
]


def main() -> None:
    today = datetime.date.today()
    # 360-day year, 30-day months
    day_of_year = today.timetuple().tm_yday
    day = (day_of_year * 360 // 366) % 30 + 1
    month = (day_of_year * 12 // 366) % 12
    year = 201  # 4E 201 — the year the dragon returns
    print(f"{day:02d} {MONTHS[month].upper()} · 4E {year}")


if __name__ == "__main__":
    main()
