// The Debug page of the camp's Setting screen: jump to any field map or
// section without playing to it, for checking scenes by hand (the Hor+ audit,
// docs/hor-plus-audit.md) on a phone as on a desktop.
//
// The page lists the map files of the disc by area (towns, rooms, routes,
// world and event scenes) with the sections each has and the spot to arrive
// at, from overlays/map_spots.bin (`bof4tools map-spots`, built from the disc
// and loaded here at build time as save.odin loads the save icons): the spot
// is where the game's own exits arrive, or an open floor cell of a section
// none does. Jump asks for the map as the autoplay's `request` does, script
// op 0x5b's map request (script_request). The request is made once the camp
// is left, so the Setting screen is backed out of with Cancel presses first
// and the jump waits for the party to have control (or the world map) again.
//
// A jump leaves the story where it was: what the party finds is not what the
// story would have set up, and a save made there would carry that on. So
// autosave stays off for the rest of the run after the first jump (a save the
// player makes by hand is theirs to make), and the page is listed only with
// [debug] menu = true (Extras, System).
package qol

import "core:fmt"

import cpu "ps:psx/cpu"
import host "ps:psx/host"

// One 8-byte record per map section, sorted by map then section: u16 map,
// u8 section, u8 facing, s16 x, s16 z (256 to a cell).
@(private = "file")
MAP_SPOTS :: #load("../../../overlays/map_spots.bin")
@(private = "file")
SPOT_RECORD :: 8

// The area of a map id: which bit of the high byte is set (docs/story-and-maps.md).
@(private)
Debug_Area :: enum u8 {
	Towns, // 0x1000, AREAM
	Rooms, // 0x0200, AREAS: interiors
	Routes, // 0x0400, AREAD: dungeons and outdoor routes
	World, // 0x0800, AREAE: world map nodes and event scenes
}
@(private)
DEBUG_AREA_BIT := [Debug_Area]u16{.Towns = 0x1000, .Rooms = 0x0200, .Routes = 0x0400, .World = 0x0800}
@(private)
DEBUG_AREA_NAME := [Debug_Area]string{.Towns = "Towns", .Rooms = "Rooms", .Routes = "Routes", .World = "World"}
@(private)
Debug_Row :: enum u8 {
	Area,
	Map,
	Section,
	Jump,
}
@(private)
Debug_Spot :: struct {
	map_id:  u16,
	section: u8,
	facing:  u8,
	x, z:    i16,
}

// A map's run of records in `spots`.
@(private)
Debug_Map :: struct {
	id:           u16,
	first, count: int,
}

// Vblanks of control before the request (the camp's close has settled), the
// wait between Cancel presses, and how long to try before giving up.
@(private = "file")
DEBUG_SETTLE :: 20
@(private = "file")
DEBUG_BACK_OUT :: 24
@(private = "file")
DEBUG_GIVE_UP :: 1200
// Consecutive repeats of Left or Right before the step grows.
@(private = "file")
DEBUG_FAST :: 8
@(private = "file")
DEBUG_FASTER :: 24

@(private)
debug: struct {
	spots:      []Debug_Spot,
	maps:       [dynamic]Debug_Map,
	// The area's maps are maps[area_from[a]:][:area_count[a]].
	area_from:  [Debug_Area]int,
	area_count: [Debug_Area]int,
	area:       Debug_Area,
	map_at:     int, // index in `maps`
	section:    int, // index among the map's records
	row:        Debug_Row,
	held:       int, // repeats of Left or Right in a row
	// A jump has been made this run: autosave stays off.
	jumped:     bool,
	// A jump waiting for the camp to close.
	pending:    Maybe(Debug_Spot),
	waited:     int,
	control:    int, // vblanks of control so far
	cool:       int,
}

@(private)
debug_menu_init :: proc() -> bool {
	if len(MAP_SPOTS) == 0 || len(MAP_SPOTS) % SPOT_RECORD != 0 {
		fmt.eprintfln("debug menu: map_spots.bin is %d bytes, not a whole number of records; run bof4tools map-spots disc/BIN overlays", len(MAP_SPOTS))
		return false
	}
	data := MAP_SPOTS
	debug.spots = make([]Debug_Spot, len(data) / SPOT_RECORD)
	for &s, i in debug.spots {
		r := data[i * SPOT_RECORD:][:SPOT_RECORD]
		s = {
			map_id  = u16(r[0]) | u16(r[1]) << 8,
			section = r[2],
			facing  = r[3],
			x       = i16(u16(r[4]) | u16(r[5]) << 8),
			z       = i16(u16(r[6]) | u16(r[7]) << 8),
		}
		if len(debug.maps) == 0 || debug.maps[len(debug.maps) - 1].id != s.map_id {
			append(&debug.maps, Debug_Map{id = s.map_id, first = i})
		}
		debug.maps[len(debug.maps) - 1].count += 1
	}
	for m, i in debug.maps {
		a, ok := debug_area_of(m.id)
		if !ok {
			continue
		}
		if debug.area_count[a] == 0 {
			debug.area_from[a] = i
		}
		debug.area_count[a] += 1
	}
	for a in Debug_Area {
		if debug.area_count[a] == 0 {
			fmt.eprintfln("debug menu: no %s maps in map_spots.bin", DEBUG_AREA_NAME[a])
			return false
		}
	}
	return true
}

