// A touch screen's controls as the game's own: the buttons the screen shown
// takes, placed for two thumbs (host.touch_layout_set), in place of a drawn
// PS1 pad. On a field map a stick under the left thumb walks (and runs, pushed
// far), the talk button and the field skill sit under the right, the camp menu
// is at the top right and the minimap at the top left, which a tap opens
// large (map_view.odin). A talk takes a tap anywhere, a menu a tap on its row
// (mouse_menus.odin), and a battle, a choice or a menu has the cross and the
// buttons it reads. Where the port cannot tell, and in the minigames, which
// are played on the pad, the pad shows ([window] classic_pad always).
//
// The buttons are named for the game's actions and hold whatever the chosen
// controller layout gives each (action_mask).
package qol

import "core:fmt"

import cpu "ps:psx/cpu"
import host "ps:psx/host"
import mdec "ps:psx/mdec"

import "ps:core"

@(private)
Touch_Screen :: enum u8 {
	Pad,    // the console's
	Menu,   // lists
	Title,  // the screens before the field with no list up
	Movie,
	Field,
	World,  // the world map
	Talk,   // a text box or a scene holds the leader
	Choice,
	Battle,
	Map,    // the large map
}

@(private)
Touch_Act :: enum u8 {
	None,
	Map_Open,
	Map_Close,
	Map_Hide,
}

@(private = "file")
MODE_NONE :: 0
@(private = "file")
MODE_LOADING :: 1
@(private = "file")
MODE_CAMP :: 3
@(private = "file")
MODE_BATTLE :: 5
@(private = "file")
MODE_SHOP :: 7
// The command window of a battle (battle.md, Command input): its main page's
// draw, in overlay 0x32, with the window's record in WIN_CURRENT (+8 x, +10
// y, s16) as it runs; the command cursor in the input state; and where the
// four commands lie from the record's spot.
@(private = "file")
COMMAND_DRAW :: 0x801c49ec
@(private = "file")
BATTLE_OVERLAY :: 0x32
@(private = "file")
COMMAND_WINDOW :: 0x8011de24
@(private = "file")
COMMAND_CURSOR :: BATTLE_STATE + 15
@(private = "file")
COMMANDS :: [4]i32{44, 24, 56, 64} // x, y, width, height from the window
@(private = "file")
OBJ_STATE :: 0x4 // u8
@(private = "file")
STATE_FIELD_MENU :: 6
@(private = "file")
BOX_CHOICE :: 2 // u8 box +0: a choice, or a wait for the script
@(private = "file")
BOX_TEXT :: 12 // u32, the box's string
// A choice's string is read this far, and an option is at most this long.
@(private = "file")
CHOICE_BYTES :: 160
@(private = "file")
OPTION_MAX :: 28

// Vblanks a screen stands before its buttons replace the last one's, so the
// gaps inside a talk or between a menu's windows do not flicker.
@(private = "file")
SETTLE :: 10

@(private = "file")
ui: struct {
	seen, shown:  Touch_Screen,
	since:        u64,
	// The command window: where it was drawn, and on which vblank.
	command_draw: cpu.Func_Proc,
	command_at:   [2]i32,
	command_when: u64,
}

@(private)
touch_ui_init :: proc() -> bool {
	original, ok := cpu.hook_overlay(COMMAND_DRAW, SLOT_MENU, BATTLE_OVERLAY, command_draw)
	if !ok {
		fmt.eprintf("qol: battle function %08x not found\n", COMMAND_DRAW)
		return false
	}
	ui.command_draw = original
	return true
}

@(private = "file")
command_draw :: proc() {
	if win := cpu.lw(COMMAND_WINDOW); in_ram(win) {
		ui.command_at = {i32(i16(cpu.lhu(win + 8))), i32(i16(cpu.lhu(win + 10)))}
		ui.command_when = cpu.vblanks()
	}
	ui.command_draw()
}

// Whether a tap on the picture is the touch controls', not a walk's.
@(private)
touch_ui_takes_taps :: proc() -> bool {
	#partial switch ui.shown {
	case .Menu, .Title, .Choice, .Battle, .Map:
		return host.touch_ui && !config.window_classic_pad
	}
	return false
}

