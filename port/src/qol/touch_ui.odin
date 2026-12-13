// A touch screen's controls as a phone game's own: the buttons the screen
// shown takes, placed for two thumbs (host.touch_layout_set) and carrying the
// game's own icons (touch_icons.odin), in place of a drawn PS1 pad.
//
// On a field map a stick under the left thumb walks (and runs, pushed far);
// under the right sit the field skill and, while there is someone or
// something to act on (interact.odin), a button for it; a tap on a person
// walks up and talks (tap_walk.odin). The camp menu is at the top right and
// the minimap at the top left, which a tap opens large (map_view.odin). The
// title, the card's slots and menus take taps on what they show
// (mouse_menus.odin) and drags that step the cursor; a movie, a splash or a
// talk takes a tap anywhere, and a talk has a button held to hurry it. A
// battle's buttons show while the party chooses. A fishing spot has the stick,
// a button to cast and the game's menu and help to walk it, and once the rod
// is out the stick aims and works the lure beside cast, or reel. The other
// minigames have their own buttons while their code runs (minigames.odin).
// Where the port cannot tell, the pad shows ([window] classic_pad always).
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
	Spot,       // walking a fishing spot
	Fishing,    // the rod out: aiming, casting, the lure in the water
	Crane,      // the minigames (minigames.odin), while they are played
	Sailing,
	Ride,
	Race,
	Gondola,
	Trap,
	Chase,
	Kecak,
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
@(private = "file")
MODE_FISHING_MENU :: 9
// Fishing (overlay 024): the leader's state while the rod is out, and the
// lure's, a byte: 1 in hand, 3 thrown, 6 in the water, 7 with a fish on.
@(private = "file")
STATE_ROD_OUT :: 15
@(private = "file")
FISH_LURE :: 0x801192d0
@(private = "file")
LURE_OUT :: 3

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
// Vblanks the buttons take to come back after a black screen; how far a
// screen fade is to count as black; and the vblanks without a fade drawn
// after which a screen last faded black is taken as cut to.
@(private = "file")
VEIL_VBLANKS :: 12
@(private = "file")
BLACK :: 0.95
@(private = "file")
BLACK_MAX :: 120

@(private = "file")
ui: struct {
	seen, shown:  Touch_Screen,
	since:        u64,
	// The screen has gone black and the next one does not stand yet; and
	// how solid the buttons are, 0 to 1, of the Pad alpha set.
	black:        bool,
	solid:        f32,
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
		host.pad_opacity = f32(config.window_pad_opacity)
		host.touch_layout_set(nil)
		return
	}
	if !ui.icons {
		ui.icons = true
		touch_icons_load()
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
		case .Talk, .Choice, .Battle, .Movie, .Splash, .Fishing, .Crane, .Sailing, .Ride, .Race, .Gondola, .Trap, .Chase, .Kecak:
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
	fade_buttons()
	host.touch_layout_set(layout_of(ui.shown))
}

// The buttons go with the picture: out with the game's fade, not drawn over
// the black of a load, and back once the game fades in and the next screen's
// are in place. A box of text on a black screen keeps them.
@(private = "file")
fade_buttons :: proc() {
	fade := screen_fade()
	level, age := fade_last()
	switch {
	case dialogue_up():
		fade, ui.black = 0, false
	case fade >= BLACK:
		ui.black = true
	case !loading() && ui.seen == ui.shown && (level < BLACK || age > BLACK_MAX):
		ui.black = false
	}
	ui.solid = ui.black ? 0 : min(ui.solid + 1.0 / VEIL_VBLANKS, 1)
	host.pad_opacity = f32(config.window_pad_opacity) * ui.solid * (1 - fade)
}

