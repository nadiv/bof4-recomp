// A touch screen's controls as a pad's: a stick or a cross, a diamond of
// four buttons and a pair at each top corner, each in one place on every
// screen (Slot), drawn as the game's windows (THEME) and carrying its icons
// (touch_icons.odin). What a button does follows the screen shown; one the
// screen has no use for is faded.
//
// On a field map the stick walks (and runs, pushed far), and Confirm is named
// for what it would act on (interact.odin); a tap on a person walks up and
// talks (tap_walk.odin). The minimap sits at the top left, and a tap opens it
// large (map_view.odin). The title, the card's slots and menus take taps on
// what they show (mouse_menus.odin) and drags that step the cursor; a movie,
// a splash or a talk takes a tap anywhere, and a talk has a button held to
// hurry it. Where the port cannot tell, and in the minigames, which are
// played on the pad, the pad shows ([window] classic_pad always).
//
// The buttons are named for the game's actions and hold whatever the chosen
// controller layout gives each (action_mask).
package qol

import "core:fmt"

import cpu "ps:psx/cpu"
import gpu "ps:psx/gpu"
import host "ps:psx/host"
import mdec "ps:psx/mdec"

import "ps:core"

@(private)
Touch_Screen :: enum u8 {
	Splash,     // the pictures before the title, and unknown ones: a tap goes on
	Title_Menu, // new game, load game, options
	Slots,      // a card screen's choice of memory card
	Files,      // and its save files
	Name,       // naming the hero
	Pad,        // the console's
	Menu,       // lists
	Movie,
	Field,
	World,      // the world map
	Chart,      // the world map zoomed out
	Skill,      // a field skill holds the leader, such as looking out
	Talk,       // a text box or a scene holds the leader
	Choice,
	Battle,
	Map,        // the large map
}

@(private)
Touch_Act :: enum u8 {
	None,
	Map_Open,
	Map_Close,
	Map_Hide,
	Map_In,
	Map_Out,
	Hurry,     // held: a talk or a scene runs unpaced
	More,      // the battle's second command page, held open until pressed again
	Auto,      // the battle's Auto, stepped off, 1x, 2x, 3x (auto_battle.odin)
}

// The AUTO button's caption at each level (auto_battle.odin): off, 1x, 2x, 3x.
@(private = "file")
AUTO_LABELS := [AUTO_LEVELS + 1]string{"AUTO", "AUTO 1x", "AUTO 2x", "AUTO 3x"}

// The world map's leader: what they are about (u8), the game's zoomed-out map
// (Select) among it.
@(private = "file")
WORLD_DOING :: 0x5
@(private = "file")
WORLD_CHART :: 2
// u8, bit 0: Shift is learned, and Confirm on the zoomed-out map travels.
@(private = "file")
SHIFT_FLAGS :: 0x8011b893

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

// The title's overlay (DEMO) in SLOT_ENGINE, and where it stands: u16 phase
// and step, the step's own part, and the title menu's cursor (0 new game, 1
// load game, bit 7 the options below them). On the card screens a byte says
// whether the slot is being chosen, and another which one it is.
@(private = "file")
TITLE_ID :: 0x10
@(private = "file")
TITLE_PHASE :: 0x801148d2
@(private = "file")
TITLE_STEP :: 0x801148d4
@(private = "file")
TITLE_PART :: 0x801148e4
@(private = "file")
TITLE_CURSOR :: 0x801148e6
@(private = "file")
TITLE_OPTIONS :: 0x80
// The card screens, the title's and the camp's: u8 state and its step, then
// the slot and the file under the cursor.
@(private = "file")
CARD_STATE :: 0x8011bf9c
@(private = "file")
CARD_CHOOSING :: 1
@(private = "file")
CARD_LISTING :: 3
@(private = "file")
CARD_STEP :: 0x8011bf9d
@(private = "file")
CARD_SLOT :: 0x8011bfb1
@(private = "file")
CARD_FILE :: 0x8011bfb2
// The files' pictures: three across and five down, each column a little lower
// than the one before, from the first one's corner.
@(private = "file")
FILES :: 15
@(private = "file")
FILES_ACROSS :: 3
@(private = "file")
FILE_ORIGIN :: [2]f32{22, 84}
@(private = "file")
FILE_PITCH :: 20
@(private = "file")
FILE_DROP :: 4
// Where they lie on the title's 320 x 240 screen, as left, top, right,
// bottom.
@(private = "file")
TITLE_BOXES := [3][4]f32{{56, 168, 156, 186}, {160, 168, 262, 186}, {104, 186, 212, 204}}
@(private = "file")
SLOT_BOXES := [2][4]f32{{100, 100, 220, 136}, {100, 136, 220, 175}}