@(private)
touch_ui_vblank :: proc() {
	if !host.touch_ui {
		return
	}
	// The minimap goes to the screen's own corner, which the console's pad
	// keeps for L1 and L2.
	host.osd_inset_corner = !config.window_classic_pad
	if config.window_classic_pad {
		map_view_close()
		ui.shown = .Pad
		host.touch_layout_set(nil)
		return
	}
	if act, ok := host.touch_action_take(); ok {
		switch Touch_Act(act) {
		case .None:
		case .Map_Open:
			map_view_open()
		case .Map_Close:
			map_view_close()
		case .Map_Hide:
			map_view_close()
			config.field_minimap = false
			config_write({{"field", "minimap", "false"}})
		}
	}
	map_view_vblank()

	now := cpu.vblanks()
	if seen := screen_now(); seen != ui.seen {
		ui.seen, ui.since = seen, now
	}
	// The large map comes and goes with the finger.
	if ui.seen != ui.shown && (now - ui.since >= SETTLE || ui.seen == .Map || ui.shown == .Map) {
		ui.shown = ui.seen
		if .Game in core.trace.active {
			core.tracef(.Game, "touch: %v (mode %d, engine %02x)", ui.shown, cpu.lhu(GAME_MODE), cpu.lw(SLOT_ENGINE))
		}
	}
	if touch_ui_takes_taps() {
		if tap, ok := host.tap_take(); ok {
			screen_tap(tap)
		}
	}
	host.touch_layout_set(layout_of(ui.shown))
}

@(private = "file")
screen_now :: proc() -> Touch_Screen {
	if map_view_shown() {
		return .Map
	}
	if mdec.movie_playing() {
		return .Movie
	}
	if minigame_resident() {
		return .Pad
	}
	mode := cpu.lhu(GAME_MODE)
	field := cpu.lw(SLOT_ENGINE) == FLD_MAIN_ID
	if mode == MODE_BATTLE {
		return .Battle
	}
	if mode == MODE_LOADING || field && mode == MODE_NONE {
		// As it was: a load is a moment between two screens.
		return ui.seen == .Map ? .Field : ui.seen
	}
	if !field {
		return menu_bar_up() ? .Menu : .Title
	}
	if mode == MODE_CAMP || mode == MODE_SHOP {
		return .Menu
	}
	if player_control() {
		return .Field
	}
	bars := menu_bar_up()
	if on_world_map() {
		return bars ? .Menu : .World
	}
	if cpu.lbu(leader_obj() + OBJ_STATE) == STATE_FIELD_MENU {
		return .Menu
	}
	if box := cpu.lw(TEXT_BOX); in_ram(box) && offers_choice(box) {
		return .Choice
	}
	return bars ? .Menu : .Talk
}

// A box waits in one state both on a choice and on its script: a choice's
// string is its options, plain words a line each, with none of the codes or
// quotes of speech.
@(private = "file")
offers_choice :: proc(box: u32) -> bool {
	text := cpu.lw(box + BOX_TEXT)
	if cpu.lbu(box) != BOX_CHOICE || !in_ram(text) {
		return false
	}
	options, run := 1, 0
	for i in u32(0) ..< CHOICE_BYTES {
		switch b := cpu.lbu(text + i); {
		case b == 0:
			return options > 1 && run > 0
		case b == 1 && run > 0:
			options, run = options + 1, 0
		case b < 0x20 || b == '"' || run == OPTION_MAX:
			return false
		case:
			run += 1
		}
	}
	return false
}

// A tap on a screen of lists: the row tapped is chosen. In a battle a tap off
// any list confirms, as a timed hit wants.
@(private = "file")
screen_tap :: proc(tap: [2]f32) {
	#partial switch ui.shown {
	case .Map:
		map_view_tap(tap)
	case .Menu, .Title, .Choice:
		mouse_menus_tap(tap)
	case .Battle:
		if !command_tap(tap) && !mouse_menus_tap(tap) {
			host.press_for(button_of(.Confirm), host.TAP_HOLD)
		}
	}
}

