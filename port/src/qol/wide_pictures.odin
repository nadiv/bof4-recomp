// Still pictures a scene lays across the console's columns, continued into a
// wide picture's margins. One routine of its map's area code builds each, out
// of sprites and quads behind the draw modes they need. The sunset over the sea
// (0401), the one that fades into the field (0421), the painting behind the
// tower (1018), the tint of the water round the cliffs (04aa) and the quad of
// sea under the beaches' floor (0491, 084a, 045d, 045e, 0484, 0485) are
// mirrored about their own outer edges, so what runs on past an edge is what
// stands at it. The clouds flown over (047a) repeat every 320 columns and are drawn only twice round, so the periods a margin lacks are
// drawn again. The console's columns keep their own pixels: every copy lies
// outside the picture it continues.
package qol

import "core:fmt"

import cpu "ps:psx/cpu"

@(private = "file")
PICTURES := [?]struct {
	at, overlay: u32,
	period:      i32, // 0: mirrored
} {
	{0x801f0a18, 0x100, 0},
	{0x801f2ad8, 0x120, 0},
	{0x801f080c, 0x204, 0},
	{0x801f080c, 0x1a9, 0},
	{0x801f0948, 0x190, 0},
	{0x801f0948, 0x26f, 0},
	{0x801f0804, 0x15c, 0},
	{0x801f0804, 0x15d, 0},
	{0x801f0804, 0x183, 0},
	{0x801f0804, 0x184, 0},
	{0x801f3960, 0x179, 320},
}
@(private = "file")
SLOT :: 0x801f0800

@(private = "file")
SCREEN_W :: 320
@(private = "file")
MAX_PIECES :: 64

// A primitive's code byte and the bytes of each kind.
@(private = "file")
PRIM_CODE :: 7
@(private = "file")
CODE_MODE :: 0xe1
@(private = "file")
CODE_SPRITE :: 0x64
@(private = "file")
CODE_QUAD :: 0x2c
@(private = "file")
CODE_GOURAUD_QUAD :: 0x3c // the same with a colour per corner
@(private = "file")
MODE_BYTES :: 0xc
@(private = "file")
SPRITE_BYTES :: 0x14
@(private = "file")
QUAD_BYTES :: 0x28
@(private = "file")
GOURAUD_BYTES :: 0x34
// A draw mode's E1 word, and its flag that draws rectangles right to left.
@(private = "file")
MODE_WORD :: 4
@(private = "file")
FLIP_X :: 0x1000
@(private = "file")
SPRITE_X :: 8
@(private = "file")
SPRITE_U :: 12
@(private = "file")
SPRITE_W :: 16
@(private = "file")
quad_x := [4]u32{8, 16, 24, 32}
@(private = "file")
gouraud_x := [4]u32{8, 20, 32, 44}

@(private = "file")
Piece :: struct {
	prim, mode: u32, // the mode: the draw mode committed before it, 0 if none
	layer:      u32,
	x, w:       i32,
	// The primitive's size, and where a quad's corners' x lie: nil for a sprite.
	size:       u32,
	corners:    ^[4]u32,
}

@(private = "file")
wide_pictures: struct {
	draws:       [len(PICTURES)]cpu.Func_Proc,
	drawing:     bool, // inside one of them, for a wide picture
	pieces:      [MAX_PIECES]Piece,
	count:       int,
	mode, layer: u32, // the last draw mode committed, and its layer
}

@(private)
wide_pictures_init :: proc() -> bool {
	hooks: [len(PICTURES)]cpu.Func_Proc = {
		proc() {picture_draw(0)}, proc() {picture_draw(1)}, proc() {picture_draw(2)}, proc() {picture_draw(3)},
		proc() {picture_draw(4)}, proc() {picture_draw(5)}, proc() {picture_draw(6)}, proc() {picture_draw(7)},
		proc() {picture_draw(8)}, proc() {picture_draw(9)}, proc() {picture_draw(10)},
	}
	for p, i in PICTURES {
		ok: bool
		wide_pictures.draws[i], ok = cpu.hook_overlay(p.at, SLOT, p.overlay, hooks[i])
		if !ok {
			fmt.eprintfln("qol: wide picture function %08x not found", p.at)
			return false
		}
	}
	return true
}

// Note the primitive about to be committed, if a picture's routine is drawing
// (wide_sky's commit hook).
@(private)
wide_pictures_commit :: proc() {
	if !wide_pictures.drawing {
		return
	}
	prim := cpu.lw(SPRITE_PACKETS)
	layer, size := cpu.state.r[4] & 0xff, cpu.state.r[5] & 0xff
	code := u8(cpu.lbu(prim + PRIM_CODE))
	piece := Piece{prim = prim, mode = wide_pictures.mode, layer = layer}
	switch {
	case !pool_room(size):
		return // the game drops it
	case size == MODE_BYTES && code == CODE_MODE:
		wide_pictures.mode, wide_pictures.layer = prim, layer
		return
	case size == SPRITE_BYTES && code & 0xfc == CODE_SPRITE:
		piece.x, piece.w = i32(i16(cpu.lhu(prim + SPRITE_X))), i32(cpu.lhu(prim + SPRITE_W))
	case size == QUAD_BYTES && code & 0xfc == CODE_QUAD:
		piece.corners = &quad_x
	case size == GOURAUD_BYTES && code & 0xfc == CODE_GOURAUD_QUAD:
		piece.corners = &gouraud_x
	case:
		return
	}
	piece.size = size
	if c := piece.corners; c != nil {
		x0, x1 := i32(i16(cpu.lhu(prim + c[0]))), i32(i16(cpu.lhu(prim + c[1])))
		piece.x, piece.w = min(x0, x1), abs(x1 - x0)
	}
	if wide_pictures.count < MAX_PIECES {
		wide_pictures.pieces[wide_pictures.count] = piece
		wide_pictures.count += 1
	}
}

