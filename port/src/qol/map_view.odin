// The large map: the leader's layer of the collision grid over the picture,
// turned as the minimap is, with the exits, the stairs, the NPCs and the
// leader. A tap on the minimap opens it (touch_ui.odin); a tap on a tile
// walks the leader there (tap_walk.odin), one off the map closes it. The
// field runs on under it, so it closes by itself when the game takes control.
//
// It is host drawing (the OSD overlay), as the minimap is.
package qol

import "core:math"

import cpu "ps:psx/cpu"
import gpu "ps:psx/gpu"
import host "ps:psx/host"

@(private = "file")
W :: host.WINDOW_W
@(private = "file")
H :: host.WINDOW_H
// The panel, and the part of it the map fills, in canvas pixels.
@(private = "file")
PANEL :: [4]int{40, 32, 600, 448} // left, top, right, bottom
@(private = "file")
AREA :: [4]int{56, 60, 584, 420}
// A cell's largest side: a small room is not blown up past this.
@(private = "file")
CELL_MAX :: 14.0
// Vblanks a painted map stands.
@(private = "file")
REPAINT :: 10
// Cells round a tap searched for one the leader can reach.
@(private = "file")
NEAR :: 3

@(private = "file")
OBJ_POS :: 0xc // s32 16.16 x, height, z, then the layer byte
@(private = "file")
OBJ_DIRECTION :: 0x4c // u8, world direction faced, 45 degrees each
@(private = "file")
ATTR_NONE :: 0xff

@(private = "file")
COL_BACK :: 0xe0101418
@(private = "file")
COL_EDGE :: 0xffd8d8d8
@(private = "file")
COL_TEXT :: 0xffffffff
@(private = "file")
COL_FLOOR :: 0xff687480
@(private = "file")
COL_STAIRS :: 0xff90a0b0
@(private = "file")
COL_EXIT :: 0xffe0a838
@(private = "file")
COL_NPC :: 0xffe06048
@(private = "file")
COL_LEADER :: 0xffffffff
@(private = "file")
COL_NORTH :: 0xffff5040

// How cells lie on the canvas: the cell position (in tiles) at the area's
// middle, a cell's side, and the camera's turn.
@(private = "file")
View :: struct {
	at:       [2]f64,
	scale:    f64,
	cos, sin: f64,
}

@(private = "file")
map_view: struct {
	open:    bool,
	place:   [2]u32, // map and section opened on
	painted: u64,    // vblank
	view:    View,
}

@(private)
map_view_shown :: proc() -> bool {
	return map_view.open
}

@(private)
map_view_open :: proc() {
	if !player_control() || map_editor.on {
		return
	}
	map_view = {open = true, place = {cpu.lhu(MAP_ID), cpu.lbu(MAP_SECTION)}}
	paint()
}

@(private)
map_view_close :: proc() {
	if !map_view.open {
		return
	}
	map_view.open = false
	host.osd_overlay_shown = false
}

@(private)
map_view_vblank :: proc() {
	if !map_view.open {
		return
	}
	if !player_control() || map_view.place != {cpu.lhu(MAP_ID), cpu.lbu(MAP_SECTION)} {
		map_view_close()
		return
	}
	if cpu.vblanks() - map_view.painted >= REPAINT {
		paint()
	}
}

// A tap at display pixel `tap` while the map is up.
@(private)
map_view_tap :: proc(tap: [2]f32) {
	if !map_view.open || gpu.display.w <= 0 || gpu.display.h <= 0 {
		return
	}
	p := [2]f64{f64(tap.x) * W / f64(gpu.display.w), f64(tap.y) * H / f64(gpu.display.h)}
	if p.x < f64(PANEL[0]) || p.x >= f64(PANEL[2]) || p.y < f64(PANEL[1]) || p.y >= f64(PANEL[3]) {
		map_view_close()
		return
	}
	pos := leader_obj() + OBJ_POS
	g, ok := grid_of(cpu.lbu(pos + 12))
	if !ok {
		return
	}
	c := cell_at(map_view.view, p)
	here := [2]i32{(i32(cpu.lw(pos)) + 0x8000) >> 16, (i32(cpu.lw(pos + 8)) + 0x8000) >> 16}
	// The nearest tile to the tap that there is a way to.
	best, found := max(f64), [2]i32{}
	for z in c.y - NEAR ..= c.y + NEAR {
		for x in c.x - NEAR ..= c.x + NEAR {
			if !walkable(g, x, z) {
				continue
			}
			s := screen_of(map_view.view, {f64(x), f64(z)})
			d := (s.x - p.x) * (s.x - p.x) + (s.y - p.y) * (s.y - p.y)
			if d < best && walk_reaches(g, {x, z}, here) {
				best, found = d, {x, z}
			}
		}
	}
	if best < max(f64) {
		map_view_close()
		tap_walk_to(found)
	}
}

