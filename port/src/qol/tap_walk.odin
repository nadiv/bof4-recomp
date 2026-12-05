// Walking to where the screen is tapped (host.tap_take: a phone's picture, or
// BOF4_TAP), or to a tile tapped on the large map (map_view.odin): on a field map, to the tile whose place on screen is nearest the
// tap, by the autopilot's way over the collision grid (autoplay.odin walk).
// The pad, a menu, a talk, a battle or another map ends the walk.
//
// On a touch screen a tap on a person or a thing's own figure walks up to it
// and presses Confirm once the game's test says Confirm would act on it
// (interact.odin): to talk, or to check it.
//
// A tile's place on screen is its ground point through the field's view
// (CAM_MATRIX, CAM_TR, CAM_H). The screen's centre offset is read off the
// leader's sprite, which the game projected with it.
package qol

import "core:math"
import "core:math/linalg"

import cpu "ps:psx/cpu"
import host "ps:psx/host"

import "ps:core"

@(private = "file")
CAM_H :: 0x80138184 // s32, projection distance
// The sprite in its object, and the screen pixel the game projected it to
// (s16 x, y).
@(private = "file")
SPRITE_AT :: 84 + 4
@(private = "file")
OBJ_POS :: 0xc // s32 x, height, z, 16.16 a tile, then the layer byte
@(private = "file")
POS_LAYER :: 0xc // u8

// Tiles each way from the leader a tap may pick.
@(private = "file")
REACH :: 24
// The tiles nearest a tap that are tried for a way to them.
@(private = "file")
TRIES :: 12
// How far a tap may be from a tile's ground point, in display pixels, or in
// tiles as large as that one shows when that is more.
@(private = "file")
SLACK_PX :: 20
// A tile's side in view units.
@(private = "file")
TILE_UNITS :: 128
// Vblanks without the player in control, or without the leader moving, before
// the walk is given up.
@(private = "file")
IDLE_MAX :: 30
@(private = "file")
STILL_MAX :: 60

// A person in the pool: u8 flags, its bit 1 shown; u8 type; u8 whose bit 0
// says it has something to say. Some types are acted on whatever that says.
@(private = "file")
NPC_FLAGS :: 0
@(private = "file")
NPC_SHOWN :: 0x02
@(private = "file")
NPC_KIND :: 1
@(private = "file")
NPC_SHOP :: 5
@(private = "file")
NPC_THING :: 9
@(private = "file")
NPC_TRADE :: 21
@(private = "file")
NPC_TALKS :: 196
// A person's figure, in tiles as its ground point shows them: half its width,
// and how far it stands above that point and reaches below it.
@(private = "file")
FIGURE_HALF :: 0.45
@(private = "file")
FIGURE_TALL :: 1.8
@(private = "file")
FIGURE_FOOT :: 0.35
// How near a person, in tiles centre to centre, the leader stops beside them;
// the vblanks between pushes that turn the leader their way there, how long
// a push lasts, and how long Confirm is waited for before giving up.
@(private = "file")
BESIDE :: 1.5
@(private = "file")
TURN_EVERY :: 20
@(private = "file")
TURN_FOR :: 2
@(private = "file")
BESIDE_MAX :: 80
// Tiles from a person behind a counter that they are spoken to across.
@(private = "file")
ACROSS :: 2

@(private = "file")
Candidate :: struct {
	tile: [2]i32,
	off:  f64, // squared, from the tap
}

@(private = "file")
tap_walk: struct {
	on:          bool,
	goal:        [2]i32,
	// The map and section walked on.
	place:       [2]u32,
	// Vblanks without control, and since the leader last moved.
	idle, still: int,
	last:        [2]u32,
	// The person walked to, their pool slot + 1, or 0; whether the goal is
	// their own tile, and follows them; and the vblanks beside them.
	person:      u32,
	direct:      bool,
	beside:      int,
}

@(private = "file")
tap_walk_stop :: proc(why: string) {
	if !tap_walk.on {
		return
	}
	tap_walk.on = false
	host.auto_stick = {}
	if .Game in core.trace.active {
		core.tracef(.Game, "tap walk: to %d,%d ends: %s", tap_walk.goal.x, tap_walk.goal.y, why)
	}
}

@(private = "file")
place_now :: proc() -> [2]u32 {
	return {cpu.lhu(MAP_ID), cpu.lbu(MAP_SECTION)}
}

// Take a new tap: once a field game tick (camera.odin field_tick), on the
// game's thread, as finding the ground calls the game.
@(private)
tap_walk_tick :: proc() {
	// A menu's or the large map's tap is theirs to take (touch_ui.odin).
	if touch_ui_takes_taps() {
		return
	}
	tap, ok := host.tap_take()
	if !ok {
		return
	}
	tap_walk_stop("tapped again")
	if !has_control() {
		return
	}
	if host.touch_ui {
		if slot, hit := person_at(tap); hit {
			walk_up_to(slot)
			return
		}
	}
	goal, found := tile_at(tap)
	if !found {
		return
	}
	tap_walk = {on = true, goal = goal, place = place_now()}
}

