// Where the debug page puts the party on each field map section, from the
// disc: <out_dir>/map_spots.bin for the port (qol/debug_menu.odin loads it at
// build time, as save.odin does save_icons.bin) and map_spots.tsv to read.
//
// A map file's sections are the runs of its floor descriptors: section s owns
// the descriptors s .. s + layers - 1, `layers` being ((byte 3 & 0xe) >> 1) + 1
// (docs/field.md, Sections), and the next section starts after the run. The
// spot of a section is where the game itself brings the party in: the arrival
// of an exit from another map that leads to it (the first one, by source map)
// with its facing. A section no exit leads to (an event scene, a room only a
// script enters) gets an open floor cell of its collision grid instead, the
// one with the most open neighbours nearest the grid's middle, facing 0.
//
// Record, 8 bytes little-endian, sorted by map then section: u16 map, u8
// section, u8 facing, s16 x, s16 z (256 to a cell, as the request script op
// and exit lists hold them).
package tools

import "core:fmt"
import "core:os"
import "core:slice"
import "core:strings"

MAP_SPOTS_USAGE :: `Usage: bof4tools map-spots <disc/BIN> <out_dir>
  Writes <out_dir>/map_spots.bin (for the port) and map_spots.tsv (map, section,
  x, z, facing in cells and units, where the spot came from).`

SPOT_RECORD :: 8
SPOT_CELL :: 256

Spot :: struct {
	map_id:  u16,
	section: u8,
	facing:  u8,
	x, z:    i16,
	via:     string, // "exit <from map>.<section>" or "grid"
	open:    int, // open cells of the section's first layer
}

Spot_Map :: struct {
	id:       u16,
	sections: [dynamic]u8,
	block:    []u8,
	exits:    [][][]u8, // per section, from the code overlay
}

// The area letters of a map id (map_emi_path's table).
spot_map_id :: proc(name: string) -> (id: u16, ok: bool) {
	// AREA<letter><3 digits>.EMI
	if len(name) != 12 || !strings.has_prefix(name, "AREA") || !strings.has_suffix(name, ".EMI") {
		return
	}
	bit: u16
	switch name[4] {
	case 'M':
		bit = 0x1000
	case 'S':
		bit = 0x0200
	case 'D':
		bit = 0x0400
	case 'E':
		bit = 0x0800
	case:
		return
	}
	n: u16
	for c in name[5:8] {
		if c < '0' || c > '9' {
			return
		}
		n = n * 10 + u16(c - '0')
	}
	return bit | n, true
}

// A cell no step may enter, or that leaves the map or changes the floor when
// stood on (FLD_MAIN 0x801d5c74, docs/field.md Collision grid).
spot_floor :: proc(a: u8) -> bool {
	return a == 0x00
}

map_spots_main :: proc(args: []string) {
	usage(args, MAP_SPOTS_USAGE, 2)
	map_spots(args[0], args[1])
}

