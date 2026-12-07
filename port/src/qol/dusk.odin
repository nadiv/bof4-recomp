// The canyon's dusk, made again where a save resumes in it.
//
// After the fall, the canyon floor (map 0414, section 2) darkens as the sun
// goes down: the sunset scene's script calls DUSK_MAKE in the canyon's area
// code (AREAD020). It takes a free model object as an area object (kind
// KIND_AREA, whose turn the area code runs from its own table by the state)
// in state STATE_DUSK, coloured by the script's next byte: 0x40 0x40 0x20,
// or 0x50 0x50 0x30 when the byte is not 0. Each frame that object draws a
// flat quad over the whole picture that subtracts its colour, which leaves
// the canyon dark and blue. Walking into the cave (section 3) ends it.
//
// A save holds no model objects, and loading resumes on the map without the
// scene that made it, so the canyon came back in daylight. The game never
// saves there; Save anywhere and autosave (save.odin) do. So each vblank, on
// that section after the sunset (area 2's progress bit DUSK_BIT set; the
// scene sets it only after it has made the object, and CAMP_BIT is set in
// the cave), when no such object runs, DUSK_MAKE is run again with the
// script's zero byte. The check runs every vblank, not in the field's tick:
// the field tick starts only once the picture has faded up, so a load showed
// a daylight fade before the tint came in (headless: presents 3228-3240
// daylight, dusk from 3246). The darker colour is the night the party walks
// out of the cave in, which is a scene from start to end (leader state 2),
// so no save is made in it.
package qol

import cpu "ps:psx/cpu"

import "ps:core"

@(private = "file")
DUSK_MAP :: 0x0414
@(private = "file")
DUSK_SECTION :: 2
@(private = "file")
DUSK_OVERLAY :: 0x113 // AREAD020 at SLOT_WORLD; an overlay's first word is its id
@(private = "file")
DUSK_MAKE :: 0x801f161c // a0 = the script's object: reads the byte at its script pointer, steps past it
@(private = "file")
DUSK_AREA :: 2
@(private = "file")
DUSK_BIT :: 4 // set as control comes back after the sunset
@(private = "file")
CAMP_BIT :: 5 // set in the cave

// Model objects: +0 bit 0 in use, +1 kind, +2 state.
@(private = "file")
MODEL_USED :: 0x1
@(private = "file")
MODEL_KIND :: 1
@(private = "file")
MODEL_STATE :: 2
@(private = "file")
KIND_AREA :: 0x1c
@(private = "file")
STATE_DUSK :: 2

@(private = "file")
OBJ_SCRIPT :: 0xb0 // u32, an object's script pointer

// Scratch frame on the emulated stack: the callee's argument save area, a
// stand-in object, and the zero byte its script pointer points at.
@(private = "file")
SCRATCH_FRAME :: 0xd0
@(private = "file")
SCRATCH_OBJ :: 0x10
@(private = "file")
SCRATCH_BYTE :: 0xc8

@(private)
dusk_vblank :: proc() {
	if cpu.lhu(MAP_ID) != DUSK_MAP || cpu.lbu(MAP_SECTION) != DUSK_SECTION || cpu.lw(SLOT_WORLD) != DUSK_OVERLAY {
		return
	}
	if cpu.lw(AREA_WORDS + DUSK_AREA * 4) & (1 << DUSK_BIT) == 0 || cpu.lw(AREA_WORDS + DUSK_AREA * 4) & (1 << CAMP_BIT) != 0 {
		return
	}
	for i in u32(0) ..< MODEL_OBJ_COUNT {
		obj := MODEL_OBJS + i * MODEL_OBJ_SIZE
		if cpu.lbu(obj) & MODEL_USED != 0 && cpu.lbu(obj + MODEL_KIND) == KIND_AREA && cpu.lbu(obj + MODEL_STATE) == STATE_DUSK {
			return
		}
	}
	c := &cpu.state
	regs, hi, lo := c.r, c.hi, c.lo
	c.r[29] -= SCRATCH_FRAME
	obj := c.r[29] + SCRATCH_OBJ
	cpu.sw(obj + OBJ_SCRIPT, c.r[29] + SCRATCH_BYTE)
	cpu.sb(c.r[29] + SCRATCH_BYTE, 0)
	c.r[4] = obj
	cpu.call(DUSK_MAKE)
	c.r, c.hi, c.lo = regs, hi, lo
	if .Game in core.trace.active {
		core.tracef(.Game, "dusk: made again on %04x.%d", DUSK_MAP, DUSK_SECTION)
	}
}