@(private = "file")
debug_area_of :: proc(id: u16) -> (a: Debug_Area, ok: bool) {
	for bit, area in DEBUG_AREA_BIT {
		if id & 0xff00 == bit {
			return area, true
		}
	}
	return
}

// Whether the Setting screen lists the page.
@(private)
debug_listed :: proc() -> bool {
	return config.debug_menu
}

// Whether a jump was made: save.odin holds autosave off.
@(private)
debug_jumped :: proc() -> bool {
	return debug.jumped
}

// The page opens on the map the party is on, when it is one of the disc's.
@(private)
debug_open :: proc() {
	debug.row = .Area
	debug.held = 0
	here, section := u16(cpu.lhu(FIELD_MAP)), u32(cpu.lbu(MAP_SECTION))
	for m, i in debug.maps {
		if m.id != here {
			continue
		}
		a, _ := debug_area_of(m.id)
		debug.area, debug.map_at, debug.section = a, i, 0
		for k in 0 ..< m.count {
			if u32(debug.spots[m.first + k].section) == section {
				debug.section = k
			}
		}
		return
	}
	debug.map_at = debug.area_from[debug.area]
	debug.section = 0
}

@(private)
debug_spot :: proc() -> Debug_Spot {
	m := debug.maps[debug.map_at]
	return debug.spots[m.first + clamp(debug.section, 0, m.count - 1)]
}

// One tick of the open page (the Setting screen's pages_tick); true closes it.
@(private)
debug_tick :: proc(pressed, repeat: u32) -> (close: bool) {
	confirm := pressed & cpu.lhu(CONFIRM_MASK) != 0
	cancel := pressed & cpu.lhu(CANCEL_MASK) != 0
	switch {
	case cancel:
		return true
	case repeat & (host.PAD_UP | host.PAD_DOWN) != 0:
		game_routine(SOUND, {SOUND_MOVE, 0, 0, 0, 0})
		step := repeat & host.PAD_DOWN != 0 ? 1 : -1
		debug.row = Debug_Row((int(debug.row) + step) %% len(Debug_Row))
	case repeat & (host.PAD_LEFT | host.PAD_RIGHT) != 0:
		// A press starts the count; the repeats of a held direction speed the
		// step up, to cross a hundred maps.
		debug.held = pressed & (host.PAD_LEFT | host.PAD_RIGHT) != 0 ? 0 : debug.held + 1
		step := debug.held < DEBUG_FAST ? 1 : debug.held < DEBUG_FASTER ? 4 : 16
		if repeat & host.PAD_LEFT != 0 {
			step = -step
		}
		if debug_step(step) {
			game_routine(SOUND, {SOUND_MOVE, 0, 0, 0, 0})
		} else {
			game_routine(SOUND, {SOUND_REFUSE, 0, 0, 0, 0})
		}
	case confirm && debug.row != .Jump:
		game_routine(SOUND, {SOUND_CONFIRM, 0, 0, 0, 0})
		debug.row = .Jump
	case confirm:
		game_routine(SOUND, {SOUND_CONFIRM, 0, 0, 0, 0})
		debug_start()
		return true
	}
	return false
}

// Move the row's value; false when it cannot (Jump).
@(private = "file")
debug_step :: proc(step: int) -> bool {
	switch debug.row {
	case .Area:
		debug.area = Debug_Area((int(debug.area) + (step > 0 ? 1 : -1)) %% len(Debug_Area))
		debug.map_at, debug.section = debug.area_from[debug.area], 0
	case .Map:
		n := debug.area_count[debug.area]
		at := (debug.map_at - debug.area_from[debug.area] + step) %% n
		debug.map_at, debug.section = debug.area_from[debug.area] + at, 0
	case .Section:
		debug.section = (debug.section + step) %% debug.maps[debug.map_at].count
	case .Jump:
		return false
	}
	return true
}

@(private = "file")
debug_start :: proc() {
	debug.pending = debug_spot()
	debug.waited, debug.control, debug.cool = 0, 0, 0
	// Held from here, not from the request: nothing may save in between.
	debug.jumped = true
}

// Once per vblank: back out of the camp, then make the request.
@(private)
debug_vblank :: proc() {
	spot, waiting := debug.pending.?
	if !waiting {
		return
	}
	debug.waited += 1
	if debug.waited > DEBUG_GIVE_UP {
		debug.pending = nil
		host.osd_toast("Debug jump gave up")
		return
	}
	if has_control() || on_world_map() {
		debug.control += 1
		if debug.control < DEBUG_SETTLE {
			return
		}
		debug.pending = nil
		script_request(u32(spot.map_id), u32(spot.section), i32(spot.x), i32(spot.z), u32(spot.facing))
		host.osd_toast(fmt.tprintf("Debug jump: %04x.%d (autosave off)", spot.map_id, spot.section))
		return
	}
	debug.control = 0
	if debug.cool > 0 {
		debug.cool -= 1
		return
	}
	// Cancel leaves the Setting screen, then the camp; on the field it does
	// nothing but the dash button's.
	cancel := u16(cpu.lhu(CANCEL_MASK))
	host.press_for(cancel != 0 ? cancel : host.PAD_TRIANGLE, host.TAP_HOLD)
	debug.cool = DEBUG_BACK_OUT
}
