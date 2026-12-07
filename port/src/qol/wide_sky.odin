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
//
// The night sky over the canyon, the moon in the scene after it and the sky
// over its temple are still pictures too (STILL_DRAWS), drawn from the
// screen's left edge by a textured quad whose texture the next piece starts
// again: the picture repeats with that quad's width (255 columns for the sky
// and the moon's clouds, 16 for the strips under the sky). Under a texture
// window (the dark sky and mist of the moon and the temple) the window's tile
// repeats instead. The margins take the quad's share of the picture they
// would show, cut to lie off the console's columns, so the console's own
// pixels stay as they were.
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
// The canyon's night sky, in its area code (AREAD020), the moon, in the third
// scenario overlay (SCE02), and the dark sky over the temple the moon lights,
// in its area code (AREAD014).
@(private = "file")
STILL_DRAWS := [3]struct {
	at, slot, overlay: u32,
}{{0x801f0ba0, 0x801f0800, 0x113}, {0x801fb240, 0x801f8800, 0x278}, {0x801f0ae4, 0x801f0800, 0x10d}}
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
// A textured quad's corners' u (v follows), and a mode primitive's texture
// window command.
@(private = "file")
QUAD_U := [4]u32{12, 20, 28, 36}
@(private = "file")
MODE_WINDOW :: 8
@(private = "file")
CODE_WINDOW :: 0xe2

// The game's prim pool: two halves of POOL_BYTES ending at POOL_END, the one
// for the frame buffer being drawn (FRAME_SIDE) in use.
@(private = "file")
POOL_END :: 0x8002cfcc
@(private = "file")
POOL_BYTES :: 0x9000
@(private = "file")
FRAME_SIDE :: 0x80114a04

@(private = "file")
wide_sky: struct {
	draws:        [2]cpu.Func_Proc,
	cloud_draw:   cpu.Func_Proc,
	stills:       [3]cpu.Func_Proc,
	commit:       cpu.Func_Proc,
	drawing:      bool, // inside one of the sky draws, for a wide picture
	clouds:       bool, // that one is CLOUD_SKY
	still:        bool, // that one is in STILL_DRAWS
	// The texture window's period in each layer a still picture's draw has
	// drawn so far (window_period).
	windows:      [8]i32,
	clouds_at:    u64, // the vblank CLOUD_SKY was last drawn for a wide picture; 0 if never
	stills_at:    u64, // the same for any of STILL_DRAWS
	// The pieces committed so far, and the last texture page's primitive.
	sprites:      int,
	mode:         u32,
}

