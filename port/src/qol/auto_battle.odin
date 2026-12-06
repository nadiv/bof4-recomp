// Auto battle (not a game feature): while it is on, every member who has to
// choose attacks, so a fight (or a grind) goes by without a press.
//
// It plays the game's own menu rather than writing the choice: the command
// cursor is put on Attack and Confirm is pulsed through the command window and
// the target step, so AP, the cursors kept per member and the target the game
// picks stay the game's. The round runs as it does. The message after the last
// blow ("You won a great victory!") waits for a press, so Auto presses it, and
// the results go on from there by themselves with `quick_victory` (victory.odin);
// without it they wait for the player.
//
// Turned on and off by the AUTO touch button (touch_ui.odin), F3, or the
// config's [battle] auto_start, which starts every battle on it. Turning it
// off hands the menu back on the next vblank. A command the player began by
// hand (a spell list left open when Auto came on) is backed out of, not
// confirmed, so Auto never casts or uses something nobody chose.
package qol

import sdl "vendor:sdl2"

import cpu "ps:psx/cpu"
import host "ps:psx/host"

import "ps:core"

@(private = "file")
INPUT_COMMAND :: 15 // the command cursor, 0 Attack
@(private = "file")
COMMAND_ATTACK :: 0
// BATTLE_STATE's phase while the victory message waits.
@(private = "file")
PHASE_WON :: 5

// Confirm is held PULSE_ON of every PULSE vblanks, as autoplay's is: the
// game reads a press, so a held button would take one step only.
@(private = "file")
PULSE :: 8
@(private = "file")
PULSE_ON :: 3

@(private = "file")
auto_battle: struct {
	on:       bool,
	// A battle was running at the last vblank.
	seen:     bool,
	// F3 went down, noted on the window's thread.
	toggle:   bool,
	ticker:   int,
	next_key: proc(k: sdl.KeyboardEvent) -> bool,
}

@(private)
auto_battle_init :: proc() -> bool {
	auto_battle.next_key = host.key_hook
	host.key_hook = auto_battle_key
	return true
}

// host.key_hook: F3 toggles; any other key goes on to the hook before it (the
// map editor's F4).
@(private = "file")
auto_battle_key :: proc(k: sdl.KeyboardEvent) -> bool {
	if k.keysym.scancode != .F3 {
		return auto_battle.next_key != nil && auto_battle.next_key(k)
	}
	if k.type == .KEYDOWN && k.repeat == 0 {
		auto_battle.toggle = true
	}
	return true
}

// Whether the battle is on Auto, for the touch button's caption.
@(private)
auto_battle_on :: proc() -> bool {
	return auto_battle.on
}

// The AUTO touch button, and F3.
@(private)
auto_battle_toggle :: proc() {
	if cpu.lhu(GAME_MODE) != MODE_BATTLE {
		return
	}
	auto_battle.on = !auto_battle.on
	auto_battle.ticker = 0
	host.osd_toast(auto_battle.on ? "Auto battle: on" : "Auto battle: off")
	if .Game in core.trace.active {
		core.tracef(.Game, "auto battle: %v", auto_battle.on)
	}
}

@(private)
auto_battle_vblank :: proc() {
	in_battle := cpu.lhu(GAME_MODE) == MODE_BATTLE
	if in_battle != auto_battle.seen {
		// Each battle begins as the setting says, however the last one ended.
		auto_battle.seen = in_battle
		auto_battle.on = in_battle && config.battle_auto_start
		auto_battle.ticker = 0
	}
	if auto_battle.toggle {
		auto_battle.toggle = false
		auto_battle_toggle()
	}
	if !in_battle || !auto_battle.on {
		return
	}
	if cpu.lbu(BATTLE_STATE) == PHASE_WON {
		auto_battle.ticker += 1
		pulse(button_of(.Confirm))
		return
	}
	if !party_chooses() {
		return
	}
	auto_battle.ticker += 1
	cursor := cpu.lbu(BATTLE_STATE + INPUT_COMMAND)
	switch {
	case at_second_page():
		// Charge and Escape: never Auto's choice. Back to the first page.
		pulse(button_of(.Cancel))
	case at_command_window():
		if cursor != COMMAND_ATTACK {
			// The cursor is kept per member, and may rest on Special or Guard.
			cpu.sb(BATTLE_STATE + INPUT_COMMAND, COMMAND_ATTACK)
			return
		}
		pulse(button_of(.Confirm))
	case cursor == COMMAND_ATTACK:
		// Attack's target step: take the one the game offers.
		pulse(button_of(.Confirm))
	case:
		// A list begun by hand: leave it.
		pulse(button_of(.Cancel))
	}
}

@(private = "file")
pulse :: proc(bits: u16) {
	if auto_battle.ticker % PULSE < PULSE_ON {
		host.press_for(bits, 1)
	}
}