// Walk to `tile` of the leader's layer.
@(private)
tap_walk_to :: proc(tile: [2]i32) {
	tap_walk_stop("tapped again")
	tap_walk = {on = true, goal = tile, place = place_now()}
}

// One vblank of the walk under way.
@(private)
tap_walk_vblank :: proc() {
	if host.tap_stop_take() {
		tap_walk_stop("the pad")
	}
	if !tap_walk.on {
		return
	}
	// walk only steers while there is a way: nothing is held otherwise.
	host.auto_stick = {}
	if place_now() != tap_walk.place {
		tap_walk_stop("another map")
		return
	}
	if !has_control() {
		tap_walk.idle += 1
		if tap_walk.idle > IDLE_MAX {
			tap_walk_stop("no control")
		}
		return
	}
	tap_walk.idle = 0
	if tap_walk.person != 0 && beside_person() {
		return
	}
	pos := leader_obj() + OBJ_POS
	at := [2]u32{cpu.lw(pos), cpu.lw(pos + 8)}
	tap_walk.still = at == tap_walk.last ? tap_walk.still + 1 : 0
	tap_walk.last = at
	if walk(tap_walk.goal.x, tap_walk.goal.y) {
		tap_walk_stop("arrived")
	} else if tap_walk.still > STILL_MAX {
		tap_walk_stop("stopped short")
	}
}

// The view space point of ground position p (16.16 x, height, z), in view
// units, as the GTE has it.
@(private = "file")
view_of :: proc(p: [3]i32) -> (v: [3]f64) {
	for r in u32(0) ..< 3 {
		dot: i64
		for i in u32(0) ..< 3 {
			dot += i64(i16(cpu.lhu(CAM_MATRIX + 6 * r + 2 * i))) * i64(p[i] >> 9)
		}
		v[r] = f64(dot) / 4096 + f64(i32(cpu.lw(CAM_TR + 4 * r)))
	}
	return
}

// The screen pixel the view's axis meets, with projection distance `h`: read
// off the leader's sprite, which the game projected with it.
@(private = "file")
screen_centre :: proc(h: f64) -> (centre: [2]f64, ok: bool) {
	leader := leader_obj()
	v := view_of(position_of(leader))
	if v.z <= 0 {
		return
	}
	sprite := [2]f64{f64(i16(cpu.lhu(leader + SPRITE_AT))), f64(i16(cpu.lhu(leader + SPRITE_AT + 2)))}
	return sprite - v.xy * h / v.z, true
}

@(private = "file")
position_of :: proc(obj: u32) -> [3]i32 {
	pos := obj + OBJ_POS
	return {i32(cpu.lw(pos)), i32(cpu.lw(pos + 4)), i32(cpu.lw(pos + 8))}
}

// The ground tile an object stands on.
@(private = "file")
tile_of :: proc(obj: u32) -> [2]i32 {
	p := position_of(obj)
	return {(p.x + 0x8000) >> 16, (p.z + 0x8000) >> 16}
}

// Whether the object at `npc` is someone or something on the leader's layer
// that Confirm may act on.
@(private = "file")
acted_on :: proc(npc: u32) -> bool {
	if cpu.lbu(npc + NPC_FLAGS) & NPC_SHOWN == 0 || cpu.lbu(npc + OBJ_POS + POS_LAYER) != cpu.lbu(leader_obj() + OBJ_POS + POS_LAYER) {
		return false
	}
	switch cpu.lbu(npc + NPC_KIND) {
	case NPC_SHOP, NPC_THING, NPC_TRADE:
		return true
	}
	return cpu.lbu(npc + NPC_TALKS) & 1 != 0
}

// The person or thing whose figure a tap at display pixel `tap` is on: its
// pool slot.
@(private = "file")
person_at :: proc(tap: [2]f32) -> (slot: u32, ok: bool) {
	h := f64(i32(cpu.lw(CAM_H)))
	centre := screen_centre(h) or_return
	best := max(f64)
	for i in u32(0) ..< NPC_COUNT {
		npc := NPCS + i * NPC_SIZE
		if !acted_on(npc) {
			continue
		}
		v := view_of(position_of(npc))
		if v.z <= 0 {
			continue
		}
		tile := TILE_UNITS * h / v.z
		// From the figure's feet.
		d := [2]f64{f64(tap.x), f64(tap.y)} - (centre + v.xy * h / v.z)
		if abs(d.x) > max(FIGURE_HALF * tile, SLACK_PX / 2) || d.y < -FIGURE_TALL * tile || d.y > FIGURE_FOOT * tile {
			continue
		}
		if off := abs(d.x) + abs(d.y + FIGURE_TALL / 2 * tile); off < best {
			slot, ok, best = i, true, off
		}
	}
	return
}