// The command window of a battle (battle.md, Command input): its main page's
// draw, in overlay 0x32, with the window's record in WIN_CURRENT (+8 x, +10
// y, s16) as it runs; the command cursor in the input state; and where the
// four commands lie from the record's spot, and the second page's two, whose
// cursors follow them.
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
SECOND_PAGE :: [4]i32{102, 24, 56, 32}
@(private = "file")
COMMAND_ROW :: 16
@(private = "file")
OBJ_STATE :: 0x4 // u8
@(private = "file")
STATE_FIELD_MENU :: 6 // a field menu, or a field skill under way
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
	icons:        bool, // loaded
	titled:       bool, // the title menu has shown since the title began
	hurrying:     bool, // the Hurry button is held
	more:         bool, // the second command page is held open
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
	case .Menu, .Name, .Title_Menu, .Slots, .Files, .Choice, .Battle, .Map:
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
		hurry(false)
		ui.more = false
		ui.shown = .Pad
		host.touch_layout_set(nil)
		return
	}
	if !ui.icons {
		ui.icons = true
		touch_icons_load()
		host.touch_theme_set(THEME)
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
		case .Map_In:
			map_view_zoom(MAP_ZOOM_STEP)
		case .Map_Out:
			map_view_zoom(1 / MAP_ZOOM_STEP)
		case .Hurry: // while held, below
		case .More:
			ui.more = !ui.more
		case .Auto:
			auto_battle_step()
		}
	}
	if g, ok := host.touch_gesture_take(); ok {
		map_view_gesture(g)
	}
	map_view_vblank()

	now := cpu.vblanks()
	if seen := screen_now(); seen != ui.seen {
		ui.seen, ui.since = seen, now
	}
	// The large map comes and goes with the finger.
	if ui.seen != ui.shown && (now - ui.since >= SETTLE || ui.seen == .Map || ui.shown == .Map) {
		ui.shown = ui.seen
		// A thumb resting from the last screen must not act on a talk, a
		// choice, a battle or a scene.
		#partial switch ui.shown {
		case .Talk, .Choice, .Battle, .Movie, .Splash:
			host.touch_flush()
		}
		if .Game in core.trace.active {
			core.tracef(.Game, "touch: %v (mode %d, engine %02x)", ui.shown, cpu.lhu(GAME_MODE), cpu.lw(SLOT_ENGINE))
		}
	}
	if touch_ui_takes_taps() {
		if tap, ok := host.tap_take(); ok {
			screen_tap(tap)
		}
	}
	hurry(ui.shown == .Talk && host.touch_holds_action(u8(Touch_Act.Hurry)))
	hold_more()
	host.touch_layout_set(layout_of(ui.shown))
}

// Run emulated time unpaced, the sound off, while `on`; the host's flag is
// touched only on a change, as a skipped cinematic sets it too.
@(private = "file")
hurry :: proc(on: bool) {
	if on != ui.hurrying {
		ui.hurrying = on
		host.skipping = on
	}
}