@(private = "file")
walkable :: proc(g: Grid, x, z: i32) -> bool {
	if x < 0 || z < 0 || x >= g.w || z >= g.h {
		return false
	}
	a := attr_at(g, x, z)
	return a >> 4 != 0x1 && a != ATTR_NONE
}

// The cell under canvas point p.
@(private = "file")
cell_at :: proc(v: View, p: [2]f64) -> [2]i32 {
	du := (p.x - f64(AREA[0] + AREA[2]) / 2) / v.scale
	dv := (p.y - f64(AREA[1] + AREA[3]) / 2) / v.scale
	return {i32(math.floor(v.at.x + du * v.cos - dv * v.sin + 0.5)), i32(math.floor(v.at.y + du * v.sin + dv * v.cos + 0.5))}
}

// Where tile position t lies on the canvas.
@(private = "file")
screen_of :: proc(v: View, t: [2]f64) -> [2]f64 {
	d := t - v.at
	return {
		f64(AREA[0] + AREA[2]) / 2 + (d.x * v.cos + d.y * v.sin) * v.scale,
		f64(AREA[1] + AREA[3]) / 2 + (-d.x * v.sin + d.y * v.cos) * v.scale,
	}
}

// The view that fits the open part of grid g, turned to the camera.
@(private = "file")
fit :: proc(g: Grid) -> (v: View) {
	yaw := f64(cpu.lhu(CAMERA_YAW)) * (2 * math.PI / 4096)
	v.cos, v.sin = math.cos(yaw), math.sin(yaw)
	lo, hi := [2]i32{g.w, g.h}, [2]i32{-1, -1}
	for z in 0 ..< g.h {
		for x in 0 ..< g.w {
			if walkable(g, x, z) {
				lo = {min(lo.x, x), min(lo.y, z)}
				hi = {max(hi.x, x), max(hi.y, z)}
			}
		}
	}
	if hi.x < lo.x {
		lo, hi = {}, {g.w - 1, g.h - 1}
	}
	v.at = {f64(lo.x + hi.x) / 2, f64(lo.y + hi.y) / 2}
	half := [2]f64{f64(hi.x - lo.x) / 2 + 1, f64(hi.y - lo.y) / 2 + 1}
	wide := half.x * abs(v.cos) + half.y * abs(v.sin)
	tall := half.x * abs(v.sin) + half.y * abs(v.cos)
	v.scale = min(CELL_MAX, f64(AREA[2] - AREA[0]) / 2 / wide, f64(AREA[3] - AREA[1]) / 2 / tall)
	return
}

