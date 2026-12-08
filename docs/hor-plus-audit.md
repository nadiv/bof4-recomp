# Hor+ audit: opening route

Partial audit of SLUS-01324 for [#108](https://github.com/nadiv/bof4-recomp/issues/108).
This is a scene sample, not a complete list of widescreen exceptions.
The audit build uses port revision `de94de6` and its pinned `ps-recomp`
revision `8ae0031c`. No rendering changes were made.

Hor+ means retaining the vertical framing and center geometry while showing
more of the scene left and right. A centered HUD, larger render buffer,
mirrored ornament, or wide transition alone does not establish Hor+.

## Matched captures

The 4:3 control uses 480×360 with widescreen off; the 16:9 and 21:9 runs
use 640×360 and 840×360 with widescreen on. These are measured output sizes,
not forced game-buffer widths. At eligible 320×240 checkpoints, the game
frames were 424×240 and 560×240 in the wide runs (52 and 120 extra columns
per side). The window dumps include the touch presentation; classify the
game content from the separate game frames, not from the touch overlay or
its side fill.

| Checkpoint | Present | 16:9 | 21:9 | Evidence |
|---|---:|---|---|---|
| Boot splash | 300 | Fixed 4:3 | Fixed 4:3 | Identical 640×480 game frame |
| Opening FMV | 600 | Fixed 4:3 | Fixed 4:3 | Identical 320×240 game frame; any touch side fill is outside it |
| Post-FMV splash | 700 | Fixed 4:3 | Fixed 4:3 | Identical 640×480 game frame |
| Interactive title menu | 850 | Fixed 4:3 | Fixed 4:3 | Identical 640×480 frame after the title-menu state begins at 805 |
| Name entry | 1100 | Unclassified | Unclassified | Identical center and nonblack margins; not proof of new scene content |
| Sandflier scene `081e.0` | 2400 | Black margins in sampled shot | Black margins in sampled shot | Identical center, both extra strips entirely black |
| Sandflier scene `081e.0` | 4400 | Unclassified | Unclassified | Identical center and nonblack margins |
| Opening scene `0817.0` | 6900 | Unclassified | Unclassified | Center differs; compare the same scene state before classifying |
| Opening scene `0817.0` | 8100 | Black margins in sampled shot | Black margins in sampled shot | Identical center, both extra strips entirely black |
| Opening scene `0817.0` | 8800 | Unclassified | Unclassified | Identical center and nonblack margins |
| First controllable field `080f.0` | 25600 | Wider scene (sample) | Wider scene (sample) | Identical center, nonblack sides that are not exact mirror copies of the center edges |
| Camp menu from `080f.0` | 26000 | Decorative fill | Decorative fill | Matched menu state and center; the backdrop quads are mirrored by the port |
| Load game: empty card slots | 1050 | Decorative fill | Decorative fill | Matched slot-selection state and center; the backdrop quads are mirrored by the port |
| North Desert world map `0805.0` | 18450 | Wider scene (sample) | Wider scene (sample) | Same node and cursor state; the wider frame shows more map. The edge shading grows with it |
| Dungeon `040f.0`, first section | 18950 | Intentional black void | Intentional black void | Room is an island in a black void; see `picture_shows_void` in [graphics notes](graphics.md) |
| Battle in `040f.0` | 19450 | Wider scene (sample) | Wider scene (sample) | Same battle state; the wider frame shows more of the room at both sides |
| Battle victory, EXP and level pages | 21810 to 21930 | Unclassified | Unclassified | Identical center; both side strips hold a banded backdrop (58 to 167 colors) and are not mirrors of the center |

Of the 17 recorded checkpoints, four retain 4:3 framing, two use decorative
fill, one is a deliberate void, two have black side strips, four show wider
content, and four remain unclassified. These counts are for samples, not distinct scenes.
Black sides were also present at the sampled frames through 2600 in `081e.0`
and from 7900 through 8100 in `0817.0`. Both scenes draw into the margins in
other shots. Verify any scripted matte or fade before filing a rendering bug.
The field sample does not establish coverage of other cameras or maps.

All nine runs in the recipe below reached their frame limits. The logged
headless audio counters showed no underruns or drops where reported; this
was not a physical playback or Vulkan test.

## Static coverage and gaps

- The display path keeps the original framing when the game display is
  ineligible for widening (not 320 columns at x=0, or 24-bit display).
  Camp and memory-card ornament are designed to mirror into the sides;
  see [port changes](port-changes.md#display-and-graphics). That is
  decorative fill, not extra scene geometry.
- The [map inventory](story-and-maps.md) covers 374 field containers
  (176 D, 81 E, 56 M, 61 S); 57 lack a static path in. A container can
  have multiple sections, cameras and story states. The disc table's 30
  `SCENARIO`, 163 `BWORLD` and 202 `BMAGIC` entries are asset counts, not
  scene counts. The [disc notes](disc-files.md) identify one opening FMV;
  another `.STR` entry is not proof of another movie.
- Still needed: matched routes for later field and story checkpoints,
  world-map traversal, battles and victory, summons and skills, shops,
  minigames and fishing, credits/endings, and transitions. Prioritize
  21:9 checks around scripted cameras, sky and geometry seams. Retest the
  documented crater notch in [graphics notes](graphics.md) on this pin
  before reporting it as a current defect. Separate inaccessible or
  unresolved entries from scenes checked in play.

## Reproduce the later samples

The world map, dungeon and battle samples start from the field sample above
and run an autoplay script with `BOF4_CHEAT=1` and `BOF4_AUTO=route.txt`,
with captures from present 17900 every 50 presents (`BOF4_FRAMES=70000`):

```
timeout 40000
until field
wait 60
timeout 6000
goto 20 34
wait 300
until world
wait 200
request 040f 0 512 768 0
until field
wait 200
fight start
wait 400
quit
```

`request` stands in for the story route to `040f`, so the dungeon and its
battle are not story-accurate. The world map sample sits at present 18450,
the dungeon at 18950 and the battle at 19450.

The victory samples use the same script with `fight` and `wait 100`, `quick_victory = false` under `[battle]`, `BOF4_DUMP_FROM=19350`, and `BOF4_DUMP_EVERY=30`; every run ends at present 22245. The EXP, level-up and zenny pages occupy presents 21749 to 21962. Pixel checks matched the 4:3 center at samples 21810, 21870 and 21930, with banded, non-mirrored side strips. Whether the strips are drawn scene content or a stretched backdrop is not determined here; inspect the pictures before filing a defect.

## Reproduce the opening samples

Use the US disc locally and run from `port/` with the same binary, software
renderer, settings and initial cards for every ratio. The headless macOS
run uses Cocoa with `BOF4_TOUCH_UI` to set the exact output size. This
measures the touch composition, not the ordinary desktop presentation.
Set `[window]` with `detail = 1`, `smooth_motion = false`,
`pause_unfocused = false`, and `widescreen = false` only for 4:3. Use a new
output directory and new card paths for each run. Leave `BOF4_WIDE` unset.

```sh
input='620:0800:8,760:0800:8,810:0020:8,875:0040:8,970:0040:8,1030:0040:8,1090:0800:8,1150:0040:8,1210:0040:8'
for p in $(seq 1400 120 8600); do input="$input,$p:0020:8"; done
SDL_VIDEODRIVER=cocoa BOF4_HEADLESS=1 BOF4_GPU=sw \
  BOF4_CONFIG="$out/config.ini" BOF4_TOUCH_UI="$size" \
  BOF4_MCD="$out/s1.mcd" BOF4_MCD2="$out/s2.mcd" \
  BOF4_INPUT="$input" BOF4_FRAMES=9000 BOF4_DUMP="$out" \
  BOF4_DUMP_WINDOW=1 BOF4_DUMP_EVERY=100 BOF4_DUMP_RAM=99999 \
  BOF4_TRACE=game,perf BOF4_FLAGLOG=1 ./bof4 > "$out/log" 2>&1
```

Set `size` to `480x360`, `640x360` or `840x360` and `out` to an absolute
local directory containing that run's config. To include title present
850 and the card slot sample at 1050, replace `input` with
`620:0800:8,760:0800:8,840:2000:8,930:0040:8`, run for 1351 presents
and set `BOF4_DUMP_FROM=800` and `BOF4_DUMP_EVERY=50`.
For the field and camp samples, extend the original input loop to 24600,
append `,25820:0800:8`, and run for 26401 presents with
`BOF4_DUMP_FROM=25500` and `BOF4_DUMP_EVERY=50`. Check the state trace
and map/flag markers before comparing captures by present.
See [debugging and testing](debugging.md) for save-based replay and warps.
Keep captures, saves, generated code, and disc data outside version control.
