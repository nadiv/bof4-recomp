// The Debug page's window (debug_menu.odin): the choice's rows, what it is
// (its file, its sections, where the party arrives) and a note for the maps
// worth knowing about.
package qol

import "core:fmt"

@(private = "file")
DEBUG_AREA_LETTER := [Debug_Area]byte{.Towns = 'M', .Rooms = 'S', .Routes = 'D', .World = 'E'}

@(private = "file")
DEBUG_ROW_NAME := [Debug_Row]string{.Area = "Area", .Map = "Map", .Section = "Section", .Jump = "Jump"}

// Names the notes give some maps (docs/story-and-maps.md, hor-plus-audit.md).
@(private = "file")
DEBUG_NAMES := [?]struct {
	id:   u16,
	name: string,
} {
	{0x1000, "Sarai"},
	{0x0201, "Sarai tavern"},
	{0x0204, "Sarai shop"},
	{0x0414, "Cliff canyon"},
	{0x040f, "Dungeon"},
	{0x043e, "Forest"},
	{0x043f, "Forest"},
	{0x041a, "Forest, summon"},
	{0x0444, "Dengeki forest"},
	{0x0234, "Dengeki store"},
	{0x1013, "Noritake's Town"},
	{0x1020, "Shyde"},
	{0x0805, "South Desert node"},
	{0x080f, "First desert field"},
	{0x0817, "Opening desert"},
	{0x081e, "Sandflier scene"},
	{0x0821, "Sailing"},
	{0x0831, "Fishing spot"},
}

// Maps the port stopped on in a headless run, jumped to from a save of the
// cliff canyon (the game ran code through tables that a story scene fills in
// first: docs/hor-plus-audit.md). They are listed all the same, with a note.
@(private = "file")
debug_unstable :: proc(id: u16) -> bool {
	switch id {
	case 0x048c, 0x0817, 0x081f, 0x084e:
		return true
	}
	return false
}

@(private = "file")
debug_name :: proc(id: u16) -> string {
	for n in DEBUG_NAMES {
		if n.id == id {
			return n.name
		}
	}
	return ""
}

// The page in a window w wide at x, y; the cursor only while `active`.
@(private)
debug_draw :: proc(x, y, w: int, active: bool) {
	m := debug.maps[debug.map_at]
	spot := debug_spot()
	area := debug.area
	rows: [Debug_Row]string
	rows[.Area] = DEBUG_AREA_NAME[area]
	rows[.Map] = fmt.tprintf("%04x", m.id)
	rows[.Section] = fmt.tprintf("%d", spot.section)
	rows[.Jump] = "Go"
	for row in Debug_Row {
		ry := y + LIST_TOP + int(row) * MENU_LINE_H
		menu_text(x + LIST_X, ry, DEBUG_ROW_NAME[row])
		menu_text_right(x + w - LIST_X, ry, rows[row])
	}
	// What the choice is: its file, its sections, where the party arrives.
	line := y + LIST_TOP + (len(Debug_Row) + 1) * MENU_LINE_H
	menu_text(x + LIST_X, line, fmt.tprintf("File AREA%c%03d", DEBUG_AREA_LETTER[area], m.id & 0xff), MENU_GREY)
	sections := "Sections"
	for k in 0 ..< m.count {
		sections = fmt.tprintf("%s %d", sections, debug.spots[m.first + k].section)
	}
	menu_text(x + LIST_X, line + MENU_LINE_H, menu_text_fit(sections, w - 2 * LIST_X), MENU_GREY)
	menu_text(x + LIST_X, line + 2 * MENU_LINE_H, fmt.tprintf("Arrive %d,%d facing %d", spot.x >> 8, spot.z >> 8, spot.facing), MENU_GREY)
	if debug_unstable(m.id) {
		menu_text(x + LIST_X, line + 3 * MENU_LINE_H, "Crashed in testing", MENU_RED)
	} else if name := debug_name(m.id); name != "" {
		menu_text(x + LIST_X, line + 3 * MENU_LINE_H, menu_text_fit(name, w - 2 * LIST_X), MENU_YELLOW)
	}
	menu_text(x + LIST_X, y + PANEL_H - LIST_TOP - MENU_LINE_H, "Autosave off after jump", MENU_GREY)
	if active {
		game_routine(CURSOR_DRAW, {u32(x + 4), u32(y + LIST_TOP + int(debug.row) * MENU_LINE_H - 2), u32(w - 8), CURSOR_H, 0})
	}
}
