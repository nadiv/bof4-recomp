// The sandflier's ride and race in a wide picture. Each lays its view out for
// the console's 320 columns.
//
// The ride (map 0823) draws a panorama of 128-column pieces from up to 223 left
// of the screen, a strip of far ground from ten trapezoids whose far edge spans
// the screen, and a haze over that edge. All stop short of a wide picture's
// sides, so what continues them is committed after them.
//
// The race (map 0824) draws a backdrop of sand, four 80-column quads across,
// and over it the terrain chunks under a trapezoid of ground in front of the
// camera. The backdrop's end quads are repeated into the margins, and the
// trapezoid is widened while the chunks are picked.
package qol

import "core:fmt"

import cpu "ps:psx/cpu"

@(private = "file")
MAP_SLOT :: 0x801f0800
// The ride's area code (AREAE035): the routine that draws all it has behind.
@(private = "file")
RIDE_DRAW :: 0x801f4ee0
@(private = "file")
RIDE_OVERLAY :: 0x248
// The race's (AREAE036): its backdrop's routine, and the one that picks chunks.
@(private = "file")
RACE_BACKDROP :: 0x801f2e98
@(private = "file")
RACE_CHUNKS :: 0x801f39b0
@(private = "file")
RACE_OVERLAY :: 0x249
// The corners (s32 x, z from the camera, 8 bytes each) of the trapezoid and of
// the lines across it that RACE_CHUNKS samples.
@(private = "file")
RACE_SIGHT :: 0x801f7954
@(private = "file")
RACE_SIGHT_POINTS :: 18
// The most columns' worth the trapezoid is widened by.
@(private = "file")
RACE_WIDEN_MAX :: 64

// The ride's horizon row (u16), and where its panorama's 8 pieces lie in the
// texture (u, v bytes each).
@(private = "file")
RIDE_HORIZON :: 0x801f760a
@(private = "file")
RIDE_PIECES :: 0x801f7558
@(private = "file")
PIECE :: 128
// The far strip's trapezoids: how far apart they lie at the far edge and at the
// near one, and the far left corner of the last.
@(private = "file")
STRIP_FAR :: 32
@(private = "file")
STRIP_NEAR :: 48
@(private = "file")
STRIP_LAST :: 288
@(private = "file")
SAND :: 80 // a backdrop quad's width

@(private = "file")
SCREEN_W :: 320
// The prim layer both draw in.
@(private = "file")
BEHIND :: 5

// A primitive's size by kind, its code byte (less the blend bits), and where
// its corners and texels are.
@(private = "file")
MODE_BYTES :: 0xc
@(private = "file")
SPRITE_BYTES :: 0x14
@(private = "file")
HAZE_BYTES :: 0x24
@(private = "file")
QUAD_BYTES :: 0x28
@(private = "file")
CODE_AT :: 7
@(private = "file")
CODE_QUAD :: 0x2c
@(private = "file")
CODE_HAZE :: 0x38 // a shaded quad
@(private = "file")
CODE_SPRITE :: 0x64
@(private = "file")
QUAD_X := [4]u32{8, 16, 24, 32}
@(private = "file")
HAZE_X := [4]u32{8, 16, 24, 32}
@(private = "file")
SPRITE_X :: 8
@(private = "file")
SPRITE_Y :: 10
@(private = "file")
SPRITE_U :: 12
@(private = "file")
SPRITE_V :: 13
@(private = "file")
SPRITE_W :: 16
@(private = "file")
SPRITE_H :: 18

@(private = "file")
wide_minigames: struct {
	ride, backdrop, chunks: cpu.Func_Proc,
}

@(private)
wide_minigames_init :: proc() -> bool {
	ok: [3]bool
	wide_minigames.ride, ok[0] = cpu.hook_overlay(RIDE_DRAW, MAP_SLOT, RIDE_OVERLAY, ride_draw)
	wide_minigames.backdrop, ok[1] = cpu.hook_overlay(RACE_BACKDROP, MAP_SLOT, RACE_OVERLAY, race_backdrop)
	wide_minigames.chunks, ok[2] = cpu.hook_overlay(RACE_CHUNKS, MAP_SLOT, RACE_OVERLAY, race_chunks)
	if ok != {true, true, true} {
		fmt.eprintf("qol: wide minigame functions not found %v\n", ok)
		return false
	}
	return true
}