// A tap on one of the command window's commands takes it: Attack, Special,
// Item or Guard.
@(private = "file")
command_tap :: proc(tap: [2]f32) -> bool {
	// The window drawn lately: its second page and its own slides aside.
	if !at_command_menu() || cpu.lbu(COMMAND_CURSOR) > 3 || cpu.vblanks() - ui.command_when > 4 {
		return false
	}
	area := COMMANDS
	x := i32(tap.x) - ui.command_at.x - area[0]
	y := i32(tap.y) - ui.command_at.y - area[1]
	if x < 0 || y < 0 || x >= area[2] || y >= area[3] {
		return false
	}
	if .Game in core.trace.active {
		core.tracef(.Game, "touch: command %d", y / (area[3] / 4))
	}
	cpu.sb(COMMAND_CURSOR, u32(y / (area[3] / 4)))
	host.press_for(button_of(.Confirm), host.TAP_HOLD)
	return true
}

// The pad buttons of action `a`; before the game has filled its table, those
// of its first layout.
@(private)
button_of :: proc(a: Action) -> u16 {
	if mask := action_mask(a); mask != 0 {
		return mask
	}
	#partial switch a {
	case .Confirm:
		return host.PAD_CROSS
	case .Menu:
		return host.PAD_SQUARE
	case .Dash:
		return host.PAD_CIRCLE
	case .Turn_L:
		return host.PAD_L1
	case .Turn_R:
		return host.PAD_R1
	case .Rank_R:
		return host.PAD_R2
	}
	return host.PAD_TRIANGLE
}

// Sizes and places below are in the screen's short side, inward from the
// anchored edges.

@(private = "file")
round :: proc(l: ^host.Touch_Layout, anchor: host.Touch_Anchor, at: [2]f32, r: f32, bits: u16, label: string, glyph: host.Touch_Glyph = .None) {
	host.touch_add(l, {bits = bits, anchor = anchor, at = at, size = {r, r}, label = label, glyph = glyph})
}

@(private = "file")
pill :: proc(l: ^host.Touch_Layout, anchor: host.Touch_Anchor, at: [2]f32, half_width: f32, bits: u16, label: string, act: Touch_Act = .None) {
	host.touch_add(l, {bits = bits, action = u8(act), anchor = anchor, at = at, size = {half_width, 0.045}, label = label})
}

// The two buttons under the right thumb: the one pressed most, and beside it
// the one that backs out.
@(private = "file")
main_pair :: proc(l: ^host.Touch_Layout, main: u16, main_label: string, other: u16, other_label: string) {
	round(l, .Bottom_Right, {0.21, 0.23}, 0.115, main, main_label)
	round(l, .Bottom_Right, {0.44, 0.13}, 0.075, other, other_label)
}

// The camp menu's button, top right under the frame counter. On the field the
// port gives it Start (camp_menu.odin).
@(private = "file")
menu_button :: proc() -> u16 {
	menu := button_of(.Menu)
	return menu & host.PAD_START == 0 ? host.PAD_START : menu
}

// The buttons a list reads beyond confirm and cancel: the face buttons the
// layout leaves, the shoulders, Select and Start. Menus keep the PS1's width,
// so on a long screen they keep to its free sides.
@(private = "file")
list_buttons :: proc(l: ^host.Touch_Layout) {
	l.move = .Cross
	confirm, cancel := button_of(.Confirm), button_of(.Cancel)
	round(l, .Bottom_Right, {0.17, 0.18}, 0.11, confirm, "OK")
	round(l, .Bottom_Right, {0.17, 0.42}, 0.075, cancel, "BACK")
	at := [2]f32{0.31, 0.42}
	for b in ([]struct {
			bit:   u16,
			glyph: host.Touch_Glyph,
		}{{host.PAD_SQUARE, .Square}, {host.PAD_TRIANGLE, .Triangle}, {host.PAD_CIRCLE, .Circle}, {host.PAD_CROSS, .Cross}}) {
		if b.bit & (confirm | cancel) == 0 {
			round(l, .Top_Right, at, 0.055, b.bit, "", b.glyph)
			at.x -= 0.18
		}
	}
	pill(l, .Top_Right, {0.31, 0.17}, 0.075, host.PAD_L1, "L1")
	pill(l, .Top_Right, {0.13, 0.17}, 0.075, host.PAD_R1, "R1")
	pill(l, .Top_Right, {0.31, 0.28}, 0.075, host.PAD_L2, "L2")
	pill(l, .Top_Right, {0.13, 0.28}, 0.075, host.PAD_R2, "R2")
	pill(l, .Top_Left, {0.13, 0.17}, 0.095, host.PAD_SELECT, "SELECT")
	pill(l, .Top_Left, {0.13, 0.29}, 0.095, host.PAD_START, "START")
}