// The second command page (Charge, Escape) shows while the pad's R1 is held:
// More holds it until pressed again, the page is left or Back is.
@(private = "file")
hold_more :: proc() {
	if !ui.more {
		return
	}
	if ui.shown != .Battle || !at_command_window() || host.touch_held() & button_of(.Cancel) != 0 {
		ui.more = false
		return
	}
	host.press_for(host.PAD_R1, 2)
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
	engine := cpu.lw(SLOT_ENGINE)
	field := engine == FLD_MAIN_ID
	if mode == MODE_BATTLE {
		return .Battle
	}
	if mode == MODE_LOADING || field && mode == MODE_NONE {
		// As it was: a load is a moment between two screens.
		return ui.seen == .Map ? .Field : ui.seen
	}
	if !field {
		if engine == TITLE_ID {
			switch phase, step := cpu.lhu(TITLE_PHASE), cpu.lhu(TITLE_STEP); {
			case phase == 1 && step == 2:
				return .Splash
			case phase == 2 && step == 2:
				ui.titled = true
				return .Title_Menu
			case phase == 3 && step == 0:
				if cpu.lhu(TITLE_PART) == 1 {
					return card_screen()
				}
				// The boot's logos pass through here too.
				return ui.titled ? .Name : .Splash
			}
		} else {
			ui.titled = false
		}
		return menu_bar_up() ? .Menu : .Splash
	}
	if mode == MODE_CAMP && !menu_bar_up() {
		if state := cpu.lbu(CARD_STATE); state == CARD_CHOOSING || state == CARD_LISTING {
			return card_screen()
		}
	}
	if mode == MODE_CAMP || mode == MODE_SHOP {
		return .Menu
	}
	if player_control() {
		return .Field
	}
	bars := menu_bar_up()
	if on_world_map() {
		if cpu.lbu(leader_obj() + WORLD_DOING) == WORLD_CHART {
			return .Chart
		}
		return bars ? .Menu : .World
	}
	if cpu.lbu(leader_obj() + OBJ_STATE) == STATE_FIELD_MENU {
		return bars ? .Menu : .Skill
	}
	if box := cpu.lw(TEXT_BOX); in_ram(box) && offers_choice(box) {
		return .Choice
	}
	return bars ? .Menu : .Talk
}

// Where a card screen stands.
@(private = "file")
card_screen :: proc() -> Touch_Screen {
	switch cpu.lbu(CARD_STATE) {
	case CARD_CHOOSING:
		return .Slots
	case CARD_LISTING:
		if cpu.lbu(CARD_STEP) == 0 {
			return .Files
		}
	}
	// Checking the card, or asking whether: a screen of lists.
	return .Choice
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

// A tap at display pixel `p` on the title's own 320 x 240 screen, whatever
// the mode it is shown in.
@(private = "file")
on_title :: proc(p: [2]f32) -> [2]f32 {
	return p * {320 / f32(max(gpu.display.w, 1)), 240 / f32(max(gpu.display.h, 1))}
}

// A tap on a screen of lists: the row tapped is chosen. In a battle a tap off
// any list confirms, as a timed hit wants.
@(private = "file")
screen_tap :: proc(tap: [2]f32) {
	#partial switch ui.shown {
	case .Map:
		map_view_tap(tap)
	case .Menu, .Name, .Choice:
		mouse_menus_tap(tap)
	case .Title_Menu:
		if i, ok := box_at(TITLE_BOXES[:], on_title(tap)); ok {
			cursor := i < 2 ? u32(i) : cpu.lhu(TITLE_CURSOR) & 1 | TITLE_OPTIONS
			cpu.sh(TITLE_CURSOR, cursor)
			host.press_for(host.PAD_CROSS, host.TAP_HOLD)
		}
	case .Slots:
		if i, ok := box_at(SLOT_BOXES[:], on_title(tap)); ok {
			cpu.sb(CARD_SLOT, u32(i))
			host.press_for(button_of(.Confirm), host.TAP_HOLD)
		}
	case .Files:
		// A first tap shows a file, a second takes it.
		if k, ok := file_at(on_title(tap)); ok {
			if u32(k) == cpu.lbu(CARD_FILE) {
				host.press_for(button_of(.Confirm), host.TAP_HOLD)
			} else {
				cpu.sb(CARD_FILE, u32(k))
			}
		}
	case .Battle:
		if !command_tap(tap) && !mouse_menus_tap(tap) {
			host.press_for(button_of(.Confirm), host.TAP_HOLD)
		}
	}
}

// The box of `boxes` (left, top, right, bottom) a tap lies in.
@(private = "file")
file_at :: proc(p: [2]f32) -> (int, bool) {
	for k in 0 ..< FILES {
		across := f32(k % FILES_ACROSS)
		at := p - FILE_ORIGIN - {FILE_PITCH * across, FILE_PITCH * f32(k / FILES_ACROSS) + FILE_DROP * across}
		if at.x >= 0 && at.y >= 0 && at.x < FILE_PITCH && at.y < FILE_PITCH {
			if .Game in core.trace.active {
				core.tracef(.Game, "touch: file %d", k)
			}
			return k, true
		}
	}
	return 0, false
}

