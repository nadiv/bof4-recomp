// Debug auto-load: BOF4_AUTOLOAD=card.slot drives the title screen's Load Game
// by itself, so a run reaches a saved game without the opening or hand-timed
// input. `card` is the memory card (1 or 2) and `slot` the save number on it
// (1..15); the port's autosave writes slot 15 to card 2, so BOF4_AUTOLOAD=2.15
// loads it. With BOF4_WARP as well the loaded save resumes on any map, which
// gives every field scene a reachable, repeatable capture from a blank start.
//
// It only presses what the game's own menu takes: it sets the title cursor to
// Load, the slot, and the file under the cursor (the same bytes the touch
// controls write), then confirms, pacing a press per screen so the menu
// settles between them. Once the field engine is up it stops. A run that never
// reaches the save (a wrong card or slot, an empty file) gives up after
// AUTOLOAD_GIVE_UP vblanks with a message.
package qol

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"

import cpu "ps:psx/cpu"
import host "ps:psx/host"

import "ps:core"

// The title overlay's cursor and the card screen's slot and file, as touch_ui
// reads them; the title id and the card states are its values too.
@(private = "file")
AL_TITLE_ID :: 0x10
@(private = "file")
AL_TITLE_PHASE :: 0x801148d2
@(private = "file")
AL_TITLE_STEP :: 0x801148d4
@(private = "file")
AL_TITLE_PART :: 0x801148e4
@(private = "file")
AL_TITLE_CURSOR :: 0x801148e6
@(private = "file")
AL_CARD_STATE :: 0x8011bf9c
@(private = "file")
AL_CARD_CHOOSING :: 1
@(private = "file")
AL_CARD_LISTING :: 3
@(private = "file")
AL_CARD_STEP :: 0x8011bf9d
@(private = "file")
AL_CARD_SLOT :: 0x8011bfb1
@(private = "file")
AL_CARD_FILE :: 0x8011bfb2
@(private = "file")
AL_MODE_FIELD :: 2
// Vblanks to let a press register and the next screen come up before the
// next, and how long to try before giving up.
@(private = "file")
AUTOLOAD_SETTLE :: 24
@(private = "file")
AUTOLOAD_GIVE_UP :: 2000

@(private = "file")
autoload: struct {
	on:         bool,
	done:       bool,
	card, file: u8, // zero-based, as the card screen stores them
	cool:       int,
	waited:     int,
}

@(private)
autoload_init :: proc() -> bool {
	spec := os.get_env("BOF4_AUTOLOAD", context.temp_allocator)
	if spec == "" {
		return true
	}
	card_s, dot, slot_s := strings.partition(spec, ".")
	card, card_ok := strconv.parse_uint(card_s, 10)
	slot, slot_ok := strconv.parse_uint(slot_s, 10)
	if !card_ok || dot == "" || !slot_ok || card < 1 || card > 2 || slot < 1 || slot > 15 {
		fmt.eprintln("BOF4_AUTOLOAD: expected card.slot, card 1 or 2, slot 1..15; got", spec)
		return false
	}
	autoload.on = true
	autoload.card = u8(card - 1)
	autoload.file = u8(slot - 1)
	return true
}

@(private)
autoload_vblank :: proc() {
	if !autoload.on || autoload.done {
		return
	}
	// The field engine is up: the save is loaded, nothing left to drive.
	if cpu.lw(SLOT_ENGINE) == FLD_MAIN_ID && cpu.lhu(GAME_MODE) == AL_MODE_FIELD {
		autoload.done = true
		if .Game in core.trace.active {
			core.tracef(.Game, "autoload: loaded, field reached")
		}
		return
	}
	autoload.waited += 1
	if autoload.waited > AUTOLOAD_GIVE_UP {
		autoload.done = true
		fmt.eprintln("BOF4_AUTOLOAD: gave up before the field engine came up; check the card and slot")
		return
	}
	if autoload.cool > 0 {
		autoload.cool -= 1
		return
	}
	// Only the title overlay's screens are driven.
	if cpu.lw(SLOT_ENGINE) != AL_TITLE_ID {
		return
	}
	phase, step := cpu.lhu(AL_TITLE_PHASE), cpu.lhu(AL_TITLE_STEP)
	switch {
	case phase == 2 && step == 2:
		// The title menu: pick Load Game, then confirm.
		cpu.sh(AL_TITLE_CURSOR, 1)
		press(host.PAD_CROSS)
	case phase == 3 && step == 0 && cpu.lhu(AL_TITLE_PART) == 1:
		state := cpu.lbu(AL_CARD_STATE)
		switch {
		case state == AL_CARD_CHOOSING:
			// The slot screen: pick the card.
			cpu.sb(AL_CARD_SLOT, u32(autoload.card))
			press(host.PAD_CROSS)
		case state == AL_CARD_LISTING && cpu.lbu(AL_CARD_STEP) == 0:
			// The file list: pick the save file.
			cpu.sb(AL_CARD_FILE, u32(autoload.file))
			press(host.PAD_CROSS)
		case:
			// Reading the card, or the confirm after the file is shown.
			press(host.PAD_CROSS)
		}
	case:
		// The boot movie, logos and splashes before the menu: skip them.
		press(host.PAD_START)
	}
}

@(private = "file")
press :: proc(bits: u16) {
	host.press_for(bits, host.TAP_HOLD)
	autoload.cool = AUTOLOAD_SETTLE
}
