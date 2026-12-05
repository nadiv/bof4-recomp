// Walking to where the screen is tapped (host.tap_take: a phone's picture, or
// BOF4_TAP), or to a tile tapped on the large map (map_view.odin): on a field map, to the tile whose place on screen is nearest the
// tap, by the autopilot's way over the collision grid (autoplay.odin walk).
// The pad, a menu, a talk, a battle or another map ends the walk.
//
// A tile's place on screen is its ground point through the field's view
// (CAM_MATRIX, CAM_TR, CAM_H). The screen's centre offset is read off the
// leader's sprite, which the game projected with it.
package qol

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

// The tile of the leader's layer to walk to for a tap at display pixel `tap`:
// the nearest on screen that there is a way to.
@(private = "file")
tile_at :: proc(tap: [2]f32) -> (tile: [2]i32, ok: bool) {
	leader := leader_obj()
	pos := leader + OBJ_POS
	at := [3]i32{i32(cpu.lw(pos)), i32(cpu.lw(pos + 4)), i32(cpu.lw(pos + 8))}
	layer := cpu.lbu(pos + POS_LAYER)
	g := grid_of(layer) or_return
	here := [2]i32{(at.x + 0x8000) >> 16, (at.z + 0x8000) >> 16}
	h := f64(i32(cpu.lw(CAM_H)))
	v := view_of(at)
	if v.z <= 0 {
		return
	}
	centre := [2]f64{f64(i16(cpu.lhu(leader + SPRITE_AT))), f64(i16(cpu.lhu(leader + SPRITE_AT + 2)))} - v.xy * h / v.z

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