@(private = "file")
box_at :: proc(boxes: [][4]f32, tap: [2]f32) -> (int, bool) {
	for b, i in boxes {
		if tap.x >= b[0] && tap.y >= b[1] && tap.x < b[2] && tap.y < b[3] {
			if .Game in core.trace.active {
				core.tracef(.Game, "touch: %v box %d", ui.shown, i)
			}
			return i, true
		}
	}
	return 0, false
}

// A tap on one of the command window's commands takes it: Attack, Special,
// Item or Guard, and with the second page open, Charge or Escape.
@(private = "file")
command_tap :: proc(tap: [2]f32) -> bool {
	// The window drawn lately: its own slides aside.
	if cpu.vblanks() - ui.command_when > 4 {
		return false
	}
	area, first := COMMANDS, i32(0)
	if at_second_page() {
		area, first = SECOND_PAGE, CHARGE
	} else if !at_command_menu() || cpu.lbu(COMMAND_CURSOR) >= CHARGE {
		return false
	}
	x := i32(tap.x) - ui.command_at.x - area[0]
	y := i32(tap.y) - ui.command_at.y - area[1]
	if x < 0 || y < 0 || x >= area[2] || y >= area[3] {
		return false
	}
	command := first + y / COMMAND_ROW
	if .Game in core.trace.active {
		core.tracef(.Game, "touch: command %d", command)
	}
	cpu.sb(COMMAND_CURSOR, u32(command))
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

// The controls keep their places on every screen, as a pad's buttons do: a
// stick or a cross under the left thumb, four buttons in a diamond under the
// right, a button in each top corner and a shoulder beside it. What each one
// does follows the screen; one the screen has no use for shows faded. Places
// and sizes are in the screen's short side, inward from the corner; a wide
// screen leaves each side of the console's picture about 0.4 of it.
@(private = "file")
Slot :: enum u8 {
	Confirm, // the diamond's bottom, the largest
	Back,    // its right
	West,
	North,
	Corner_L, // Select's, where the minimap is
	Corner_R,
	Shoulder_L,
	Shoulder_R,
}

@(private = "file")
Slot_Place :: struct {
	anchor: host.Touch_Anchor,
	at:     [2]f32,
	size:   [2]f32,
}

@(private = "file")
SLOT_PLACES := [Slot]Slot_Place {
	.Confirm    = {.Bottom_Right, {0.27, 0.135}, {0.085, 0.085}},
	.Back       = {.Bottom_Right, {0.135, 0.27}, {0.075, 0.075}},
	.West       = {.Bottom_Right, {0.405, 0.27}, {0.075, 0.075}},
	.North      = {.Bottom_Right, {0.27, 0.405}, {0.075, 0.075}},
	// Below the frame counter, and the shoulders between the minimap and
	// the camp menu's windows.
	.Corner_L   = {.Top_Left, {0.12, 0.14}, {0.07, 0.07}},
	.Corner_R   = {.Top_Right, {0.12, 0.14}, {0.07, 0.07}},
	.Shoulder_L = {.Top_Left, {0.37, 0.08}, {0.09, 0.045}},
	.Shoulder_R = {.Top_Right, {0.37, 0.08}, {0.09, 0.045}},
}

// The stick or the cross: its middle from the bottom left, and its reach.
@(private = "file")
MOVE_AT :: [2]f32{0.25, 0.27}
@(private = "file")
MOVE_R :: 0.15

// What a slot does: pad buttons held or an action of the port's, and its
// caption, sign or picture. With neither it is faded.
@(private = "file")
Use :: struct {
	bits:  u16,
	act:   Touch_Act,
	label: string,
	glyph: host.Touch_Glyph,
	icon:  Touch_Pic,
}

// How a faded slot looks, where the screen gives it nothing to show.
@(private = "file")
SLOT_REST := #partial [Slot]Use {
	.Confirm    = {label = "OK", glyph = .Check},
	.Back       = {label = "BACK", glyph = .Back},
	.Shoulder_L = {glyph = .Left},
	.Shoulder_R = {glyph = .Right},
}