@(private = "file")
layout_of :: proc(screen: Touch_Screen) -> Maybe(host.Touch_Layout) {
	l: host.Touch_Layout
	switch screen {
	case .Pad:
		return nil
	case .Field:
		l.move = .Stick
		main_pair(&l, button_of(.Confirm), "TALK", button_of(.Action), "SKILL")
		round(&l, .Bottom_Right, {0.33, 0.46}, 0.055, button_of(.Turn_L), "", .Left)
		round(&l, .Bottom_Right, {0.13, 0.46}, 0.055, button_of(.Turn_R), "", .Right)
		pill(&l, .Top_Right, {0.13, 0.17}, 0.095, menu_button(), "MENU")
		// Rank changes the walking order: who leads.
		pill(&l, .Top_Right, {0.13, 0.29}, 0.095, button_of(.Rank_R), "SWAP")
		if menu := button_of(.Menu); menu != menu_button() {
			pill(&l, .Top_Right, {0.35, 0.17}, 0.095, menu, "GOAL")
		}
		if config.field_minimap {
			host.touch_add(&l, {action = u8(Touch_Act.Map_Open), anchor = .Inset})
		} else {
			// Select brings the minimap back (minimap.odin).
			pill(&l, .Top_Left, {0.12, 0.12}, 0.085, host.PAD_SELECT, "MAP")
		}
	case .World:
		l.move = .Stick
		main_pair(&l, button_of(.Confirm), "ENTER", host.PAD_TRIANGLE, "CAMP")
		round(&l, .Bottom_Right, {0.33, 0.46}, 0.055, host.PAD_L1, "L1")
		round(&l, .Bottom_Right, {0.13, 0.46}, 0.055, host.PAD_R1, "R1")
		round(&l, .Bottom_Right, {0.43, 0.35}, 0.055, host.PAD_CIRCLE, "", .Circle)
		pill(&l, .Top_Right, {0.13, 0.17}, 0.095, menu_button(), "MENU")
		pill(&l, .Top_Left, {0.12, 0.12}, 0.085, host.PAD_SELECT, "MAP")
	case .Talk:
		l.tap_bits = button_of(.Confirm)
		main_pair(&l, button_of(.Confirm), "NEXT", button_of(.Cancel), "BACK")
		// For a question the port does not tell from speech (offers_choice).
		round(&l, .Bottom_Left, {0.13, 0.30}, 0.055, host.PAD_UP, "", .Up)
		round(&l, .Bottom_Left, {0.13, 0.15}, 0.055, host.PAD_DOWN, "", .Down)
		pill(&l, .Top_Right, {0.13, 0.17}, 0.095, host.PAD_START, "START")
	case .Choice:
		l.move = .Cross
		main_pair(&l, button_of(.Confirm), "OK", button_of(.Cancel), "BACK")
	case .Menu:
		list_buttons(&l)
	case .Title:
		l.move = .Cross
		main_pair(&l, button_of(.Confirm), "OK", button_of(.Cancel), "BACK")
		pill(&l, .Bottom, {0, 0.07}, 0.095, host.PAD_START, "START")
		pill(&l, .Top_Right, {0.31, 0.17}, 0.075, host.PAD_L1, "L1")
		pill(&l, .Top_Right, {0.13, 0.17}, 0.075, host.PAD_R1, "R1")
	case .Movie:
		pill(&l, .Top_Right, {0.13, 0.17}, 0.095, host.PAD_START, "SKIP")
	case .Battle:
		l.move = .Cross
		main_pair(&l, button_of(.Confirm), "OK", button_of(.Cancel), "BACK")
		round(&l, .Bottom_Right, {0.43, 0.35}, 0.062, host.PAD_SQUARE, "", .Square)
		pill(&l, .Top_Right, {0.13, 0.17}, 0.095, host.PAD_R1, "MORE")
		pill(&l, .Top_Right, {0.35, 0.17}, 0.095, host.PAD_SELECT, "COMBO")
		pill(&l, .Top_Right, {0.13, 0.29}, 0.095, host.PAD_L1, "L1")
	case .Map:
		pill(&l, .Top_Right, {0.13, 0.17}, 0.095, 0, "CLOSE", .Map_Close)
		pill(&l, .Top_Right, {0.13, 0.29}, 0.095, 0, "HIDE", .Map_Hide)
	}
	return l
}