@(private = "file")
paint :: proc() {
	map_view.painted = cpu.vblanks()
	pix := host.osd_overlay_pixels[:]
	for &p in pix {
		p = 0
	}
	rect(pix, PANEL, COL_EDGE)
	rect(pix, {PANEL[0] + 2, PANEL[1] + 2, PANEL[2] - 2, PANEL[3] - 2}, COL_BACK)
	text(pix, "MAP - tap a place to walk there", PANEL[0] + 16, PANEL[1] + 11, COL_TEXT)

	leader := leader_obj()
	pos := leader + OBJ_POS
	g, ok := grid_of(cpu.lbu(pos + 12))
	if ok {
		v := fit(g)
		map_view.view = v
		for y in AREA[1] ..< AREA[3] {
			for x in AREA[0] ..< AREA[2] {
				c := cell_at(v, {f64(x) + 0.5, f64(y) + 0.5})
				if !walkable(g, c.x, c.y) {
					continue
				}
				colour: u32 = COL_FLOOR
				switch attr_at(g, c.x, c.y) >> 4 {
				case 0xa:
					colour = COL_EXIT
				case 0x7, 0xc:
					colour = COL_STAIRS
				}
				pix[y * W + x] = colour
			}
		}
		radius := clamp(v.scale * 0.45, 3, 6)
		for i in u32(0) ..< NPC_COUNT {
			npc := NPCS + i * NPC_SIZE
			if cpu.lbu(npc) == 0 {
				continue
			}
			disc(pix, screen_of(v, tile_of(npc + OBJ_POS)), radius, COL_NPC)
		}
		yaw := f64(cpu.lhu(CAMERA_YAW)) * (2 * math.PI / 4096)
		me := screen_of(v, tile_of(pos))
		facing := f64(cpu.lbu(leader + OBJ_DIRECTION) & 7) * (math.PI / 4) - yaw
		disc(pix, me, 9, 0xff202428)
		pointer(pix, me, facing, 9, COL_LEADER)
		north := [2]f64{f64(AREA[2]) - 14, f64(AREA[1]) + 18}
		pointer(pix, north, -yaw, 10, COL_NORTH)
		text(pix, "N", int(north.x) - 4, int(north.y) + 14, COL_NORTH)
	}

	x := PANEL[0] + 16
	y := PANEL[3] - 18
	for e in ([]struct {
			colour: u32,
			name:   string,
		}{{COL_EXIT, "Exit"}, {COL_STAIRS, "Stairs"}, {COL_NPC, "People"}, {COL_LEADER, "You"}}) {
		rect(pix, {x, y - 1, x + 10, y + 9}, e.colour)
		text(pix, e.name, x + 16, y, COL_TEXT)
		x += 32 + 8 * len(e.name)
	}
	host.osd_overlay_shown = true
	host.osd_overlay_changed()
}

// The tile position of the 16.16 position at `pos`.
@(private = "file")
tile_of :: proc(pos: u32) -> [2]f64 {
	return {f64(i32(cpu.lw(pos))) / 0x10000, f64(i32(cpu.lw(pos + 8))) / 0x10000}
}

@(private = "file")
rect :: proc(pix: []u32, r: [4]int, colour: u32) {
	for y in r[1] ..< r[3] {
		for x in r[0] ..< r[2] {
			pix[y * W + x] = colour
		}
	}
}

@(private = "file")
text :: proc(pix: []u32, s: string, x, y: int, colour: u32) {
	for i in 0 ..< len(s) {
		host.osd_put_glyph(pix, W, s[i], x + 8 * i, y, colour)
	}
}

@(private = "file")
disc :: proc(pix: []u32, at: [2]f64, radius: f64, colour: u32) {
	for y in max(int(at.y - radius), 0) ..= min(int(at.y + radius), H - 1) {
		for x in max(int(at.x - radius), 0) ..= min(int(at.x + radius), W - 1) {
			dx, dy := f64(x) + 0.5 - at.x, f64(y) + 0.5 - at.y
			if dx * dx + dy * dy <= radius * radius {
				pix[y * W + x] = colour
			}
		}
	}
}

// A filled arrow head `size` long about `at`, pointing at screen angle
// `angle` (clockwise from up).
@(private = "file")
pointer :: proc(pix: []u32, at: [2]f64, angle, size: f64, colour: u32) {
	f := [2]f64{math.sin(angle), -math.cos(angle)}
	s := [2]f64{-f.y, f.x}
	tip := at + f * size
	left := at - f * size * 0.6 + s * size * 0.65
	right := at - f * size * 0.6 - s * size * 0.65
	for y in max(int(at.y - size), 0) ..= min(int(at.y + size), H - 1) {
		for x in max(int(at.x - size), 0) ..= min(int(at.x + size), W - 1) {
			if in_triangle({f64(x) + 0.5, f64(y) + 0.5}, tip, left, right) {
				pix[y * W + x] = colour
			}
		}
	}
}
