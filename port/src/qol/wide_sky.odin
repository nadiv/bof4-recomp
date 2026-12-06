// The desert crossing's sky and far ground, continued into a wide picture's
// margins. Two copies of one routine lay them out for the console's 320
// columns (SKY_DRAWS): a panorama of 256-column pieces that starts up to 256
// left of the screen, four trapezoids of far ground whose far edge spans it,
// and a fill above the panorama. Each stops short of a wide picture's sides,
// so as the game commits them the pieces that continue them are committed
// beside them, in the same layer.
//
// The crater's sky (CLOUD_SKY, map 040d) is a still picture of sprites, clouds
// over bands of a 16x16 tile, 320 columns of a picture that repeats every 256.
// Each sprite's share of the margins is committed after it, from one period on
// or back, so it draws with the same texture page and window.
package qol

import "core:fmt"

import cpu "ps:psx/cpu"

// The dusk desert's, in its area code (AREAE030), and the day's, in the first
// scenario overlay (SCE00).
@(private = "file")
SKY_DRAWS := [2]struct {
	at, slot, overlay: u32,
}{{0x801f199c, 0x801f0800, 0x243}, {0x801f94c8, 0x801f8800, 0x276}}
// The crater's, in map 040d's area code.
@(private = "file")
CLOUD_SKY :: 0x801f2804
@(private = "file")
CLOUD_SLOT :: 0x801f0800
@(private = "file")
CLOUD_OVERLAY :: 0x10c
@(private = "file")
CLOUD_PERIOD :: 256
// How many vblanks after its draw the crater's sky still counts as drawn.
@(private = "file")
CLOUDS_FRESH :: 8

// GP0 codes of the pieces, less the blend bits.
@(private = "file")
CODE_QUAD :: 0x2c // textured quad
@(private = "file")
CODE_SPRITE :: 0x64 // textured rectangle of any size
@(private = "file")
CODE_MODE :: 0xe1 // the texture page for the rectangle that follows

@(private = "file")
MODE_BYTES :: 0xc
@(private = "file")
SPRITE_BYTES :: 0x14
@(private = "file")
QUAD_BYTES :: 0x28

// A panorama piece's width, and the pieces before its pictures repeat.
@(private = "file")
PIECE :: 256
@(private = "file")
PIECES :: 3
// The far ground's trapezoids: how far apart they lie at the far edge and at
// the near one.
@(private = "file")
FAR_STEP :: 80
@(private = "file")
NEAR_STEP :: 112
@(private = "file")
FAR_QUADS :: 4

@(private = "file")
SCREEN_W :: 320

// Offsets in a primitive: its code byte, and its corners' x.
@(private = "file")
PRIM_CODE :: 7
@(private = "file")
SPRITE_X :: 8
@(private = "file")
SPRITE_U :: 12
@(private = "file")
SPRITE_W :: 16
@(private = "file")
QUAD_X := [4]u32{8, 16, 24, 32}

@(private = "file")
wide_sky: struct {
	draws:        [2]cpu.Func_Proc,
	cloud_draw:   cpu.Func_Proc,
	commit:       cpu.Func_Proc,
	drawing:      bool, // inside one of the sky draws, for a wide picture
	clouds:       bool, // that one is CLOUD_SKY
	clouds_at:    u64, // the vblank CLOUD_SKY was last drawn for a wide picture; 0 if never
	// The pieces committed so far, and the last texture page's primitive.
	sprites:      int,
	mode:         u32,
}

@(private)
wide_sky_init :: proc() -> bool {
	hooks := [2]cpu.Func_Proc{proc() {sky_draw(0)}, proc() {sky_draw(1)}}
	ok: [4]bool
	for d, i in SKY_DRAWS {
		wide_sky.draws[i], ok[i] = cpu.hook_overlay(d.at, d.slot, d.overlay, hooks[i])
	}
	wide_sky.commit, ok[2] = cpu.hook(PRIM_COMMIT, sky_commit)
	wide_sky.cloud_draw, ok[3] = cpu.hook_overlay(CLOUD_SKY, CLOUD_SLOT, CLOUD_OVERLAY, cloud_draw)
	if ok != {true, true, true, true} {
		fmt.eprintf("qol: wide sky functions not found %v\n", ok)
		return false
	}
	return true
}

// Whether the crater's sky was drawn a moment ago for a wide picture: a scene
// open to the sky, where the tiles the game's window leaves out can stand in
// view. The window's tile drawing runs before or after the sky within a frame,
// hence "a moment".
@(private)
wide_sky_clouds :: proc() -> bool {
	return wide_sky.clouds_at != 0 && cpu.vblanks() - wide_sky.clouds_at <= CLOUDS_FRESH
}

@(private = "file")
sky_draw :: proc(which: int) {
	wide_sky.drawing = cpu.host_wide != 0
	wide_sky.sprites, wide_sky.mode = 0, 0
	wide_sky.draws[which]()
	wide_sky.drawing = false
}