@(private = "file")
picture_draw :: proc(which: int) {
	margin := i32(cpu.host_wide)
	wide_pictures.drawing, wide_pictures.count, wide_pictures.mode = margin != 0, 0, 0
	wide_pictures.draws[which]()
	if !wide_pictures.drawing {
		return
	}
	wide_pictures.drawing = false
	if wide_pictures.count == 0 {
		return
	}
	pieces := wide_pictures.pieces[:wide_pictures.count]
	lo, hi := max(i32), min(i32)
	for p in pieces {
		lo, hi = min(lo, p.x), max(hi, p.x + p.w)
	}
	if period := PICTURES[which].period; period != 0 {
		repeat(pieces, lo, period, margin)
	} else {
		// How far inside each edge the columns a margin mirrors reach.
		for p in pieces {
			if lo > -margin {
				mirror(p, lo, lo, lo + (lo + margin))
			}
			if hi < SCREEN_W + margin {
				mirror(p, hi, hi - (SCREEN_W + margin - hi), hi)
			}
		}
	}
	// The draw mode the routine left, for what follows it.
	if wide_pictures.mode != 0 {
		add(wide_pictures.layer, wide_pictures.mode, MODE_BYTES)
		commit(wide_pictures.layer, MODE_BYTES)
	}
}

// Commit piece p's columns from..to mirrored about column `edge`.
@(private = "file")
mirror :: proc(p: Piece, edge, from, to: i32) {
	a, b := max(p.x, from), min(p.x + p.w, to)
	if a >= b {
		return
	}
	if p.corners != nil {
		// The whole quad mirrored: what of it lies off the wide picture is cut.
		if !pool_room(p.size) {
			return
		}
		at := add(p.layer, p.prim, p.size)
		for off in p.corners {
			cpu.sh(at + off, u32(2 * edge - i32(i16(cpu.lhu(at + off)))))
		}
		commit(p.layer, p.size)
		return
	}
	if p.mode == 0 || !pool_room(MODE_BYTES + SPRITE_BYTES) {
		return
	}
	mode := add(p.layer, p.mode, MODE_BYTES)
	cpu.sw(mode + MODE_WORD, cpu.lw(mode + MODE_WORD) | FLIP_X)
	commit(p.layer, MODE_BYTES)
	// A flipped rectangle reads from its u downwards: the leftmost column
	// shows what stood furthest from the edge's near side.
	at := add(p.layer, p.prim, SPRITE_BYTES)
	u := i32(cpu.lbu(at + SPRITE_U))
	cpu.sh(at + SPRITE_X, u32(2 * edge - b))
	cpu.sh(at + SPRITE_W, u32(b - a))
	cpu.sb(at + SPRITE_U, u32(u + b - 1 - p.x))
	commit(p.layer, SPRITE_BYTES)
}

// Draw again, a whole number of periods along, the first period's pieces in
// every period of the wide picture the routine left empty.
@(private = "file")
repeat :: proc(pieces: []Piece, lo, period, margin: i32) {
	first := floor_div(-margin - lo, period)
	last := floor_div(SCREEN_W + margin - 1 - lo, period)
	for k in first ..= last {
		drawn := false
		for p in pieces {
			drawn ||= floor_div(p.x - lo, period) == k
		}
		if drawn {
			continue
		}
		for p in pieces {
			x := p.x + k * period
			if floor_div(p.x - lo, period) != 0 || x >= SCREEN_W + margin || x + p.w <= -margin {
				continue
			}
			if !pool_room(MODE_BYTES + p.size) {
				return
			}
			if p.corners == nil && p.mode != 0 {
				add(p.layer, p.mode, MODE_BYTES)
				commit(p.layer, MODE_BYTES)
			}
			at := add(p.layer, p.prim, p.size)
			if p.corners != nil {
				for off in p.corners {
					cpu.sh(at + off, u32(i32(i16(cpu.lhu(at + off))) + k * period))
				}
			} else {
				cpu.sh(at + SPRITE_X, u32(x))
			}
			commit(p.layer, p.size)
		}
	}
}

@(private = "file")
floor_div :: proc(a, b: i32) -> i32 {
	return (a - (a %% b)) / b
}

// Copy the `size` bytes of primitive `from` to the next free spot, to be
// changed and committed. Returns the copy.
@(private = "file")
add :: proc(layer, from, size: u32) -> u32 {
	at := cpu.lw(SPRITE_PACKETS)
	for i := u32(0); i < size; i += 4 {
		cpu.sw(at + i, cpu.lw(from + i))
	}
	return at
}

@(private = "file")
commit :: proc(layer, size: u32) {
	game_routine(PRIM_COMMIT, {layer, size, 0, 0, 0})
}
