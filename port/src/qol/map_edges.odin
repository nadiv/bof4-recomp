// Some maps' ground stops dead at the void, a hard stepped outline against
// black. The maps that fade softly (0448, 0451, 0489) do it with corner
// colour: the outermost ring of tile corners is black, so the last tile shades
// off into the void. The maps in EDGE_MAPS were left without that ring, so the
// wide picture gives it to them as each quad is drawn. A corner of the tile
// lattice beside the void is black, the others keep their colour, and a corner
// of a polygon or a model between lattice points takes the shade at its place.
// 4:3 keeps the console's picture.
//
// The void is the cells with nothing to see that reach the outside of the map:
// a gap inside it is not an edge. A cell shows something where a tile polygon
// or a placed model reaches over it, or where its ground is not painted black:
// these maps paint their outside with black ground, 0450's at tree top height
// over the floor below. 0823 also cuts its black on a diagonal where it meets
// the grass, so there the ring of part black cells round the void is void too.
package qol

import cpu "ps:psx/cpu"
import "ps:psx/render"

@(private = "file")
EDGE_MAPS := [?]struct {
	id:    u32,
	cut:   bool, // the black ground is cut on a diagonal at the edge
	reach: int, // tiles the fade takes: two where big canopies hide one
}{{0x0415, false, 2}, {0x044f, false, 1}, {0x0450, false, 1}, {0x0823, true, 1}}

// Cells a side of the mask: a map's, and one empty cell all round it.
@(private = "file")
EDGE_CELLS :: 130

@(private = "file")
Cells :: [EDGE_CELLS][EDGE_CELLS]bool

// What the section's layers have in each cell, gathered over all of them.
@(private = "file")
Edge_Scan :: struct {
	ground, black, part: Cells, // ground tiles, those painted black, part black
	shapes:              Cells, // polygons and models reaching over the cell
	width, rows:         int,
}

// The lattice of the section being drawn: the light of corner (x, z), 0 beside
// the void up to 256. Tile (tx, tz) has corners tx..tx + 1.
@(private = "file")
edge_lit: [EDGE_CELLS][EDGE_CELLS]u16

@(private = "file")
built: struct {
	key:   [3]u32, // scene, map block, section
	at:    u64, // the present it was read at
	again: bool,
}

// What the layers being read have, kept off the stack.
@(private = "file")
scan: Edge_Scan

// SLOT_ENGINE holds FLD_MAIN on the field, the battle's code in battle.
@(private = "file")
EDGE_ENGINE :: 0x0f

// Whether this scene's quads are to be shaded by the lattice, reading it
// first when the scene is new.
@(private)
edges_begin :: proc() -> bool {
	// The third-person camera can show a sky past the edge, a battle draws its
	// own ground, and a map check holds the native drawing to the game's.
	if cpu.host_wide == 0 || cpu.host_camera || map_geometry.check || cpu.lw(SLOT_ENGINE) != EDGE_ENGINE {
		return false
	}
	for m in EDGE_MAPS {
		if m.id != floor_scene {
			continue
		}
		section := u32(cpu.lbu(MAP_SECTION))
		key := [3]u32{floor_scene, cpu.r32(MAP_BLOCK), section}
		// Read again a second on, past any texture still on its way in.
		if key != built.key || built.again && cpu.presents >= built.at + 60 {
			again := key != built.key
			built = {key, cpu.presents, again}
			edges_build(section, m.cut, m.reach)
		}
		return true
	}
	return false
}

// Have the next draw read the lattice again: a scene is being set up.
@(private)
edges_forget :: proc() {
	built = {}
}

// Read the lattice of section `section`'s layers.
@(private = "file")
edges_build :: proc(section: u32, cut: bool, reach: int) {
	edge_lit = {}
	// A section's layers lie over one another.
	scan = {}
	for i in 0 ..< section_layers(section) {
		layer_scan(&scan, section + i)
	}
	if scan.rows == 0 {
		return
	}
	filled, void: Cells
	for z in 0 ..< EDGE_CELLS {
		for x in 0 ..< EDGE_CELLS {
			// Foliage stands over 0450's black; 0823 has only decals on its.
			ground, black, shape := scan.ground[z][x], scan.black[z][x], scan.shapes[z][x]
			filled[z][x] = cut ? (ground || shape) && !black : ground && !black || shape
		}
	}
	// Flood the empty cells from the margin's corner.
	width, rows := scan.width, scan.rows
	queue: [EDGE_CELLS * EDGE_CELLS][2]u8
	queued := 1
	void[0][0] = true
	for at := 0; at < queued; at += 1 {
		x, z := int(queue[at].x), int(queue[at].y)
		for step in ([4][2]int{{-1, 0}, {1, 0}, {0, -1}, {0, 1}}) {
			nx, nz := x + step.x, z + step.y
			if nx < 0 || nz < 0 || nx >= width + 2 || nz >= rows + 2 || filled[nz][nx] || void[nz][nx] {
				continue
			}
			void[nz][nx] = true
			queue[queued] = {u8(nx), u8(nz)}
			queued += 1
		}
	}
	if cut {
		outer := void
		for z in 1 ..= rows {
			for x in 1 ..= width {
				if scan.part[z][x] {
					outer[z][x] ||= outer_beside(&void, x, z)
				}
			}
		}
		void = outer
	}
	light_lattice(&void, width, rows, reach)
}