@(private = "file")
ride_draw :: proc() {
	from := cpu.lw(SPRITE_PACKETS)
	wide_minigames.ride()
	if cpu.host_wide != 0 {
		ride_extend(from, cpu.lw(SPRITE_PACKETS), i32(cpu.host_wide))
	}
}

// A committed primitive's size, from its tag's length.
@(private = "file")
prim_size :: proc(prim: u32) -> u32 {
	return 4 + 4 * cpu.lbu(prim + 3)
}

// Copy primitive `from` to the next free spot of the pool, for the caller to
// change and commit; 0 once the pool is full.
@(private = "file")
copy_prim :: proc(from, size: u32) -> u32 {
	if !pool_room(size) {
		return 0
	}
	at := cpu.lw(SPRITE_PACKETS)
	for i := u32(0); i < size; i += 4 {
		cpu.sw(at + i, cpu.lw(from + i))
	}
	return at
}

@(private = "file")
commit :: proc(size: u32) {
	game_routine(PRIM_COMMIT, {BEHIND, size, 0, 0, 0})
}

@(private = "file")
again :: proc(from, size: u32) {
	if copy_prim(from, size) != 0 {
		commit(size)
	}
}

// Continue what the ride committed from `from` to `end` into the margins.
@(private = "file")
ride_extend :: proc(from, end: u32, margin: i32) {
	// The draw modes of a panorama column (under a texture window, then none),
	// the latest mode, and one of the column sprites.
	window, plain, mode, piece: u32
	lo, hi := i32(SCREEN_W), i32(0)
	for at := from; at < end; {
		prim := at
		size := prim_size(prim)
		at += size
		code := cpu.lbu(prim + CODE_AT) & 0xfc
		switch {
		case size == MODE_BYTES:
			if window == 0 {
				window = prim
			} else if plain == 0 {
				plain = prim
			}
			mode = prim
		case size == SPRITE_BYTES && code == CODE_SPRITE && cpu.lhu(prim + SPRITE_W) == PIECE:
			piece = prim
			x := i32(i16(cpu.lhu(prim + SPRITE_X)))
			lo, hi = min(lo, x), max(hi, x + PIECE)
		case size == QUAD_BYTES && code == CODE_QUAD && mode != 0:
			strip_continue(mode, prim, margin)
		case size == HAZE_BYTES && code == CODE_HAZE && mode != 0:
			haze_continue(mode, prim, margin)
		}
	}
	if window == 0 || plain == 0 || piece == 0 {
		return
	}
	// The picture of the game's leftmost column, which the yaw chooses.
	first := i32((cpu.lhu(CAMERA_YAW) & 0xfff) >> 9) - 2
	for x := lo - PIECE; x + PIECE > -margin; x -= PIECE {
		ride_column(x, first + (x - lo) / PIECE, window, plain, piece)
	}
	for x := hi; x < SCREEN_W + margin; x += PIECE {
		ride_column(x, first + (x - lo) / PIECE, window, plain, piece)
	}
	// What the game draws after its backdrop (the ground's tiles) takes the
	// dithering of its last draw mode.
	again(mode, MODE_BYTES)
}

// Commit a column of the ride's panorama at x, its picture `picture`, as the
// game commits its own.
@(private = "file")
ride_column :: proc(x, picture: i32, window, plain, piece: u32) {
	i := u32(picture & 7)
	horizon := i32(i16(cpu.lhu(RIDE_HORIZON)))
	again(window, MODE_BYTES)
	ride_piece(piece, x, horizon - 0x80, 0x30, 0, 0)
	again(plain, MODE_BYTES)
	// Two of the pictures have a second layer.
	if i == 3 || i == 4 {
		ride_piece(piece, x, horizon - 0x60, 0x10, i == 3 ? 0 : 0x80, 0xf0)
	}
	ride_piece(piece, x, horizon - 0x50, 0x50, cpu.lbu(RIDE_PIECES + i * 2), cpu.lbu(RIDE_PIECES + i * 2 + 1))
}