// The game's windows: khaki stone in a cream band and a plum line, charcoal
// words, the cursor's rose round what is held, and its amber tabs.
@(private = "file")
THEME :: host.Touch_Theme {
	body          = {0.72, 0.69, 0.56, 0.88},
	body_low      = {0.60, 0.56, 0.44, 0.88},
	edge          = {0.38, 0.28, 0.35, 0.95},
	rim           = {0.85, 0.82, 0.66, 0.95},
	held_body     = {0.82, 0.69, 0.53, 0.95},
	held_body_low = {0.72, 0.60, 0.44, 0.95},
	held_edge     = {0.78, 0.35, 0.41, 1},
	held_rim      = {0.94, 0.88, 0.72, 1},
	ink           = {0.22, 0.22, 0.22, 1},
	ink_drop      = {0.94, 0.91, 0.78, 0.45},
	tab           = {0.22, 0.19, 0.13, 0.90},
	tab_ink       = {0.88, 0.66, 0.35, 1},
	dim           = 0.4,
}

// The camp menu's button. On the field the port gives it Start
// (camp_menu.odin).
@(private = "file")
menu_button :: proc() -> u16 {
	menu := button_of(.Menu)
	return menu & host.PAD_START == 0 ? host.PAD_START : menu
}

// Confirm on the field or the world map, named for what it would do there;
// faded while there is nothing.
@(private = "file")
act_on :: proc() -> Use {
	confirm := button_of(.Confirm)
	switch interaction() {
	case .None:
	case .Talk:
		return {bits = confirm, label = "TALK", glyph = .Talk}
	case .Check:
		return {bits = confirm, label = "CHECK", glyph = .Search}
	case .Act:
		return {bits = confirm, label = "ACT", glyph = .Check}
	case .Enter:
		return {bits = confirm, label = "ENTER", glyph = .Check}
	case .Look:
		return {bits = confirm, label = "LOOK", glyph = .Search}
	}
	return {}
}

@(private = "file")
party_size :: proc() -> (n: int) {
	for i in u32(0) ..< PARTY_SLOT_COUNT {
		if cpu.lbu(PARTY_SLOTS + i) != EMPTY_SLOT {
			n += 1
		}
	}
	return
}

// The buttons a menu reads beyond confirm and cancel: the face buttons the
// layout leaves sort and look, Select explains. Its lists do not read the
// shoulders, which stay faded.
@(private = "file")
menu_extras :: proc(u: ^[Slot]Use) {
	taken := button_of(.Confirm) | button_of(.Cancel)
	free := [2]Slot{.West, .North}
	n := 0
	for b in ([]Use{{bits = host.PAD_SQUARE, label = "SORT", glyph = .Sort}, {bits = host.PAD_CIRCLE, label = "VIEW", glyph = .Eye}, {bits = host.PAD_TRIANGLE, label = "ALT"}, {bits = host.PAD_CROSS, label = "ALT"}}) {
		if b.bits & taken == 0 && n < len(free) {
			u[free[n]] = b
			n += 1
		}
	}
	if host.PAD_SELECT & taken == 0 {
		u[.Corner_L] = {bits = host.PAD_SELECT, label = "HELP", glyph = .Search}
	}
}