// Light the corners by their distance from the void, full at `reach` tiles.
@(private = "file")
light_lattice :: proc(void: ^Cells, width, rows, reach: int) {
	dark: Cells // corners touching the void, then those within `ring` of them
	for z in 0 ..= rows {
		for x in 0 ..= width {
			dark[z][x] = void[z][x] || void[z][x + 1] || void[z + 1][x] || void[z + 1][x + 1]
			edge_lit[z][x] = dark[z][x] ? 0 : 256
		}
	}
	for ring in 1 ..< reach {
		near := dark
		for z in 0 ..= rows {
			for x in 0 ..= width {
				if dark[z][x] {
					continue
				}
				for dz in max(z - 1, 0) ..= min(z + 1, rows) {
					for dx in max(x - 1, 0) ..= min(x + 1, width) {
						near[z][x] ||= dark[dz][dx]
					}
				}
				if near[z][x] {
					edge_lit[z][x] = u16(256 * ring / reach)
				}
			}
		}
		dark = near
	}
}

@(private = "file")
outer_beside :: proc(void: ^Cells, x, z: int) -> bool {
	return void[z - 1][x] || void[z + 1][x] || void[z][x - 1] || void[z][x + 1]
}

// Gather layer `layer`: its ground tiles, its tiles' polygons and the drawn
// models standing on it.
@(private = "file")
layer_scan :: proc(scan: ^Edge_Scan, layer: u32) {
	desc := layer_desc(layer)
	if desc == 0 {
		return
	}
	block := cpu.r32(MAP_BLOCK)
	header := block + cpu.r32(block + 4 + 4 * u32(cpu.r8(desc)))
	if !in_ram(header) {
		return
	}
	h := (^Layer_Header)(ram_ptr(header))^
	height := min(int(u16(h.rows)), EDGE_CELLS - 2)
	scan.rows = max(scan.rows, height)
	seen: [16][256]u8 // black_ground by texture slot and cell, plus 1
	for tz in 0 ..< height {
		row := (^Map_Row)(ram_ptr(header + u32(h.row_at) + u32(tz) * size_of(Map_Row)))^
		for n in 0 ..< int(row.count) {
			tx := int(row.x) + n
			if tx >= EDGE_CELLS - 2 {
				break
			}
			scan.width = max(scan.width, tx + 1)
			at := header + u32(h.tile_at) + u32(int(row.first) + n) * size_of(Map_Tile)
			t := (^Map_Tile)(ram_ptr(at))
			// The tile's polygons, as tiles_draw_native's pass 2 finds them.
			count, first: int
			if t.flags & TILE_GROUND != 0 {
				scan.ground[tz + 1][tx + 1] = true
				s := &seen[t.page & 15][t.cell]
				if s^ == 0 {
					s^ = u8(black_ground(t)) + 1
				}
				scan.black[tz + 1][tx + 1] ||= Black(s^ - 1) == .All
				scan.part[tz + 1][tx + 1] ||= Black(s^ - 1) == .Part
				if i := u32(t.ref) + u32(t.page & 0xc0) << 2; i != REF_NONE {
					ref := (^Poly_Ref)(ram_ptr(header + u32(h.ref_at) + i * 4))^
					count, first = int(ref.count), int(ref.first)
				}
			} else {
				raw := (^[4]u8)(ram_ptr(at))^
				count = int((u16(raw[0]) | u16(raw[1]) << 8) >> 1)
				first = int(u16(raw[2]) | u16(raw[3]) << 8)
			}
			x, z := tx * 256 - 64, tz * 256 - 64
			for i in 0 ..< count {
				p := (^Map_Poly)(ram_ptr(header + u32(h.poly_at) + u32(first + i) * size_of(Map_Poly)))
				box := Box{{max(int), max(int)}, {min(int), min(int)}}
				for c in ([4][3]i8{p.v0, p.v1, p.v2, p.v3}) {
					box_take(&box, x + int(c[0]) * 16, z + int(c[2]) * 16)
				}
				shape_mark(scan, box)
			}
		}
	}
	model_scan(scan, block, desc)
}

