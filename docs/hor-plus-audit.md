# Hor+ audit

Audit of SLUS-01324 for [#108](https://github.com/nadiv/bof4-recomp/issues/108)
and [#121](https://github.com/nadiv/bof4-recomp/issues/121). The first part runs
every field-map section; the rest is the earlier sample from the opening
through Sarai, which also covers the title, camp, battle and victory screens.
The audit build uses port revision `de94de6` and its pinned `ps-recomp`
revision `8ae0031c`. The audit itself changes no rendering: every scene
sampled is already correct, so it records classifications. One follow-on
change adds the hi-res sky backdrop to the forest maps `043e`/`043f` (see
"Field-map sweep" below).

Hor+ means retaining the vertical framing and center geometry while showing
more of the scene left and right. A centered HUD, larger render buffer,
mirrored ornament, or wide transition alone does not establish Hor+.

## Every field-map section

[`tests/hor_sweep.py`](../tests/README.md#hor-sweep) jumps to each of the 657
sections of the 374 field maps with the autoplay `request` (the arrival tile of
each comes from `bof4tools map-spots`) and runs the port headless three times
from copies of the same cards: 4:3, 16:9 (52 extra columns a side) and 21:9
(120). The 4:3 frame is the control; the wide frames at the same present are
scored on what the margins hold. [hor-plus-sweep.tsv](hor-plus-sweep.tsv) has a
row per section, and `tests/hor_review.tsv` what was seen by eye.

The build is `main` at `393b90c` with `ps-recomp` `4f74932`, run on macOS arm64
with the software renderer at `detail = 1`, from a save in the cliff canyon (`0414.2`).
The hi-res sky backdrop (`detail = 2`) is not in these pictures. `request`
stands in for the story route, so a map that needs story state may not run (see
below); a second sweep run reproduced the first's classes and exit codes on all
657 sections.

| Area | Sections | wide | void both | void left | void right | black scene | clipped | mirror | no control | crash |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Towns (`10xx`) | 60 | 56 | 0 | 3 | 0 | 1 | 0 | 0 | 9 | 0 |
| Rooms (`02xx`) | 150 | 39 | 58 | 31 | 22 | 0 | 0 | 0 | 2 | 0 |
| Routes (`04xx`) | 346 | 156 | 67 | 61 | 53 | 7 | 1 | 1 | 23 | 4 |
| World (`08xx`) | 101 | 72 | 11 | 2 | 7 | 9 | 0 | 0 | 19 | 5 |
| All | 657 | 323 | 136 | 97 | 82 | 17 | 1 | 1 | 53 | 9 |

The first seven columns sum to the sections. *No control* and *crash* count
how the run went, so they overlap those columns.

- **wide**: both margins hold scene, and are not a reflection of the picture's
  edge. This is a measurement, not a judgement that the scene is right.
- **void**: the margin on that side is black, and the picture's edge beside it
  is dark. That is the scene's own void ([graphics notes](graphics.md),
  `picture_shows_void`): a room is an island in black, and a map ends where its
  floor ends. The rooms are almost all this, by design.
- **black scene**: the 4:3 picture itself is black (a text card, or an event
  that had not started).
- **clipped**: bright scene to the 4:3 edge, then black (`0401.0`).
  **mirror**: the margin is the picture's edge reflected (`0405.3`, a nearly
  black cave).
- **no control** (exit 3): the run never got control back in 900 presents, so
  the frame is whatever was on screen then: an event, the world map, a
  cutscene. The class is of that picture, which may not be the map's usual
  view. **crash** (exit 1): see below.

### What was looked at by eye

One frame of every map whose emptier margin was under 90 percent filled (the
emptiest section of each), and the 24 route, world and town sections where the
picture's edge jumps most against the margin beside it. Sections outside both
sets are scored by the numbers only, so an empty `review` column in the table
means not flagged, not checked clean.

| Tag | Seen | Sections |
|---|---|---|
| `picture_43` | a full-screen prerendered picture stays 4:3, geometry or black beside it | `0401.0` `0421.0` `1018.0` |
| `off_centre` | the picture widened to one side only | `047a.0` |
| `edge_cut` | scene stops at the 4:3 edge, black beyond | `04aa.0` |
| `seam` | the margin is floor tiles repeated, not a continuation | `042d.0` `1004.0` `100b.0` `0495.0` `046b.0` `0442.0` `049b.0` |
| `floor_tile` | a lit room or ruin with a margin of repeated floor | `0436.3` `0478.2` `045b.0` `0464.2` `0464.6` `0487.1` `0487.3` `0461.4` `0461.6` `0462.2` `0402.5` `0828.1` |
| `void_sky` | outdoor map: hard edge, black beyond; a sky backdrop would fill it | `0415.0` `0434.0` `0448.0` `044f.0` `0450.0` `0451.0` `0458.0` `0489.0` `0491.0` `0493.0` `0496.0` `046c.0` `047d.0` `0823.1` `084a.0` `1032.0` |

The first three tags are the scenes that are not Hor+: the picture is a
prerendered full screen and the port does not extend it
([#122](https://github.com/nadiv/bof4-recomp/issues/122)); they have since been
continued into the margins ([graphics notes](graphics.md), still pictures), and
the table above is as the audit found them. `seam`, `floor_tile`
and `edge_cut` are the floor continuation (`floor_extend`) showing where it
copies a map's edge tiles rather than continuing the scene
([#123](https://github.com/nadiv/bof4-recomp/issues/123)); the 4:3 picture is
untouched. `void_sky` is the black the forests had before they were added to
the sky list ([#124](https://github.com/nadiv/bof4-recomp/issues/124), closed
without adding more). Of its sixteen, `0491.0` and `084a.0` were the sea's
backdrop stopping at the console's columns
([#156](https://github.com/nadiv/bof4-recomp/issues/156)); the other fourteen
are where the map ends or the game's own edge shading. A sky also draws only
with the third-person camera and `detail` 2 or more. Four of the fourteen ended
in a hard outline with no shading of the game's own (`0415.0`, `044f.0`,
`0450.0`, `0823.1`); the wide picture now shades them off into the void
([graphics notes](graphics.md), map edge fade). Caves,
mines and rooms that are black islands are not defects and carry no tag. `04aa.0`'s `edge_cut` was not the floor: the water's tint
ended with the console's columns, and is now continued as a still picture
([#153](https://github.com/nadiv/bof4-recomp/issues/153)).

### Sections the sweep could not judge

- **Crash** (9): `048c.0` to `048c.3`, `0817.0`, `081f.0` to `081f.2`, `084e.0`.
  The recompiled code stops with a reserved instruction or a call through an
  empty table, most likely because these event maps need scenario state the
  save does not have. The Debug page (PR #120) flags them. They need a save
  from that point.
- **Black scene** (17): `048c.0-3` and `0817.0`, `081f.0-2` (the crashes
  above, drawn black), `048f.0-2`, `081d.0`, `081e.0-3`, `084d.0`, `102f.0`.
  The opening scenes `0817` and `081e` were checked on the real route in the
  sample below and are Hor+; with `request` they show black.
- **No control** (53): `020d.0` `022d.0` `0400.0` `040e.0` `040f.1` `0410.0` `0414.3` `0414.4` `0421.0` `0439.0` `044c.0` `0452.0` `0452.2` `0452.5` `046f.0` `0477.0` `047a.0` `047c.0` `047c.1` `047c.2` `048d.0` `048f.0` `048f.1` `048f.2` `049b.0` `0801.0` `0802.0` `0805.0` `0807.0` `0810.0` `081d.0` `081d.1` `081e.0` `081e.1` `081e.2` `081e.3` `0820.0` `0821.0` `0823.0` `0824.0` `082e.0` `0830.0` `0832.0` `084b.0` `1000.0` `1002.0` `1003.0` `1005.0` `1009.0` `100b.0` `1010.0` `1011.0` `1021.0`.

Not covered at all: battle backgrounds, summons, movies, fishing and other
minigames, credits.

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
- No unintended non-Hor+ scene was found in the samples of the opening
  through Sarai. The all-section sweep above did find some: three prerendered
  pictures left at 4:3 (`0401.0`, `0421.0`, `1018.0`) and one widened to a
  side only (`047a.0`). The other known defect is the 21-pixel crater notch
  during the dragon summon, documented in [graphics notes](graphics.md); it
  needs the crater story route, so it is not retested.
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
