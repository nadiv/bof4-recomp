// The ornamental backdrop of the card screens and the camp menu, continued into
// a wide picture's sides. The game builds it of textured quads laid out for the
// console's 320 columns, mirroring them about the middle, so past either edge it
// is mirrored once more: each quad near an edge is committed a second time,
// beyond it, in the same layer and under the same draw mode. Several overlays
// hold a copy of the routine that builds a quad (QUAD_BUILDS).
package qol

import "core:fmt"

import cpu "ps:psx/cpu"

import "../scene"

// (entry, uv, shift): build and commit one of the backdrop's quads.
@(private = "file")
QUAD_BUILDS := [5]struct {
	at, slot, overlay: u32,
} {
	{0x801acafc, 0x801aa000, 0x16},
	{0x801aa18c, 0x801aa000, 0x1a},
	{0x801baef0, 0x801aa000, 0x18},
	{0x801ce698, 0x801cc800, 0x35},
	{0x801e6a24, 0x801e6800, 0x15},
}

// The quad's primitive: its size and layer, and where its corners' x (s16) and
// u (u8) lie. Corners go top left, top right, bottom left, bottom right, or
// the other way across for a mirrored one.
@(private = "file")
QUAD_BYTES :: 0x28
@(private = "file")
LAYER :: 2
@(private = "file")
CORNER_X := [4]u32{0x8, 0x10, 0x18, 0x20}
@(private = "file")
CORNER_U := [4]u32{0xc, 0x14, 0x1c, 0x24}
@(private = "file")
SCREEN_W :: 320

@(private = "file")
wide_menu: struct {
	builds: [len(QUAD_BUILDS)]cpu.Func_Proc,
}

@(private)
wide_menu_init :: proc() -> bool {
	hooks := [len(QUAD_BUILDS)]cpu.Func_Proc{proc() {quad_build(0)}, proc() {quad_build(1)}, proc() {quad_build(2)}, proc() {quad_build(3)}, proc() {quad_build(4)}}
	for b, i in QUAD_BUILDS {
		ok: bool
		wide_menu.builds[i], ok = cpu.hook_overlay(b.at, b.slot, b.overlay, hooks[i])
		if !ok {
			fmt.eprintfln("qol: wide menu function %08x not found", b.at)
			return false
		}
	}
	return true
}

@(private = "file")
quad_build :: proc(which: int) {
	prim := cpu.lw(SPRITE_PACKETS)
	wide_menu.builds[which]()
	margin := i32(cpu.host_wide)
	if margin == 0 || cpu.lw(SPRITE_PACKETS) == prim {
		return // not wide, or the pool is full and the game dropped it
	}
	// The quad and its copies (mirror takes the whole packet) may run into
	// the margins, where a shop keeps the rest to the console's columns.
	cpu.sh(prim + scene.BACKDROP_TAG_AT, scene.BACKDROP_TAG)
	left, right := corner_x(prim, 0), corner_x(prim, 1)
	// A mirrored copy samples a texel the other side of each edge, as the
	// game's own mirrored quads do.
	shift: i32 = right > left ? -1 : 1
	if min(left, right) < margin {
		mirror(prim, 0, shift)
	}
	if max(left, right) > SCREEN_W - margin {
		mirror(prim, SCREEN_W, shift)
	}
}

@(private = "file")
corner_x :: proc(prim: u32, i: int) -> i32 {
	return i32(i16(cpu.lhu(prim + CORNER_X[i])))
}

// Commit a copy of quad `prim` mirrored about column `about`.
@(private = "file")
mirror :: proc(prim: u32, about: i32, shift: i32) {
	at := cpu.lw(SPRITE_PACKETS)
	for i := u32(0); i < QUAD_BYTES; i += 4 {
		cpu.sw(at + i, cpu.lw(prim + i))
	}
	for off, i in CORNER_X {
		cpu.sh(at + off, u32(2 * about - corner_x(prim, i)))
	}
	for off in CORNER_U {
		// A tile's first column stays: the copy then spans a texel less.
		cpu.sb(at + off, u32(max(i32(cpu.lbu(prim + off)) + shift, 0)))
	}
	game_routine(PRIM_COMMIT, {LAYER, QUAD_BYTES, 0, 0, 0})
}