@(private = "file")
layout_of :: proc(screen: Touch_Screen) -> Maybe(host.Touch_Layout) {
	if screen == .Pad {
		return nil
	}
	l := host.Touch_Layout {
		move       = .Cross,
		move_fixed = true,
		move_at    = MOVE_AT,
		move_r     = MOVE_R,
	}
	u: [Slot]Use
	confirm := Use{bits = button_of(.Confirm), label = "OK", glyph = .Check}
	back := Use{bits = button_of(.Cancel), label = "BACK", glyph = .Back}
	switch screen {
	case .Pad:
	case .Splash:
		l.tap_bits, l.move_dim = host.PAD_START | host.PAD_CROSS, true
	case .Movie:
		l.tap_bits, l.move_dim = host.PAD_START, true
	case .Title_Menu:
		u[.Confirm] = confirm
	case .Slots:
		u[.Confirm], u[.Back] = confirm, back
	case .Files, .Choice:
		l.swipe = true
		u[.Confirm], u[.Back] = confirm, back
	case .Name:
		l.swipe = true
		u[.Confirm], u[.Back] = confirm, back
		u[.Corner_R] = {bits = host.PAD_START, label = "DONE", glyph = .Check}
	case .Field:
		l.move = .Stick
		u[.Confirm] = act_on()
		u[.West] = {bits = button_of(.Action), label = "SKILL", icon = .Special}
		u[.North] = {bits = menu_button(), label = "MENU", icon = .Item}
		if config.field_minimap {
			// The minimap itself, while it shows (place).
			u[.Corner_L] = {act = .Map_Open, label = "MAP", glyph = .Search}
		} else {
			// Select brings the minimap back (minimap.odin).
			u[.Corner_L] = {bits = host.PAD_SELECT, label = "MAP", glyph = .Search}
		}
		// Rank changes the walking order: who leads.
		if party_size() > 1 {
			u[.Corner_R] = {bits = button_of(.Rank_R), label = "SWAP", icon = .Change}
		}
		u[.Shoulder_L] = {bits = button_of(.Turn_L), label = "TURN", glyph = .Left}
		u[.Shoulder_R] = {bits = button_of(.Turn_R), label = "TURN", glyph = .Right}
	case .World:
		l.move = .Stick
		u[.Confirm] = act_on()
		u[.West] = {bits = host.PAD_TRIANGLE, label = "CAMP", icon = .Status}
		u[.North] = {bits = menu_button(), label = "MENU", icon = .Item}
		u[.Corner_L] = {bits = host.PAD_SELECT, label = "MAP", glyph = .Search}
	case .Chart:
		// The stick moves about it, and the shoulders jump from place to
		// place. Confirm only travels, which Shift allows.
		l.move = .Stick
		if cpu.lbu(SHIFT_FLAGS) & 1 != 0 {
			u[.Confirm] = confirm
		}
		u[.Back] = back
		u[.Shoulder_L] = {bits = host.PAD_L1, label = "PREV", glyph = .Left}
		u[.Shoulder_R] = {bits = host.PAD_R1, label = "NEXT", glyph = .Right}
	case .Skill:
		l.tap_bits, l.swipe = button_of(.Confirm), true
		u[.Confirm], u[.Back] = confirm, back
	case .Talk:
		// The cross is for a question the port does not tell from speech
		// (offers_choice).
		l.tap_bits, l.swipe = button_of(.Confirm), true
		u[.Confirm] = confirm
		u[.Corner_R] = {act = .Hurry, label = "FAST", glyph = .Fast}
	case .Menu:
		l.swipe = true
		u[.Confirm], u[.Back] = confirm, back
		menu_extras(&u)
	case .Battle:
		l.swipe = true
		// Confirm and Auto stay in reach for the whole battle: a round's
		// timed hits want the one, and the other is as useful while a round
		// plays as at the menu.
		u[.Confirm] = confirm
		level := auto_battle_level()
		u[.Corner_R] = {act = .Auto, label = AUTO_LABELS[level], glyph = level > 0 ? .Check : .Fast}
		if !party_chooses() {
			break
		}
		u[.Back] = back
		if at_command_window() {
			u[.West] = {bits = host.PAD_SQUARE, label = "INFO", glyph = .Search}
			u[.North] = {act = .More, label = ui.more ? "CLOSE" : "MORE", glyph = ui.more ? .Close : .Plus}
			u[.Corner_L] = {bits = host.PAD_SELECT, label = "COMBO", icon = .Special}
		}
	case .Map:
		l.pan, l.move_dim = true, true
		u[.Back] = {act = .Map_Close, label = "CLOSE", glyph = .Close}
		u[.Corner_R] = {act = .Map_Hide, label = "HIDE", glyph = .Eye}
		u[.North] = {act = .Map_In, glyph = .Plus}
		u[.West] = {act = .Map_Out, glyph = .Minus}
	}
	place(&l, u)
	return l
}

// Every slot into `l`, at its own place; while the minimap shows, it is the
// top left's control.
@(private = "file")
place :: proc(l: ^host.Touch_Layout, u: [Slot]Use) {
	for use, slot in u {
		if slot == .Corner_L && host.osd_inset_shown {
			if use.act == .Map_Open {
				host.touch_add(l, {action = u8(Touch_Act.Map_Open), anchor = .Inset})
			}
			continue
		}
		look := use
		dim := use.bits == 0 && use.act == .None
		if dim && use.label == "" && use.glyph == .None && use.icon == .None {
			look = SLOT_REST[slot]
		}
		p := SLOT_PLACES[slot]
		host.touch_add(l, {bits = use.bits, action = u8(use.act), anchor = p.anchor, at = p.at, size = p.size, icon = u8(look.icon), glyph = look.glyph, label = look.label, dim = dim})
	}
}
