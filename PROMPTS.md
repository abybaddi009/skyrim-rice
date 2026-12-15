# Wallpaper generation prompts

Use these with an external image model. Generate original art only: no game
screenshots, logos, characters, or UI. The compositor, lock screen, and
installer already expect the filenames below.

## Output contract

| Output | Size | Format | Notes |
|---|---|---|---|
| Desktop, one per hold | 2560x1440 (16:9) | PNG, sRGB | Opaque. `cover`-cropped by hyprpaper. |
| Lock overlay | 2560x1440 (16:9) | PNG with alpha (RGBA) | Centre must be transparent; baked into every hold lock composite. |
| Launcher frame | 860x650 (4:3-ish) | PNG, sRGB | Opaque journal plate. Masthead and footer composited locally. |

Desktop paths:

```
themes/realistic/assets/wallpapers/tundra.png     workspace I · Whiterun
themes/realistic/assets/wallpapers/marsh.png      workspace II · Morthal
themes/realistic/assets/wallpapers/pine.png       workspace III · Falkreath
themes/realistic/assets/wallpapers/coast.png      workspace IV · Solitude
themes/realistic/assets/wallpapers/volcanic.png   workspace V · Windhelm
themes/realistic/assets/wallpapers/autumn.png     workspace VI · Riften
themes/realistic/assets/wallpapers/stone.png      workspace VII · Markarth
themes/realistic/assets/wallpapers/glacier.png    workspace VIII · Winterhold
themes/realistic/assets/lock/wordwall.png  lock word-wall layer
```

If you generate only one desktop image, generate the Whiterun/tundra prompt
and save it as `themes/realistic/assets/wallpapers/tundra.png`. Workspace I uses it by default.
Do not run `scripts/make_wallpaper.py` or `scripts/make_lock_art.py` after
placing these files unless you want the procedural versions back; they
overwrite the PNGs.

## Shared desktop prompt

Paste this before each hold-specific paragraph.

> Original cinematic matte painting for a dark Nordic fantasy desktop
> wallpaper. Cold northern wilderness at night, heavy atmosphere, strong
> atmospheric perspective, layered depth, volumetric mist, low-key lighting,
> weathered stone and snow. Painterly digital illustration with visible
> brushwork and fine film grain, not flat vector art or clip art. Palette:
> charcoal `#0a1218`, deep water `#101c23`, slate `#1a2630`, steel shadow
> `#2f3f4a`, cold steel `#8b99a5`, aged bronze `#b8975a`, muted gold
> `#c9a86a`, parchment `#e6dccb`, sparse rune teal `#6fd0b8`, ember
> `#d98e5c`. 16:9 composition, horizon low, vast dark sky, layered mountain
> ridges, detailed conifer silhouettes, weathered standing stones with faint
> engraved Elder Futhark marks. Keep the top 5% of the frame calm and dark:
> the status bar sits there. No text, no Latin letters, no UI, no HUD, no
> logos, no watermark, no signature, no frame, no people, no characters, no
> dragons, no game screenshot, no recognizable copyrighted location.
> Original artwork in a cold northern mythic mood.

### Negative prompt (desktop)

> Latin text, English text, typography, large glowing rune rows, UI, HUD, logo,
> watermark, signature, border, frame, people, characters, dragons, game
> screenshot, flat vector, clip art, cartoon, low resolution, blurry, JPEG
> artifacts, oversaturated, neon, heavy bloom, lens flare, busy sky behind
> the top edge

## Hold prompts

### I · Whiterun — tundra

Frozen open tundra under a deep teal night sky. A wide aurora of muted green
and pale cyan ribbons crosses the upper sky, two small moons, a distant
snow-capped mountain range, sparse wind-bent pines, and a ring of ancient
standing stones half-buried in snow. Wind-blown snow streaks near the
ground; thin mist collects in the valley. Cold, open, quiet, epic scale.

### II · Morthal — marsh

A drowned northern marsh at night. Still black water mirrors a low, hazy
moon; twisted dead pines and mossy stone markers rise from the shallows.
Thick low fog, cold green-black water, faint fireflies, reeds, and a single
distant lantern glow. Damp, claustrophobic, beautiful decay. No snow.

### III · Falkreath — pine forest

A dense ancient pine forest under a pale moon. Tall trunks recede into blue
mist; moonlight falls in soft shafts between branches; snow patches and
frosted stones; a forgotten stone marker with faded runes. Deep green,
charcoal, and cold steel, with a little bronze from the moon. Quiet, solemn,
vast forest depth.

### IV · Solitude — coast

A high northern sea coast at night. Black water, white surf, sea cliffs,
and a distant lighthouse beam cutting through mist. A pale aurora over the
horizon, cold salt spray, seabirds as small silhouettes. The sea occupies the
lower third; the sky is deep blue-green and mostly calm. Windy, remote,
romantic. No city, no ships close up.

### V · Windhelm — volcanic coast

A harsh volcanic tundra at night. Basalt crags and black sand, thin rivers
of ember-orange lava, falling ash, snow on the high peaks, and a smoke-hazed
sky. Warm ember glow low in the frame against cold blue-black stone; the
aurora is absent or faint. Ash and steam, not a firestorm. Severe, ancient,
unforgiving.

### VI · Riften — autumn

A calm lake in an autumn forest at dusk. Golden birch and rust-red maples,
fallen leaves on dark water, low mist between trunks, a cold blue evening
sky, and a thin crescent moon. Warm amber highlights against charcoal and
steel. Still water reflections, quiet melancholy, no buildings.

### VII · Markarth — stone