@(private)
wide_sky_init :: proc() -> bool {
	hooks := [2]cpu.Func_Proc{proc() {sky_draw(0)}, proc() {sky_draw(1)}}
	still_hooks := [3]cpu.Func_Proc{proc() {still_draw(0)}, proc() {still_draw(1)}, proc() {still_draw(2)}}
	ok: [7]bool
	for d, i in SKY_DRAWS {
		wide_sky.draws[i], ok[i] = cpu.hook_overlay(d.at, d.slot, d.overlay, hooks[i])
	}
	for d, i in STILL_DRAWS {
		wide_sky.stills[i], ok[4 + i] = cpu.hook_overlay(d.at, d.slot, d.overlay, still_hooks[i])
	}
	wide_sky.commit, ok[2] = cpu.hook(PRIM_COMMIT, sky_commit)
	wide_sky.cloud_draw, ok[3] = cpu.hook_overlay(CLOUD_SKY, CLOUD_SLOT, CLOUD_OVERLAY, cloud_draw)
	if ok != {true, true, true, true, true, true, true} {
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

// Whether one of the still skies (STILL_DRAWS) was drawn a moment ago for a
// wide picture, so that the margins have the scene's own backdrop.
@(private)
wide_sky_still :: proc() -> bool {
	return wide_sky.stills_at != 0 && cpu.vblanks() - wide_sky.stills_at <= CLOUDS_FRESH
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
still_draw :: proc(which: int) {
	// The frame's drawing environment starts with no window.
	wide_sky.drawing, wide_sky.still, wide_sky.windows = cpu.host_wide != 0, true, {}
	if wide_sky.drawing {
		wide_sky.stills_at = cpu.vblanks()
	}
	wide_sky.stills[which]()
	wide_sky.drawing, wide_sky.still = false, false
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
	if wide_sky.still {
		wide_sky.commit()
		if cpu.lw(SPRITE_PACKETS) != prim && layer < len(wide_sky.windows) {
			still_continue(layer, size, code, prim, margin)
		}
		return
	}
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

// A still picture's primitive `prim`, just committed: a mode sets the texture
// window its layer draws under, and a piece at the screen's edge is continued
// into the margins.
@(private = "file")
still_continue :: proc(layer, size: u32, code: u8, prim: u32, margin: i32) {
	window := &wide_sky.windows[layer]
	switch {
	case size == MODE_BYTES && code == CODE_MODE:
		// A mode without a window command leaves the window as it was.
		if word := cpu.lw(prim + MODE_WINDOW); word >> 24 == CODE_WINDOW {
			window^ = window_period(word)
		}
	case window^ < 0:
	case size == QUAD_BYTES && code & 0xfc == CODE_QUAD:
		still_quad(layer, prim, window^, margin)
	case size == SPRITE_BYTES && code & 0xfc == CODE_SPRITE && window^ > 0:
		still_sprite(layer, prim, window^, margin)
	}
}

// The columns after which texture window command `word` repeats its tile: 0
// without a window, -1 for a mask that does not repeat it that way.
@(private = "file")
window_period :: proc(word: u32) -> i32 {
	mask := word & 0x1f
	if mask == 0 {
		return 0
	}
	if mask | (mask - 1) != 0x1f {
		return -1
	}
	period: i32 = 8
	for ; mask & 1 == 0; mask >>= 1 {
		period <<= 1
	}
	return period
}

// Commit the margins' share of the still picture that quad `prim` starts at
// the screen's left edge: the quad's own columns, one period on or back, cut
// at the console's edges. The period is the quad's width, or under a texture
// window the most of it the window's tile repeats in.
@(private = "file")
still_quad :: proc(layer, prim: u32, window, margin: i32) {
	w := corner_x(prim, 1)
	if w <= 0 || corner_x(prim, 0) != 0 || corner_x(prim, 2) != 0 || corner_x(prim, 3) != w {
		return
	}
	if corner_y(prim, 0) != corner_y(prim, 1) || corner_y(prim, 2) != corner_y(prim, 3) {
		return
	}
	period := window > 0 ? w / window * window : w
	if period <= 0 {
		return
	}
	for side in ([2][2]i32{{-margin, 0}, {SCREEN_W, SCREEN_W + margin}}) {
		for x := side[0]; x < side[1] && pool_room(QUAD_BYTES); {
			from := x %% period
			n := min(period - from, side[1] - x)
			at := add_copy(layer, prim, QUAD_BYTES, false)
			for i in 0 ..< 4 {
				// Corners 0 and 1 run along the top edge, 2 and 3 the bottom.
				col := from + i32(i % 2) * n
				edge := i & 2
				cpu.sh(at + QUAD_X[i], u32(x + col - from))
				for k in u32(0) ..< 2 {
					a, b := i32(cpu.lbu(prim + QUAD_U[edge] + k)), i32(cpu.lbu(prim + QUAD_U[edge + 1] + k))
					cpu.sb(at + QUAD_U[i] + k, u32(a + (b - a) * col / w))
				}
			}
			commit(layer, QUAD_BYTES)
			x += n
		}
	}
}

// Commit the margin beside a still picture's sprite `prim` that reaches the
// screen's edge, under a texture window repeating every `window` columns.
@(private = "file")
still_sprite :: proc(layer, prim: u32, window, margin: i32) {
	x := i32(i16(cpu.lhu(prim + SPRITE_X)))
	w := i32(cpu.lhu(prim + SPRITE_W))
	u := i32(cpu.lbu(prim + SPRITE_U))
	for side in ([2]i32{-margin, SCREEN_W}) {
		edge: i32 = side < 0 ? 0 : SCREEN_W - 1
		if x > edge || x + w <= edge || !pool_room(SPRITE_BYTES) {
			continue
		}
		at := add_copy(layer, prim, SPRITE_BYTES, false)
		cpu.sh(at + SPRITE_X, u32(side))
		cpu.sh(at + SPRITE_W, u32(margin))
		cpu.sb(at + SPRITE_U, u32((u + side - x) %% window))
		commit(layer, SPRITE_BYTES)
	}
}

// Whether the prim pool has room for `size` bytes more. PRIM_COMMIT drops a
// primitive that does not fit, but add_copy has written it by then.
@(private = "file")
pool_room :: proc(size: u32) -> bool {
	end := POOL_END + cpu.lbu(FRAME_SIDE) * POOL_BYTES
	return cpu.lw(SPRITE_PACKETS) + size < end
}

@(private = "file")
corner_x :: proc(prim: u32, i: int) -> i32 {
	return i32(i16(cpu.lhu(prim + QUAD_X[i])))
}

@(private = "file")
corner_y :: proc(prim: u32, i: int) -> i32 {
	return i32(i16(cpu.lhu(prim + QUAD_X[i] + 2)))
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