// Walk up to the person in pool slot `slot`: to their own tile, or behind a
// counter to the nearest tile across it there is a way to.
@(private = "file")
walk_up_to :: proc(slot: u32) {
	g, ok := grid_of(cpu.lbu(leader_obj() + OBJ_POS + POS_LAYER))
	if !ok {
		return
	}
	here := tile_of(leader_obj())
	person := tile_of(NPCS + slot * NPC_SIZE)
	goal := person
	direct := walk_reaches(g, person, here)
	if !direct {
		nearest := max(i32)
		for d in ([4][2]i32{{ACROSS, 0}, {-ACROSS, 0}, {0, ACROSS}, {0, -ACROSS}}) {
			tile := person + d
			far := abs(tile.x - here.x) + abs(tile.y - here.y)
			if tile.x >= 0 && tile.y >= 0 && tile.x < g.w && tile.y < g.h && far < nearest && walk_reaches(g, tile, here) {
				goal, nearest = tile, far
			}
		}
		if nearest == max(i32) {
			return
		}
	}
	tap_walk = {on = true, goal = goal, place = place_now(), person = slot + 1, direct = direct}
	if .Game in core.trace.active {
		core.tracef(.Game, "tap walk: to person %d at %d,%d", slot, goal.x, goal.y)
	}
}

// One vblank of a walk to a person, at its end: true once the leader is
// beside them, or the walk is over, and there is no walking to do.
@(private = "file")
beside_person :: proc() -> bool {
	slot := tap_walk.person - 1
	npc := NPCS + slot * NPC_SIZE
	if !acted_on(npc) {
		tap_walk_stop("they left")
		return true
	}
	if found, ok := interaction_person(); ok && found == slot {
		host.press_for(button_of(.Confirm), host.TAP_HOLD)
		tap_walk_stop("acted on them")
		return true
	}
	if tap_walk.direct {
		tap_walk.goal = tile_of(npc)
	}
	toward := position_of(npc) - position_of(leader_obj())
	d := [2]f64{f64(toward.x), f64(toward.z)} / 0x10000
	if linalg.length(d) > BESIDE && (tap_walk.direct || tile_of(leader_obj()) != tap_walk.goal) {
		tap_walk.beside = 0
		return false
	}
	// Stand, so the game's test runs, turning their way now and then.
	host.auto_stick = {}
	if tap_walk.beside % TURN_EVERY < TURN_FOR {
		steer(math.to_degrees(math.atan2(d.x, -d.y)))
	}
	tap_walk.beside += 1
	if tap_walk.beside > BESIDE_MAX {
		tap_walk_stop("nothing to act on")
	}
	return true
}

// The tile of the leader's layer to walk to for a tap at display pixel `tap`:
// the nearest on screen that there is a way to.
@(private = "file")
tile_at :: proc(tap: [2]f32) -> (tile: [2]i32, ok: bool) {
	leader := leader_obj()
	at := position_of(leader)
	layer := cpu.lbu(leader + OBJ_POS + POS_LAYER)
	g := grid_of(layer) or_return
	here := tile_of(leader)
	h := f64(i32(cpu.lw(CAM_H)))
	centre := screen_centre(h) or_return
	v: [3]f64

	best: [TRIES]Candidate
	n := 0
	// Ground heights come from the game, by a position it reads: one is made
	// below the stack, which the call then runs under.
	regs, hi, lo := cpu.state.r, cpu.state.hi, cpu.state.lo
	cpu.state.r[29] = regs[29] - 0x100
	probe := regs[29] - 0x80
	for z in here.y - REACH ..= here.y + REACH {
		for x in here.x - REACH ..= here.x + REACH {
			if x < 0 || z < 0 || x >= g.w || z >= g.h || attr_at(g, x, z) >> 4 == 0x1 || attr_at(g, x, z) == 0xff {
				continue
			}
			cpu.sw(probe, u32(x << 16))
			cpu.sw(probe + 4, u32(at.y))
			cpu.sw(probe + 8, u32(z << 16))
			cpu.sb(probe + POS_LAYER, layer)
			v = view_of({x << 16, ground_height(probe), z << 16})
			if v.z <= 0 {
				continue
			}
			d := centre + v.xy * h / v.z - {f64(tap.x), f64(tap.y)}
			c := Candidate{{x, z}, d.x * d.x + d.y * d.y}
			slack := max(f64(SLACK_PX), TILE_UNITS * h / v.z)
			if c.off > slack * slack || n == TRIES && c.off >= best[n - 1].off {
				continue
			}
			// Keep the nearest TRIES, nearest first.
			k := min(n, TRIES - 1)
			for k > 0 && best[k - 1].off > c.off {
				best[k] = best[k - 1]
				k -= 1
			}
			best[k] = c
			n = min(n + 1, TRIES)
		}
	}
	cpu.state.r, cpu.state.hi, cpu.state.lo = regs, hi, lo
	for c in best[:n] {
		if walk_reaches(g, c.tile, here) {
			if .Game in core.trace.active {
				core.tracef(.Game, "tap walk: tap %.0f,%.0f centre %.0f,%.0f: from %d,%d to %d,%d", tap.x, tap.y, centre.x, centre.y, here.x, here.y, c.tile.x, c.tile.y)
			}
			return c.tile, true
		}
	}
	if .Game in core.trace.active {
		core.tracef(.Game, "tap walk: tap %.0f,%.0f centre %.0f,%.0f: no tile (%d near)", tap.x, tap.y, centre.x, centre.y, n)
	}
	return
}