A deep stone canyon at night. Sheer cliffs, carved stone arches and tiers
built into the rock, thin waterfalls catching cold teal light, bronze-lit
stone, and mist rising from a river below. A narrow strip of sky with cold
stars. Monumental, vertical, carved, severe. No modern city, no signage.

### VIII · Winterhold — glacier

A blue glacier field under an aurora. Cracks and crevasses in pale ice, snow
ridges, frozen sea in the distance, and sharp ice shards in the foreground.
Cold cyan, steel, and white, with a faint teal aurora and a low moon. Vast,
silent, crystalline. No buildings.

## Lock overlay prompt

**Must be an RGBA PNG with transparency.** The clock and password field sit
in the centre of the screen; the centre must be fully transparent.

> Original cinematic fantasy overlay for a screen lock, 2560x1440, 16:9,
> transparent PNG with alpha. A massive dark basalt word wall frames the
> image: carved stone blocks run along the bottom third and wrap up the left
> and right edges, leaving a large empty transparent arch or window in the
> centre 60% of the image. Sparse Elder Futhark runes are engraved into the
> stone, lit by a warm bronze underlight from below and a pale teal rim
> light from above. The runes are canonical Elder Futhark: angular
> straight-line staves, no invented glyphs, no bind-runes. Keep the
> inscriptions eroded and irregular: vertical columns and isolated marks,
> not dense rows of glowing letters. Avoid the God of War / Jötnar shrine
> look. Frost crystals, snow dust, and thin ice veins gather at the extreme
> outer edges; fine cracks and chipped stone detail. The inner
> edge of the stone fades to transparent; the central area is 100% alpha
> clear. Painterly cinematic matte painting, detailed, moody, low-key. No
> Latin letters, no English words, no readable text, no UI, no HUD, no
> characters, no dragons, no logo, no watermark, no opaque panel over the
> centre, no solid black background, no border rectangle, no flat vector,
> no clip art.

### Negative prompt (lock)

> English text, Latin letters, readable words, typography, UI, HUD, logo,
> watermark, signature, characters, dragons, opaque centre, solid black
> background, full-frame black rectangle, visible rectangular border, flat
> vector, clip art, God of War, Jötnar shrine, dense glowing rune rows,
> invented glyphs, bind-runes, Elder Scrolls dragon script, neon runes,
> repeated rune bands, low resolution, blurry, JPEG artifacts,
> oversaturated, neon, heavy bloom

If the model cannot output alpha, generate the overlay on a flat pure-black
background and keep it out of the rice until it has been keyed to
transparency; an opaque black image would hide the scene behind it.

## Launcher frame prompt

Generate the blank plate only, then composite the launcher title, subtitle,
and footer locally with Cinzel and EB Garamond. The model must not invent
letters or runes that read as words.

- Model: `google/gemini-nano-banana-3`, `1K`, `4:3`, one image.
- Destination: `themes/realistic/assets/chrome/journal.png`, 860x650.
- Post: `cover` crop, desaturate, darken toward charcoal, vignette; draw
  `THE BOOK OF FATE`, `DRAGONBORN'S JOURNAL · SKYRIM`, and the key hints in
  bronze, steel, and muted steel.

> A grand, dark fantasy guild journal panel for a desktop launcher, 4:3 landscape, symmetrical and centered. Heavy blackened steel and charcoal leather cover, aged dark parchment inset, a precise double border of antique bronze and cold steel, square corners, engraved geometric Elder Futhark-like marks in the four corners and along the edges. Subtle frost crystals, fine scratches, worn leather grain, one restrained warm gold highlight. Empty dark central field for UI text, no objects in the middle. Low-key cinematic lighting, deep contrast, muted charcoal #0a1218, steel #2f3f4a, bronze #b8975a, parchment #e6dccb. No readable text, no letters, no numbers, no words, no UI, no buttons, no logo, no game logo, no characters, no creatures, no dragons, no weapons, no glowing magic, no bright colors, no rounded corners, no gloss, no drop shadows.

### Negative prompt (launcher)

> text, letters, numbers, runes forming words, typography, UI, buttons, labels,
> logo, watermark, signature, characters, creatures, dragons, weapons,
> game screenshot, bright colors, neon, gloss, rounded corners, heavy bloom,
> busy centre, low resolution, JPEG artifacts

## Placement

Put the generated files in `generated/` (desktop PNGs) with any names; keep
headers if you like. Then run:

```sh
python3 scripts/import_generated.py
```

It matches wallpapers by keyword in the filename (tundra, marsh, pine,
lighthouse, volcanic, autumn, stone, glacier), fills any leftovers in sorted
order, normalises them to 2560x1440 sRGB, and writes the exact filenames
above. The lock overlay is the single PNG whose name mentions lock/rune/
overlay or that has an alpha channel; it is saved to
`themes/realistic/assets/lock/wordwall.png`. Then:

```sh
./install.sh
```

That copies wallpapers to `~/.config/hypr/wallpapers/` and keeps the theme
art (including the lock composites under `assets/lock/` and the journal plate
under `assets/chrome/`) in the installed theme store. `hold.py` applies the
active hold's wallpaper. For a live test without reinstalling:

```sh
cp themes/realistic/assets/wallpapers/*.png ~/.config/hypr/wallpapers/
hyprctl hyprpaper wallpaper ",$HOME/.config/hypr/wallpapers/tundra.png,cover"
```

`assets/holds.json` is the source of truth for which scene belongs to which
workspace. Keep those scene names; `scripts/hold.py`, the lock screen, and
`install.sh` all read them.