map_spots :: proc(bin_dir, out_dir: string) {
	world := join(bin_dir, "WORLD")
	infos, err := os.read_all_directory_by_path(world, context.allocator)
	if err != nil {
		fail("%s: %v", world, err)
	}
	names: [dynamic]string
	for fi in infos {
		if _, ok := spot_map_id(fi.name); ok {
			append(&names, fi.name)
		}
	}
	slice.sort(names[:])

	maps: [dynamic]Spot_Map
	for name in names {
		id, _ := spot_map_id(name)
		m := Spot_Map{id = id}
		for e in emi_entries(read_file(join(world, name))) {
			if e.addr == MAP_DATA && m.block == nil {
				m.block = e.data
			}
			if e.addr == EXIT_BASE && m.exits == nil {
				if t, found := exit_table(e.data); found {
					m.exits = t.secs
				}
			}
		}
		if m.block == nil || len(m.block) < MAP_HEADER {
			print("skipped %04x (%s): no map block", id, name)
			continue
		}
		floors := int(m.block[3])
		for s := 0; s < floors; {
			append(&m.sections, u8(s))
			s += spot_layers(m.block, s)
		}
		append(&maps, m)
	}

	// The first exit, by source map, leading to each map and section.
	Arrival :: struct {
		x, z:   i16,
		facing: u8,
		from:   string,
	}
	into: map[u32]Arrival
	for m in maps {
		for list, s in m.exits {
			for e in list {
				dest := u16le(e, 0)
				if dest < 0x200 {
					continue
				}
				key := u32(dest) << 8 | u32(e[2])
				if key not_in into {
					into[key] = {i16le(e, 6), i16le(e, 8), e[11], fmt.aprintf("exit %04x.%d", m.id, s)}
				}
			}
		}
	}

	spots: [dynamic]Spot
	stray := 0
	for m in maps {
		for s in m.sections {
			spot := Spot{map_id = m.id, section = s}
			spot.open = spot_open_count(m.block, int(s))
			if a, found := into[u32(m.id) << 8 | u32(s)]; found {
				spot.x, spot.z, spot.facing, spot.via = a.x, a.z, a.facing, a.from
			} else if x, z, found := spot_find(m.block, int(s)); found {
				spot.x, spot.z, spot.via = i16(x * SPOT_CELL + SPOT_CELL / 2), i16(z * SPOT_CELL + SPOT_CELL / 2), "grid"
			} else {
				spot.via = "none"
			}
			append(&spots, spot)
		}
	}
	// An exit into a section the floor runs do not make: a wrong run rule.
	for key in into {
		id, s := u16(key >> 8), u8(key)
		found := false
		for m in maps {
			if m.id == id {
				found = slice.contains(m.sections[:], s)
			}
		}
		if !found {
			stray += 1
			print("exit into %04x.%d: not a section by the floor runs", id, s)
		}
	}

	slice.stable_sort_by(spots[:], proc(a, b: Spot) -> bool {
		return a.map_id < b.map_id || a.map_id == b.map_id && a.section < b.section
	})
	bin: [dynamic]u8
	tsv := strings.builder_make()
	strings.write_string(&tsv, "map\tsection\tx\tz\tfacing\topen\tvia\n")
	by_grid, by_none := 0, 0
	for s in spots {
		append(&bin, u8(s.map_id), u8(s.map_id >> 8), s.section, s.facing, u8(s.x), u8(u16(s.x) >> 8), u8(s.z), u8(u16(s.z) >> 8))
		fmt.sbprintf(&tsv, "%04x\t%d\t%d\t%d\t%d\t%d\t%s\n", s.map_id, s.section, s.x, s.z, s.facing, s.open, s.via)
		by_grid += int(s.via == "grid")
		by_none += int(s.via == "none")
	}
	make_dirs(out_dir)
	write_file(join(out_dir, "map_spots.bin"), bin[:])
	write_file(join(out_dir, "map_spots.tsv"), tsv.buf[:])
	print("%d maps, %d sections: %d from an exit, %d from the grid, %d with no open cell; %d exits into other sections", len(maps), len(spots), len(spots) - by_grid - by_none, by_grid, by_none, stray)
}

// Floors a section owns from descriptor s on.
spot_layers :: proc(b: []u8, s: int) -> int {
	d := int(u32le(b, 0xc4 + 4 * s))
	if d + 4 > len(b) {
		return 1
	}
	return int((b[d + 3] & 0xe) >> 1) + 1
}

// The attribute grid of section s's first floor: width, height and cells.
spot_grid :: proc(b: []u8, s: int) -> (w, h: int, cells: []u8, ok: bool) {
	d := int(u32le(b, 0xc4 + 4 * s))
	if d == 0 || d + 4 > len(b) {
		return
	}
	layer, attrs := int(b[d]), int(b[d + 1])
	if layer >= int(b[0]) || attrs >= int(b[2]) {
		return
	}
	lo, ao := int(u32le(b, 4 + 4 * layer)), int(u32le(b, 0xa4 + 4 * attrs))
	if lo == 0 || ao == 0 || lo + 4 > len(b) {
		return
	}
	w, h = int(u16le(b, lo)) * 2, int(u16le(b, lo + 2)) * 2
	if w == 0 || h == 0 || ao + w * h > len(b) {
		return
	}
	return w, h, b[ao:][:w * h], true
}

spot_open_count :: proc(b: []u8, s: int) -> (n: int) {
	_, _, cells, ok := spot_grid(b, s)
	if ok {
		for a in cells {
			n += int(spot_floor(a))
		}
	}
	return
}

// The open cell with every neighbour open nearest the grid's middle (any open
// cell when none has), in cells.
spot_find :: proc(b: []u8, s: int) -> (x, z: int, ok: bool) {
	w, h, cells, found := spot_grid(b, s)
	if !found {
		return
	}
	best := -1
	for pass in 0 ..< 2 {
		for cz in 0 ..< h {
			for cx in 0 ..< w {
				if !spot_floor(cells[cz * w + cx]) {
					continue
				}
				if pass == 0 {
					clear := true
					for dz in -1 ..= 1 {
						for dx in -1 ..= 1 {
							nx, nz := cx + dx, cz + dz
							clear &&= nx >= 0 && nz >= 0 && nx < w && nz < h && spot_floor(cells[nz * w + nx])
						}
					}
					if !clear {
						continue
					}
				}
				d := (cx - w / 2) * (cx - w / 2) + (cz - h / 2) * (cz - h / 2)
				if best < 0 || d < best {
					best, x, z = d, cx, cz
				}
			}
		}
		if best >= 0 {
			return x, z, true
		}
	}
	return
}