@(private = "file")
ride_piece :: proc(like: u32, x, y: i32, h, u, v: u32) {
	at := copy_prim(like, SPRITE_BYTES)
	if at == 0 {
		return
	}
	cpu.sh(at + SPRITE_X, u32(x))
	cpu.sh(at + SPRITE_Y, u32(y))
	cpu.sb(at + SPRITE_U, u)
	cpu.sb(at + SPRITE_V, v)
	cpu.sh(at + SPRITE_H, h)
	commit(SPRITE_BYTES)
}

// Commit the trapezoids that continue the far strip if `prim` is one of its
// end ones, under the strip's draw mode: its texture window picks the one
// square of the page that is all ground.
@(private = "file")
strip_continue :: proc(mode, prim: u32, margin: i32) {
	x0 := i32(i16(cpu.lhu(prim + QUAD_X[0])))
	side: i32 = x0 == 0 ? -1 : x0 == STRIP_LAST ? 1 : 0
	if side == 0 {
		return
	}
	again(mode, MODE_BYTES)
	for n := i32(1); (n - 1) * STRIP_FAR < margin; n += 1 {
		at := copy_prim(prim, QUAD_BYTES)
		if at == 0 {
			return
		}
		for off, i in QUAD_X {
			step: i32 = i < 2 ? STRIP_FAR : STRIP_NEAR
			cpu.sh(at + off, u32(i32(i16(cpu.lhu(prim + off))) + side * n * step))
		}
		commit(QUAD_BYTES)
	}
}

// Commit haze quad `prim`, under its draw mode, over the margins beside it.
@(private = "file")
haze_continue :: proc(mode, prim: u32, margin: i32) {
	again(mode, MODE_BYTES)
	for side in ([2]i32{-margin, SCREEN_W}) {
		at := copy_prim(prim, HAZE_BYTES)
		if at == 0 {
			return
		}
		for off, i in HAZE_X {
			cpu.sh(at + off, u32(side + i32(i % 2) * margin))
		}
		commit(HAZE_BYTES)
	}
}

@(private = "file")
race_backdrop :: proc() {
	from := cpu.lw(SPRITE_PACKETS)
	wide_minigames.backdrop()
	if cpu.host_wide != 0 {
		sand_continue(from, cpu.lw(SPRITE_PACKETS), i32(cpu.host_wide))
	}
}

// Repeat the backdrop's end quads over the margins, under the texture window
// they were drawn with, and end it as the game does.
@(private = "file")
sand_continue :: proc(from, end: u32, margin: i32) {
	window, reset: u32
	for at := from; at < end; at += prim_size(at) {
		if prim_size(at) != MODE_BYTES {
			continue
		}
		if window == 0 {
			window = at
		}
		reset = at
	}
	if window == reset {
		return
	}
	again(window, MODE_BYTES)
	for at := from; at < end; at += prim_size(at) {
		if prim_size(at) != QUAD_BYTES || cpu.lbu(at + CODE_AT) & 0xfc != CODE_QUAD {
			continue
		}
		x0 := i32(i16(cpu.lhu(at + QUAD_X[0])))
		side: i32 = x0 == 0 ? -1 : x0 == SCREEN_W - SAND ? 1 : 0
		for n := i32(1); side != 0 && (n - 1) * SAND < margin; n += 1 {
			to := copy_prim(at, QUAD_BYTES)
			if to == 0 {
				break
			}
			for off in QUAD_X {
				cpu.sh(to + off, u32(i32(i16(cpu.lhu(at + off))) + side * n * SAND))
			}
			commit(QUAD_BYTES)
		}
	}
	again(reset, MODE_BYTES)
}

@(private = "file")
race_chunks :: proc() {
	if cpu.host_wide == 0 || cpu.host_camera {
		wide_minigames.chunks()
		return
	}
	// Half the picture's own widening: all of it asks for more chunks than the
	// game has slots for (24; 17 in use at 4:3, 19 so).
	wider := i32(160 + min(cpu.host_wide / 2, RACE_WIDEN_MAX))
	kept: [RACE_SIGHT_POINTS]u32
	for &x, i in kept {
		at := u32(RACE_SIGHT + 8 * i)
		x = cpu.lw(at)
		cpu.sw(at, u32(i32(x) * wider / 160))
	}
	wide_minigames.chunks()
	for x, i in kept {
		cpu.sw(u32(RACE_SIGHT + 8 * i), x)
	}
}
