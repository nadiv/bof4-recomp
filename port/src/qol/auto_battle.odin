// Auto battle (not a game feature): the game's own Charge command, chosen for
// the player, at a battle speed of 1x, 2x or 3x, or off.
//
// Charge is the second command page's first command (hold R1 at the command
// window, Charge over Escape): the whole party then fights on its own, round
// after round, until a cancel button is pressed (docs/battle.md, "Auto
// battle"). Auto plays that menu with presses, so the game does the choosing
// and the fighting; nothing is written into its records. The page key (R1) is
// held and Confirm is pulsed once the page is out; the cursor is put on Charge
// if it rests on Escape.
//
// The level is 0 (off), 1, 2 or 3: with it on the battle runs at that many
// times real time (speed.odin), in place of the Speed setting. The AUTO touch
// button and F3 step through off, 1x, 2x, 3x; `[battle] auto_start` starts
// every battle on a level. Turning Auto off while a Charge runs cancels it, so
// the menu is the player's again at the next round.
//
// The message after the last blow ("You won a great victory!") waits for a
// press, so Auto presses it, and the results go on from there by themselves
// with `quick_victory` (victory.odin); without it they wait for the player.
// A command the player began by hand (a target or a list left open when Auto
// came on) is backed out of, not confirmed, so Auto never casts or uses
// something nobody chose.
package qol

import sdl "vendor:sdl2"

import cpu "ps:psx/cpu"
import host "ps:psx/host"

import "ps:core"

// The levels past off: Auto at 1x, 2x and 3x.
@(private)
AUTO_LEVELS :: 3

@(private = "file")
INPUT_COMMAND :: 15 // the command cursor
@(private = "file")
INPUT_STEP :: 1 // 0 at the command window, else a command's own step
@(private = "file")
INPUT_FLAGS_WORD :: 24 // u32; bit 0 is set while a Charge runs
@(private = "file")
CHARGE_FLAG :: 1
// BATTLE_STATE's phase while the victory message waits, and the span in which
// a round plays (2 and 4 are the steps before and after it).
@(private = "file")
PHASE_WON :: 5
@(private = "file")
PHASE_ROUND_FIRST :: 2
@(private = "file")
PHASE_ROUND_LAST :: 4

// Confirm is held PULSE_ON of every PULSE vblanks, as autoplay's is: the
// game reads a press, so a held button would take one step only.
@(private = "file")
PULSE :: 8
@(private = "file")
PULSE_ON :: 3

@(private = "file")
LEVEL_TEXT := [AUTO_LEVELS + 1]string{"Auto battle: off", "Auto battle: 1x", "Auto battle: 2x", "Auto battle: 3x"}

@(private = "file")
auto_battle: struct {
	level:    int,
	// A battle was running at the last vblank.
	seen:     bool,
	// F3 went down, noted on the window's thread.
	toggle:   bool,
	// Auto went off during a Charge: cancel until the round ends.
	release:  bool,
	ticker:   int,
	next_key: proc(k: sdl.KeyboardEvent) -> bool,
}

@(private)
auto_battle_init :: proc() -> bool {
	auto_battle.next_key = host.key_hook
	host.key_hook = auto_battle_key
	return true
}

// host.key_hook: F3 steps the level; any other key goes on to the hook before
// it (the map editor's F4).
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

// The level, 0 off, for the touch button's caption.
@(private)
auto_battle_level :: proc() -> int {
	return auto_battle.level
}

// The battle's speed while Auto is on, and whether it is.
@(private)
auto_battle_speed :: proc() -> (speed: f64, on: bool) {
	return f64(auto_battle.level), auto_battle.level > 0
}

// The AUTO touch button, and F3: off, 1x, 2x, 3x, off.
@(private)
auto_battle_step :: proc() {
	if cpu.lhu(GAME_MODE) != MODE_BATTLE {
		return
	}
	auto_battle.level = (auto_battle.level + 1) % (AUTO_LEVELS + 1)
	auto_battle.ticker = 0
	// Off during a Charge: the game goes on charging until told otherwise.
	auto_battle.release = auto_battle.level == 0 && cpu.lbu(BATTLE_STATE + INPUT_FLAGS_WORD) & CHARGE_FLAG != 0
	host.osd_toast(LEVEL_TEXT[auto_battle.level])
	if .Game in core.trace.active {
		core.tracef(.Game, "auto battle: level %d", auto_battle.level)
	}
}

@(private)
auto_battle_vblank :: proc() {
	in_battle := cpu.lhu(GAME_MODE) == MODE_BATTLE
	if in_battle != auto_battle.seen {
		// Each battle begins as the setting says, however the last one ended.
		auto_battle.seen = in_battle
		auto_battle.level = in_battle ? config.battle_auto_start : 0
		auto_battle.release = false
		auto_battle.ticker = 0
	}
	if auto_battle.toggle {
		auto_battle.toggle = false
		auto_battle_step()
	}
	if !in_battle {
		return
	}
	phase := cpu.lbu(BATTLE_STATE)
	if auto_battle.level == 0 {
		if auto_battle.release {
			cancel_charge(phase)
		}
		return
	}
	if phase == PHASE_WON {
		auto_battle.ticker += 1
		pulse(button_of(.Confirm))
		return
	}
	if !party_chooses() {
		return
	}
	auto_battle.ticker += 1
	switch {
	case at_second_page():
		// Charge and Escape: keep the page out, put the cursor on Charge and
		// take it.
		host.press_for(host.PAD_R1, 2)
		if cpu.lbu(BATTLE_STATE + INPUT_COMMAND) != CHARGE {
			cpu.sb(BATTLE_STATE + INPUT_COMMAND, CHARGE)
			return
		}
		pulse(button_of(.Confirm))
	case at_command_window():
		// The page key is held, as a thumb on R1 would.
		host.press_for(host.PAD_R1, 2)
	case cpu.lbu(BATTLE_STATE + INPUT_STEP) != 0:
		// A command begun by hand: leave it.
		pulse(button_of(.Cancel))
	}
}

// Cancel presses while a Charge runs, until the game gives the menu back (the
// next round's input) or the round is over.
@(private = "file")
cancel_charge :: proc(phase: u32) {
	charging := cpu.lbu(BATTLE_STATE + INPUT_FLAGS_WORD) & CHARGE_FLAG != 0
	if !charging || phase < PHASE_ROUND_FIRST || phase > PHASE_ROUND_LAST {
		auto_battle.release = false
		return
	}
	host.press_for(button_of(.Cancel), 2)
}

@(private = "file")
pulse :: proc(bits: u16) {
	if auto_battle.ticker % PULSE < PULSE_ON {
		host.press_for(bits, 1)
	}
}