@(private = "file")
cloud_draw :: proc() {
	wide_sky.drawing, wide_sky.clouds = cpu.host_wide != 0, true
	if wide_sky.drawing {
		wide_sky.clouds_at = cpu.vblanks()
	}
	wide_sky.cloud_draw()
	wide_sky.drawing, wide_sky.clouds = false, false
}

@(private = "file")
sky_commit :: proc() {
	if !wide_sky.drawing {
		wide_sky.commit()
		return
	}
	prim := cpu.lw(SPRITE_PACKETS)
	layer, size := cpu.state.r[4] & 0xff, cpu.state.r[5] & 0xff
	code := u8(cpu.lbu(prim + PRIM_CODE))
	margin := i32(cpu.host_wide)
	// The fill above the panorama is plain: widen it where it lies.
	if size == QUAD_BYTES && code & 0xfc == CODE_QUAD && quad_spans_screen(prim) {
		for at, i in QUAD_X {
			cpu.sh(prim + at, u32(i % 2 == 0 ? -margin : SCREEN_W + margin))
		}
	}
	wide_sky.commit()
	if cpu.lw(SPRITE_PACKETS) == prim {
		return // pool full: the game dropped the piece
	}
	if wide_sky.clouds {
		if size == SPRITE_BYTES && code & 0xfc == CODE_SPRITE {
			cloud_continue(layer, prim, margin)
		}
		return
	}
	switch {
	case size == MODE_BYTES && code == CODE_MODE:
		wide_sky.mode = prim
	case size == SPRITE_BYTES && code & 0xfc == CODE_SPRITE && cpu.lhu(prim + SPRITE_W) == PIECE:
		// The third piece shows what lies left of the first.
		x := i32(i16(cpu.lhu(prim + SPRITE_X)))
		if wide_sky.sprites == PIECES - 1 && x - (PIECES - 1) * PIECE > -margin && wide_sky.mode != 0 {
			add_copy(layer, wide_sky.mode, MODE_BYTES)
			at := add_copy(layer, prim, SPRITE_BYTES, false)
			cpu.sh(at + SPRITE_X, u32(x - PIECES * PIECE))
			commit(layer, SPRITE_BYTES)
		}
		wide_sky.sprites += 1
	case size == QUAD_BYTES && code & 0xfc == CODE_QUAD:
		x0, x1 := corner_x(prim, 0), corner_x(prim, 1)
		if x1 - x0 != FAR_STEP {
			return
		}
		side: i32 = x0 == 0 ? -1 : x0 == (FAR_QUADS - 1) * FAR_STEP ? 1 : 0
		for n := i32(1); side != 0 && (n - 1) * FAR_STEP < margin; n += 1 {
			at := add_copy(layer, prim, QUAD_BYTES, false)
			for off, i in QUAD_X {
				step: i32 = i < 2 ? FAR_STEP : NEAR_STEP
				cpu.sh(at + off, u32(corner_x(prim, i) + side * n * step))
			}
			commit(layer, QUAD_BYTES)
		}
	}
}

// Commit what a wide picture shows of cloud sky sprite `prim` beyond the
// console's: left of it the columns a period on, right of it a period back.
@(private = "file")
cloud_continue :: proc(layer, prim: u32, margin: i32) {
	x := i32(i16(cpu.lhu(prim + SPRITE_X)))
	w := i32(cpu.lhu(prim + SPRITE_W))
	u := i32(cpu.lbu(prim + SPRITE_U))
	// The picture's columns each margin repeats, and how far they move.
	sides := [2][2]i32{{CLOUD_PERIOD - margin, -CLOUD_PERIOD}, {SCREEN_W - CLOUD_PERIOD, CLOUD_PERIOD}}
	for side in sides {
		lo, hi := max(x, side[0]), min(x + w, side[0] + margin)
		if lo >= hi {
			continue
		}
		at := add_copy(layer, prim, SPRITE_BYTES, false)
		cpu.sh(at + SPRITE_X, u32(lo + side[1]))
		cpu.sh(at + SPRITE_W, u32(hi - lo))
		cpu.sb(at + SPRITE_U, u32(u + lo - x))
		commit(layer, SPRITE_BYTES)
	}
}

@(private = "file")
corner_x :: proc(prim: u32, i: int) -> i32 {
	return i32(i16(cpu.lhu(prim + QUAD_X[i])))
}

@(private = "file")
quad_spans_screen :: proc(prim: u32) -> bool {
	return corner_x(prim, 0) == 0 && corner_x(prim, 1) == SCREEN_W && corner_x(prim, 2) == 0 && corner_x(prim, 3) == SCREEN_W
}

// Copy the `size` bytes of primitive `from` to the next free spot, and commit
// it unless the caller has more to change. Returns the copy.
@(private = "file")
add_copy :: proc(layer, from, size: u32, now := true) -> u32 {
	at := cpu.lw(SPRITE_PACKETS)
	for i := u32(0); i < size; i += 4 {
		cpu.sw(at + i, cpu.lw(from + i))
	}
	if now {
		commit(layer, size)
	}
	return at
}

@(private = "file")
commit :: proc(layer, size: u32) {
	wide_sky.drawing = false
	game_routine(PRIM_COMMIT, {layer, size, 0, 0, 0})
	wide_sky.drawing = true
}
