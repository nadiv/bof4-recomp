# Hor+ audit: opening through Sarai

Partial audit of SLUS-01324 for [#108](https://github.com/nadiv/bof4-recomp/issues/108).
This is a scene sample, not a complete list of widescreen exceptions.
The audit build uses port revision `de94de6` and its pinned `ps-recomp`
revision `8ae0031c`. The audit itself changes no rendering: every scene
sampled is already correct, so it records classifications. One follow-on
change adds the hi-res sky backdrop to the forest maps `043e`/`043f` (see
"Field-map sweep" below).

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
| Name entry | 1100 | Decorative fill | Decorative fill | Menu centered; the ornamental backdrop is mirrored into both sides, as on the camp screen |
| Sandflier intro card `081e.0` | 2400 | Scripted black card | Scripted black card | The whole frame is a black text card ("It..."); the margins are black because the screen is |
| Sandflier scene `081e.0` | 4400 | Hor+ | Hor+ | The sandflier and its grey backdrop fill both margins; center unchanged |
| Opening scene `0817.0` | 6900 | Hor+ | Hor+ | Desert, sky and sandflier with its dust plume all continue into both margins |
| Chapter title card `0817.0` | 8100 | Scripted black card | Scripted black card | The "I: Awakening" title sits on black; the margins are black because the screen is |
| Opening scene `0817.0` | 8800 | Hor+ | Hor+ | The wrecked sandflier and desert floor continue into both margins; center unchanged |
| First controllable field `080f.0` | 25600 | Hor+ | Hor+ | Center unchanged; both sides show more of the scene, not a mirror of the center edges |
| Camp menu from `080f.0` | 26000 | Decorative fill | Decorative fill | Matched menu state and center; the backdrop quads are mirrored by the port |
| Load game: empty card slots | 1050 | Decorative fill | Decorative fill | Matched slot-selection state and center; the backdrop quads are mirrored by the port |
| North Desert world map `0805.0` | 18450 | Hor+ | Hor+ | Same node and cursor state; the wider frame shows more map, and the edge shading grows with it |
| Dungeon `040f.0`, first section | 18950 | Intentional void | Intentional void | Room is an island in a black void; see `picture_shows_void` in [graphics notes](graphics.md) |
| Battle in `040f.0` | 19450 | Hor+ | Hor+ | Same battle state; both sides show more of the room |
| Battle victory, EXP and zenny pages | 21810 to 21930 | Decorative fill | Decorative fill | Center unchanged; the ornamental backdrop is mirrored into both sides, as on the camp screen |
| Sarai town `1000.0` | 19080 | Hor+ | Hor+ | Market stalls and buildings fill both margins; center unchanged |
| Sarai shop `0204.1` | 19880 | Hor+ (with void) | Hor+ (with void) | The room extends right into the margin; the left is the room's own void, black in the 4:3 view too |
| Sarai tavern `0201.0` | 20800 | Hor+ | Hor+ | The wooden interior fills both margins; center unchanged |

Of the 20 recorded checkpoints, four keep the original 4:3 framing (boot,
FMV, post-FMV splash, title menu), two are scripted black cards, four are
decorative fill (name entry, camp, card slots, victory), one is a deliberate
void (the dungeon room), and nine are Hor+. None remain unclassified. The
earlier "black margin" shots at `081e.0` 2400 and `0817.0` 8100 were
full-screen black text and title cards, confirmed by viewing the pictures;
the scene shots between them draw correctly into the margins. These counts
are for samples, not distinct scenes, and do not cover every camera or map.

Every run in the recipes below reached its frame limit. The logged
headless audio counters showed no underruns or drops where reported; this
was not a physical playback or Vulkan test.

## Field-map sweep and the void past a map edge

A later sweep used `request` to jump to eight more maps from the first field
and dumped each at all three ratios. Where the leader landed on solid ground
the scene geometry extended into both margins: the cliff canyon `0414.2` is
Hor+, and two forest maps (`043e.0`, `043f.0`) are Hor+ with black past the
map's own edge.

That black is by design, not a gap. The port draws scene geometry up to about
twelve cells past the last floor tile ([graphics notes](graphics.md),
`floor_extend`), then the void beyond it. A sky/haze backdrop can fill that
void, but it is drawn only in the hi-res target and only for maps listed in
[backdrop.odin](../port/src/qol/backdrop.odin): currently just Sarai
(`0x1000`) and the canyon (`0x0414`); the code's own comment says every other
map "keeps the black." This audit ran at `detail = 1` (no hi-res), so even
those two show the geometry extended but no sky. Re-running `043e.0` at
`detail = 2` still showed black past the forest edge, confirming it is absent
from the sky list rather than a render failure.

So the reachable scenes are Hor+ in geometry. Filling the far void with sky on
more maps is a separate, per-map tuning task (each map needs its own sky and
fog colours). As a first step the two forest maps were added to the sky list:
they reuse the desert sky and haze (the same world's sky) with a forest-green
ground, so the void past the trees reads as distant forest instead of black.
Verified at `detail = 2`: the previously-black wedge fills with a green haze
that blends into the canopy, the near scene stays crisp, and only the far edge
hazes. Other biomes still need their own tuning before they are added.

## Region sweep with BOF4_AUTOLOAD

To reach field maps directly, the port now has
[`BOF4_AUTOLOAD`](debugging.md): it drives the title's Load Game by itself, so
with the autosave and `BOF4_WARP` a run resumes on any map in about a thousand
presents instead of replaying the opening. That made a proper region sweep
possible from a blank start.

The early-game maps split cleanly by kind, which decides whether a sky backdrop
belongs:

- Open-vista outdoor maps — Sarai (desert), the canyon, and the two forests —
  show the void past their edge, so they get a sky. All four are in the list.
- Caves, mines and other interiors — `0400`, `0404`, `0405`, `0411` among them,
  checked at `detail = 2` through the autoload warp — are islands of tiles in a
  void the game draws black on purpose, the same as the Sarai shop and the
  `040f` dungeon. A sky behind them would be wrong, so they keep the black.

So the early-game sky coverage is complete: every open-vista map reached has a
sky, and the interiors correctly stay black. Later regions (plains, snow, the
Imperial areas, the endgame) hold more open vistas, but reaching them needs a
save from that point; none exist in the tree here, so they are left for when a
save is available, using the same autoload-plus-warp recipe.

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
- No unintended non-Hor+ scene was found in the samples above, including the
  field-map sweep: every reachable scene extends its geometry into the
  margins. The one known remaining defect is the 21-pixel crater notch during
  the dragon summon, documented in [graphics notes](graphics.md); it needs the
  crater story route, not reachable from a blank card here, so it is not
  retested.
- Optional polish, not a defect: the hi-res sky backdrop
  ([backdrop.odin](../port/src/qol/backdrop.odin)) fills the void past a map's
  edge for four maps (Sarai, the canyon, and forests `043e`/`043f`) — every
  open-vista map reachable early. The early interiors reached through the
  autoload warp keep the black on purpose. Later regions hold more open vistas;
  adding them needs a save from that point and a tuned sky per biome, verified
  at hi-res.
- Still needed: later field and story checkpoints, summons and skill
  cinematics (`MDEMO` and summons without a MAG companion file are called
  out as uncovered in the graphics notes), minigames and fishing, and
  credits/endings. Prioritize 21:9 checks around scripted cameras, sky and
  geometry seams. Separate inaccessible routes from scenes checked in play.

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

The victory samples use the same script with `fight` and `wait 100`,
`quick_victory = false` under `[battle]`, `BOF4_DUMP_FROM=19350`, and
`BOF4_DUMP_EVERY=30`; every run ends at present 22245. The EXP, level-up and
zenny pages occupy presents 21749 to 21962. The 4:3 center matched at samples
21810, 21870 and 21930, and viewing the 21:9 pictures shows the ornamental
backdrop mirrored symmetrically into both sides, the same decorative fill as
the camp and card screens.

The Sarai samples replace the `request 040f ...` line with `request 1000 0
6656 8192 0` (town), then `request 0204 1 2560 2048 0` (shop) and `request
0201 0 2560 2048 0` (tavern), each followed by `until field` and a `wait`,
capturing from present 18700 every 40. `request` stands in for the story
route, so town state such as NPCs is not set up; the map geometry is what the
audit compares. The town sits near present 19080, the shop near 19880 and the
tavern near 20800.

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