@(private = "file")
loading :: proc() -> bool {
	mode := cpu.lhu(GAME_MODE)
	return mode == MODE_LOADING || cpu.lw(SLOT_ENGINE) == FLD_MAIN_ID && mode == MODE_NONE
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
	// A minigame's own controls, but for its boxes and lists.
	playing := minigame_playing()
	if playing != .None && !dialogue_up() && !menu_bar_up() {
		switch playing {
		case .None, .Blocks: // the field's controls, with its own beside them
		case .Gondola:
			return .Gondola
		case .Trap:
			return .Trap
		case .Chase:
			return .Chase
		case .Kecak:
			return .Kecak
		case .Crane:
			return .Crane
		case .Sailing:
			return .Sailing
		case .Ride:
			return .Ride
		case .Race:
			return .Race
		}
	}
	fishing := fishing_here()
	// The games house's other screens.
	if kecak_resident() {
		return .Pad
	}
	mode := cpu.lhu(GAME_MODE)
	engine := cpu.lw(SLOT_ENGINE)
	field := engine == FLD_MAIN_ID
	// A fishing spot's own screens; its help boxes are any field's.
	if fishing {
		if mode == MODE_FISHING_MENU {
			return .Choice
		}
		if field && mode == GAME_MODE_FIELD && cpu.lbu(leader_obj() + OBJ_STATE) == STATE_ROD_OUT {
			return .Fishing
		}
	}
	if mode == MODE_BATTLE {
		return .Battle
	}
	if loading() {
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
		return fishing_walking() ? .Spot : .Field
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

// Sizes and places below are in the screen's short side, inward from the
// anchored edges. A wide screen leaves each side of the console's picture
// about 0.4 of it, where the buttons keep.

// A round button holding `bits`, with a sign or one of the game's pictures
// over its caption.
@(private = "file")
round :: proc(l: ^host.Touch_Layout, anchor: host.Touch_Anchor, at: [2]f32, r: f32, bits: u16, label: string, glyph: host.Touch_Glyph = .None, icon: Touch_Pic = .None) {
	host.touch_add(l, {bits = bits, anchor = anchor, at = at, size = {r, r}, label = label, glyph = glyph, icon = u8(icon)})
}

// A round button of the port's own.
@(private = "file")
act_button :: proc(l: ^host.Touch_Layout, anchor: host.Touch_Anchor, at: [2]f32, r: f32, act: Touch_Act, label: string, glyph: host.Touch_Glyph) {
	host.touch_add(l, {action = u8(act), anchor = anchor, at = at, size = {r, r}, label = label, glyph = glyph})
}

// The right thumb's pair on a screen of lists: confirm, above the one that
// backs out.
@(private = "file")
ok_back :: proc(l: ^host.Touch_Layout) {
	round(l, .Bottom_Right, {0.17, 0.18}, 0.1, button_of(.Cancel), "BACK", .Back)
	round(l, .Bottom_Right, {0.17, 0.42}, 0.085, button_of(.Confirm), "OK", .Check)
}

// The camp menu's button. On the field the port gives it Start
// (camp_menu.odin).
@(private = "file")
menu_button :: proc() -> u16 {
	menu := button_of(.Menu)
	return menu & host.PAD_START == 0 ? host.PAD_START : menu
}

// What to act on, under the right thumb, while there is anything.
@(private = "file")
act_on :: proc(l: ^host.Touch_Layout) {
	label: string
	glyph: host.Touch_Glyph
	switch interaction() {
	case .None:
		return
	case .Talk:
		label, glyph = "TALK", .Talk
	case .Check:
		label, glyph = "CHECK", .Search
	case .Act:
		label, glyph = "ACT", .Check
	case .Enter:
		label, glyph = "ENTER", .Check
	case .Look:
		label, glyph = "LOOK", .Search
	}
	round(l, .Bottom_Right, {0.2, 0.22}, 0.12, button_of(.Confirm), label, glyph)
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
// layout leaves sort and look, Select explains. The shoulders have none: the
// game's menus never read L1 or R1. A shop reads only Select, so it shows
// just HELP: a SORT or VIEW button there would do nothing.
@(private = "file")
menu_buttons :: proc(l: ^host.Touch_Layout) {
	l.swipe = true
	ok_back(l)
	taken := button_of(.Confirm) | button_of(.Cancel)
	shop := cpu.lhu(GAME_MODE) == MODE_SHOP
	n := 0
	for b in ([]struct {
			bit:   u16,
			label: string,
			glyph: host.Touch_Glyph,
		}{{host.PAD_SQUARE, "SORT", .Sort}, {host.PAD_CIRCLE, "VIEW", .Eye}, {host.PAD_TRIANGLE, "ALT", .None}, {host.PAD_CROSS, "ALT", .None}, {host.PAD_SELECT, "HELP", .Search}}) {
		if shop && b.bit != host.PAD_SELECT {
			continue
		}
		if b.bit & taken == 0 {
			// Two abreast, to stay clear of OK below.
			round(l, .Top_Right, {n % 2 == 0 ? 0.31 : 0.12, 0.13 + 0.17 * f32(n / 2)}, 0.065, b.bit, b.label, b.glyph)
			n += 1
		}
	}
}

@(private = "file")
layout_of :: proc(screen: Touch_Screen) -> Maybe(host.Touch_Layout) {
	l: host.Touch_Layout
	switch screen {
	case .Pad:
		return nil
	case .Splash:
		l.tap_bits = host.PAD_START | host.PAD_CROSS
	case .Movie:
		l.tap_bits = host.PAD_START
	case .Title_Menu:
	case .Slots:
		round(&l, .Bottom_Right, {0.17, 0.18}, 0.1, button_of(.Cancel), "BACK", .Back)
	case .Files:
		l.swipe = true
		ok_back(&l)
	case .Name:
		l.swipe = true
		ok_back(&l)
		round(&l, .Top_Right, {0.13, 0.17}, 0.075, host.PAD_START, "DONE", .Check)
	case .Field:
		l.move = .Stick
		act_on(&l)
		if minigame_playing() == .Blocks {
			round(&l, .Bottom_Right, {0.14, 0.48}, 0.085, host.PAD_CIRCLE, "PUSH", .Up)
			round(&l, .Bottom_Right, {0.36, 0.42}, 0.075, host.PAD_CROSS, "PULL", .Down)
		}
		round(&l, .Bottom_Right, {0.46, 0.13}, 0.085, button_of(.Action), "SKILL", icon = .Special)
		round(&l, .Top_Right, {0.13, 0.17}, 0.075, menu_button(), "MENU", icon = .Item)
		// Rank changes the walking order: who leads.
		if party_size() > 1 {
			round(&l, .Top_Right, {0.31, 0.17}, 0.065, button_of(.Rank_R), "SWAP", icon = .Change)
		}
		if config.field_minimap {
			host.touch_add(&l, {action = u8(Touch_Act.Map_Open), anchor = .Inset})
		} else {
			// Select brings the minimap back (minimap.odin).
			round(&l, .Top_Left, {0.13, 0.13}, 0.075, host.PAD_SELECT, "MAP", .Search)
		}
	case .Spot:
		l.move = .Stick
		// Cast shows where the game lights its own, unless there is someone
		// or something to act on.
		if interaction() != .None {
			act_on(&l)
		} else if fishing_castable() {
			round(&l, .Bottom_Right, {0.2, 0.22}, 0.12, button_of(.Confirm), "CAST", .Check)
		}
		round(&l, .Top_Right, {0.13, 0.17}, 0.075, menu_button(), "MENU", icon = .Item)
		round(&l, .Top_Right, {0.31, 0.17}, 0.065, host.PAD_SELECT, "HELP", .Search)
		if config.field_minimap {
			host.touch_add(&l, {action = u8(Touch_Act.Map_Open), anchor = .Inset})
		}
	case .Crane:
		l.move = .Stick
		round(&l, .Bottom_Right, {0.2, 0.22}, 0.12, host.PAD_CIRCLE, "HOOK", .Down)
	case .Sailing:
		// The game's own box names these: Row, Sail and Explore (Anchor
		// by a port).
		l.move = .Stick
		round(&l, .Bottom_Right, {0.2, 0.22}, 0.12, host.PAD_CROSS, "SAIL", .Up)
		round(&l, .Bottom_Right, {0.46, 0.13}, 0.085, host.PAD_CIRCLE, "ROW", .Fast)
		round(&l, .Bottom_Right, {0.14, 0.48}, 0.08, host.PAD_TRIANGLE, "LAND", .Search)
	case .Ride:
		// The stick goes forward and steers; the game's menu button is
		// the field's (camp_menu.odin turns it into the game's own).
		l.move = .Stick
		round(&l, .Top_Right, {0.13, 0.17}, 0.075, menu_button(), "MENU", icon = .Item)
	case .Race:
		l.move = .Stick
		round(&l, .Bottom_Right, {0.2, 0.22}, 0.12, host.PAD_CIRCLE, "GO", .Fast)
		// Above: the race's clock stands left of the big button.
		round(&l, .Bottom_Right, {0.14, 0.48}, 0.085, host.PAD_CROSS, "BRAKE", .Close)
	case .Gondola:
		round(&l, .Bottom_Right, {0.2, 0.22}, 0.12, button_of(.Confirm), "GO", .Fast)
		round(&l, .Bottom_Right, {0.46, 0.13}, 0.085, button_of(.Cancel), "JUMP", .Up)
	case .Trap:
		// Shaken loose with the directions: a cross is quicker than a stick.
		l.move = .Cross
	case .Chase:
		l.move = .Stick
		round(&l, .Bottom_Right, {0.2, 0.22}, 0.12, host.PAD_CIRCLE, "RUN", .Fast)
	case .Kecak:
		l.move = .Stick
		round(&l, .Bottom_Right, {0.2, 0.22}, 0.12, button_of(.Confirm), "BEAT", .Check)
		round(&l, .Bottom_Right, {0.46, 0.13}, 0.085, button_of(.Cancel), "BACK", .Back)
		round(&l, .Top_Right, {0.13, 0.17}, 0.075, host.PAD_START, "PAUSE", .None)
		round(&l, .Top_Left, {0.13, 0.13}, 0.075, host.PAD_SELECT, "HELP", .Search)
	case .Fishing:
		// The stick is the game's directions: aim, move the lure, pull down
		// to raise the rod. Confirm casts and reels; cancel takes the lure
		// back, or puts the rod away.
		l.move = .Stick
		out := cpu.lbu(FISH_LURE) >= LURE_OUT
		round(&l, .Bottom_Right, {0.2, 0.22}, 0.12, button_of(.Confirm), out ? "REEL" : "CAST", .Check)
		// Above, not beside: the depth meter stands left of the big button.
		round(&l, .Bottom_Right, {0.14, 0.48}, 0.08, button_of(.Cancel), "BACK", .Back)
		round(&l, .Top_Left, {0.13, 0.13}, 0.075, button_of(.Turn_L), "TURN", .Left)
		round(&l, .Top_Right, {0.13, 0.13}, 0.075, button_of(.Turn_R), "TURN", .Right)
	case .World:
		l.move = .Stick
		act_on(&l)
		// Under MENU: the game's signpost has the foot's right, and the
		// stick's thumb its left.
		round(&l, .Top_Right, {0.13, 0.37}, 0.075, host.PAD_TRIANGLE, "CAMP", icon = .Status)
		round(&l, .Top_Right, {0.13, 0.17}, 0.075, menu_button(), "MENU", icon = .Item)
		round(&l, .Top_Left, {0.13, 0.13}, 0.075, host.PAD_SELECT, "MAP", .Search)
	case .Chart:
		// The stick moves about it, and the shoulders jump from place to
		// place. Confirm only travels, which Shift allows.
		l.move = .Stick
		if cpu.lbu(SHIFT_FLAGS) & 1 != 0 {
			ok_back(&l)
		} else {
			round(&l, .Bottom_Right, {0.17, 0.18}, 0.1, button_of(.Cancel), "BACK", .Back)
		}
		round(&l, .Top_Left, {0.13, 0.13}, 0.075, host.PAD_L1, "PREV", .Left)
		round(&l, .Top_Right, {0.13, 0.13}, 0.075, host.PAD_R1, "NEXT", .Right)
	case .Skill:
		l.tap_bits, l.swipe = button_of(.Confirm), true
		round(&l, .Bottom_Right, {0.17, 0.18}, 0.1, button_of(.Cancel), "BACK", .Back)
	case .Talk:
		// The swipe is for a question the port does not tell from speech
		// (offers_choice).
		l.tap_bits, l.swipe = button_of(.Confirm), true
		act_button(&l, .Top_Right, {0.13, 0.13}, 0.065, .Hurry, "FAST", .Fast)
	case .Choice:
		l.swipe = true
		ok_back(&l)
	case .Menu:
		menu_buttons(&l)
	case .Battle:
		l.swipe = true
		// Auto stays in reach for the whole battle: it is as useful while a
		// round plays as at the menu.
		level := auto_battle_level()
		act_button(&l, .Top_Left, {0.13, 0.13}, 0.065, .Auto, AUTO_LABELS[level], level > 0 ? .Check : .Fast)
		// While a round plays a tap confirms, for a timed hit, and nothing
		// more is read.
		if !party_chooses() {
			break
		}
		round(&l, .Bottom_Right, {0.16, 0.17}, 0.095, button_of(.Cancel), "BACK", .Back)
		if at_command_window() {
			round(&l, .Bottom_Right, {0.40, 0.13}, 0.075, host.PAD_SQUARE, "INFO", .Search)
			act_button(&l, .Top_Right, {0.13, 0.17}, 0.07, .More, ui.more ? "CLOSE" : "MORE", ui.more ? .Close : .Plus)
			round(&l, .Top_Right, {0.30, 0.17}, 0.07, host.PAD_SELECT, "COMBO", icon = .Special)
		}
	case .Map:
		l.pan = true
		act_button(&l, .Top_Right, {0.13, 0.17}, 0.075, .Map_Close, "CLOSE", .Close)
		act_button(&l, .Top_Right, {0.13, 0.35}, 0.065, .Map_Hide, "HIDE", .Eye)
		act_button(&l, .Bottom_Right, {0.17, 0.38}, 0.085, .Map_In, "", .Plus)
		act_button(&l, .Bottom_Right, {0.17, 0.17}, 0.085, .Map_Out, "", .Minus)
	}
	return l
}