// Mark the drawn models of the layer at `desc` (its u8 count at +2, the models
// from +4), polygon by polygon, turned and placed as model_draw has them.
@(private = "file")
model_scan :: proc(scan: ^Edge_Scan, block, desc: u32) {
	groups := cpu.r8(block + 1)
	for i in 0 ..< u32(cpu.r8(desc + 2)) {
		m := (^Placed_Model)(ram_ptr(desc + 4 + i * size_of(Placed_Model)))^
		if m.flags & PLACED_DRAWN == 0 || m.group >= u8(groups) {
			continue
		}
		group := block + cpu.r32(block + 0x24 + 4 * u32(m.group))
		turn := m.flags & PLACED_TURN
		x, z := int(m.x) << 4 - 64, int(m.z) << 4 - 64
		for k in 0 ..< u32(cpu.r16(group)) {
			p := (^Model_Poly)(ram_ptr(group + 8 + k * size_of(Model_Poly)))
			box := Box{{max(int), max(int)}, {min(int), min(int)}}
			for c in ([4][3]i8{p.v0, p.v1, p.v2, p.v3}) {
				t := quarter_turn(turn, i32(c[0]) * 16, i32(c[2]) * 16)
				box_take(&box, x + int(t.x), z + int(t.y))
			}
			shape_mark(scan, box)
		}
	}
}

@(private = "file")
Box :: struct {
	lo, hi: [2]int,
}

@(private = "file")
box_take :: #force_inline proc(box: ^Box, x, z: int) {
	box.lo = {min(box.lo.x, x), min(box.lo.y, z)}
	box.hi = {max(box.hi.x, x), max(box.hi.y, z)}
}

// Mark the cells a polygon's box, in the game's units, reaches over.
@(private = "file")
shape_mark :: proc(scan: ^Edge_Scan, box: Box) {
	lo, hi := box.lo, box.hi
	// Tile tx spans 256 tx - 64 .. 256 tx + 192; a box ending on an edge does
	// not reach the next.
	x0, x1 := (lo.x + 64) >> 8, (max(hi.x - 1, lo.x) + 64) >> 8
	z0, z1 := (lo.y + 64) >> 8, (max(hi.y - 1, lo.y) + 64) >> 8
	for tz in max(z0, 0) ..= min(z1, scan.rows - 1) {
		for tx in max(x0, 0) ..= min(x1, scan.width - 1) {
			scan.shapes[tz + 1][tx + 1] = true
		}
	}
}

// How much of ground tile `t`'s texture cell is black (or transparent, which
// shows the black behind the map): a quarter or more is .Part.
@(private = "file")
Black :: enum u8 {
	No,
	Part,
	All,
}

@(private = "file")
black_ground :: proc(t: ^Map_Tile) -> Black {
	slot := u32(t.page & 15) * 4
	clut, tpage := int(sc_u16(SC_TEXTURE + slot)), int(sc_u16(SC_TEXTURE + slot + 2))
	deep := tpage >> 7 & 3 // 0: 4 bits a texel, 1: 8, else 15-bit colour
	per := deep == 0 ? 4 : deep == 1 ? 2 : 1
	px, py := (tpage & 15) * 64, (tpage >> 4 & 1) * 256
	cx, cy := (clut & 63) * 16, clut >> 6 & 511
	u, v := int(t.cell & 15) << 4, int(t.cell & 0xf0)
	base := u32(t.page >> 4) & 3 // as tile_uv takes the cell's far corner
	w, h := int(cpu.scratch[SC_UV_BASE_U + base]) + 1, int(cpu.scratch[SC_UV_BASE_V + base]) + 1
	black := 0
	for y in v ..< v + h {
		for x in u ..< u + w {
			c := render.vram_at(i32((px + x / per) & 1023), i32((py + y) & 511))^
			if deep < 2 {
				bits := 16 / per
				index := int(c) >> uint((x % per) * bits) & (1 << uint(bits) - 1)
				c = render.vram_at(i32((cx + index) & 1023), i32(cy))^
			}
			black += int(c & 0x7fff == 0)
		}
	}
	return black == w * h ? .All : black * 4 >= w * h ? .Part : .No
}

// Shade the corner colours of a quad whose corners stand at `v`, in the
// game's units: tile tx spans x 256 tx - 64 .. 256 tx + 192.
@(private)
edges_shade :: proc(v: [4][3]i16, rgb: ^[4][3]u8) {
	lit :: #force_inline proc(x, z: int) -> int {
		return x >= 0 && z >= 0 && x < EDGE_CELLS && z < EDGE_CELLS ? int(edge_lit[z][x]) : 0
	}
	for c, i in v {
		u, w := int(c.x) + 64, int(c.z) + 64
		x, z := u >> 8, w >> 8
		fx, fz := u & 255, w & 255
		// Out of 1 << 24, bilinear between the four lattice points.
		s :=
			(lit(x, z) * (256 - fx) + lit(x + 1, z) * fx) * (256 - fz) +
			(lit(x, z + 1) * (256 - fx) + lit(x + 1, z + 1) * fx) * fz
		if s == 1 << 24 {
			continue
		}
		for &channel in rgb[i] {
			channel = u8(int(channel) * s >> 24)
		}
	}
}
