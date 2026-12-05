// What Confirm would do for the leader standing on a field or the world map,
// for the touch screen's talk button (touch_ui.odin). The game's own tests run
// beside its stand, as far as they change nothing: on a field map
// (STAND_CONFIRM) a person or a thing in front of the leader, a tile to
// examine, a tile climbed or leapt from; on the world map the way into a
// place, and the road's balloons ("?" and "!").
//
// A few field maps act on Confirm at spots their scripts alone know, which
// cannot be tried without running them: there the button stays.
package qol

import cpu "ps:psx/cpu"
import host "ps:psx/host"
import io "ps:psx/io"

import "ps:core"

// (obj) a stand's Confirm: talk, examine, climb.
@(private = "file")
STAND_CONFIRM :: 0x801d0c04
// (pos, obj, direction) -> the person's slot in NPCS, or -1.
@(private = "file")
NPC_AT :: 0x801d09c8
// (pos, direction) -> the record of what the cell at pos shows, or 0.
@(private = "file")
EXAMINE_AT :: 0x801d0828
// u8 x5: the turns from the facing that Confirm tries, in order.
@(private = "file")
CONFIRM_TURNS :: 0x801e3150
@(private = "file")
TURNS :: 5
// The world map's overlay (SLOT_WORLD): the leader on a place's spot, and the
// road's balloons, where Confirm meets what the walk came on. All take input
// at substate 1. The "?" goes away by itself; the "!" stays until Confirm, so
// without a button for it a touch screen cannot go on.
@(private = "file")
SLOT_WORLD :: 0x801f0800
@(private = "file")
WORLD_ID :: 0x229
@(private = "file")
WORLD_STAND :: 0x801f17d0
@(private = "file")
WORLD_ROAD :: 0x801f37fc
@(private = "file")
WORLD_ALERT :: 0x801f2258
@(private = "file")
WORLD_INPUT :: 1
@(private = "file")
OBJ_STEP :: 0x6 // u8
// (pos, direction, 0, out u8) -> nonzero when the world map's leader may go in.
@(private = "file")
WAY_IN :: 0x801d5828
@(private = "file")
WAY_IN_RET :: 0x801f1bc4
// Where STAND_CONFIRM's own calls return.
@(private = "file")
NEXT_POS_RET :: 0x801d0ccc
@(private = "file")
NPC_AT_RET :: 0x801d0cdc
@(private = "file")
EXAMINE_AT_RET :: 0x801d0d8c
@(private = "file")
ATTR_RET :: 0x801d0db8

@(private = "file")
OBJ_POS :: 0xc
@(private = "file")
OBJ_DIRECTION :: 0x4c // u8, world direction faced
@(private = "file")
NPC_TYPE :: 1 // u8
// A person of this type is acted on rather than talked to.
@(private = "file")
NPC_THING :: 9

// Maps whose scripts act on Confirm at spots of their own.
@(private = "file")
SCRIPTED_MAPS := [?]u32{0x407, 0x41d, 0x433, 0x453, 0x45c, 0x1015, 0x101f}

// The test's stack frame: the callees' argument area, then the cell tried.
@(private = "file")
FRAME :: 0x40
@(private = "file")
FRAME_CELL :: 0x20

// Vblanks a test stands: they run at each of the game's own frames, and not
// while the leader steps or is held.
@(private = "file")
FRESH :: 6
@(private = "file")
OBJ_STATE :: 0x4 // u8
// A leader left standing a while: their stand rests, and the last test holds
// as long as they stay put.
@(private = "file")
STATE_IDLE :: 8

// Where the leader stands.
@(private = "file")
Spot :: struct {
	x, height, z, facing, map_id: u32,
}

@(private)
Interaction :: enum u8 {
	None,
	Talk,  // a person
	Check, // a thing, or a spot to examine
	Act,   // a tile to climb or leap from, or a map's own spot
	Enter, // a place on the world map
	Look,  // a road's balloon
}

@(private = "file")
interact: struct {
	confirm: cpu.Func_Proc,
	stand:   cpu.Func_Proc, // WORLD_STAND
	road:    cpu.Func_Proc, // WORLD_ROAD
	alert:   cpu.Func_Proc, // WORLD_ALERT
	found:   Interaction,
	at:      u64, // vblank of the test
	spot:    Spot, // and where it was made
	person:  u32, // the NPC slot the last field test met, NPC_COUNT none
}

@(private)
interact_init :: proc() -> bool {
	interact.confirm = hook_field(STAND_CONFIRM, stand_confirm) or_return
	interact.stand = cpu.hook_overlay(WORLD_STAND, SLOT_WORLD, WORLD_ID, world_stand) or_return
	interact.road = cpu.hook_overlay(WORLD_ROAD, SLOT_WORLD, WORLD_ID, world_road) or_return
	interact.alert = cpu.hook_overlay(WORLD_ALERT, SLOT_WORLD, WORLD_ID, world_alert) or_return
	return true
}

// What Confirm would do now; .None unless the leader stands.
@(private)
interaction :: proc() -> Interaction {
	if cpu.vblanks() - interact.at <= FRESH {
		return interact.found
	}
	if interact.found != .None && cpu.lbu(leader_obj() + OBJ_STATE) == STATE_IDLE && spot() == interact.spot {
		return interact.found
	}
	return .None
}

// The NPC slot of the person or thing Confirm would act on now.
@(private)
interaction_person :: proc() -> (slot: u32, ok: bool) {
	#partial switch interaction() {
	case .Talk, .Check:
		return interact.person, interact.person < NPC_COUNT
	}
	return
}

@(private = "file")
spot :: proc() -> Spot {
	obj := leader_obj()
	pos := obj + OBJ_POS
	return {cpu.lw(pos), cpu.lw(pos + 4), cpu.lw(pos + 8), cpu.lbu(obj + OBJ_DIRECTION), cpu.lhu(MAP_ID)}
}

@(private = "file")
stand_confirm :: proc() {
	obj := cpu.state.r[4]
	interact.confirm()
	if testing() && cpu.state.r[2] == 0 && obj == leader_obj() {
		note(test_apart(obj, field_test))
	}
}

@(private = "file")
world_stand :: proc() {
	obj := cpu.state.r[4]
	input := cpu.lbu(obj + OBJ_STEP) == WORLD_INPUT
	interact.stand()
	if testing() && input && cpu.lbu(obj + OBJ_STEP) == WORLD_INPUT {
		note(test_apart(obj, world_test))
	}
}

@(private = "file")
world_road :: proc() {
	obj := cpu.state.r[4]
	interact.road()
	note_balloon(obj)
}

@(private = "file")
world_alert :: proc() {
	obj := cpu.state.r[4]
	interact.alert()
	note_balloon(obj)
}

@(private = "file")
note_balloon :: proc(obj: u32) {
	if testing() && cpu.lbu(obj + OBJ_STEP) == WORLD_INPUT {
		note(.Look)
	}
}

// Only for a touch screen, as the tests call into the game.
@(private = "file")
testing :: proc() -> bool {
	return host.touch_ui && !io.events_frozen
}

@(private = "file")
note :: proc(found: Interaction) {
	if found != interact.found && .Game in core.trace.active {
		core.tracef(.Game, "interact: %v", found)
	}
	interact.found, interact.at, interact.spot = found, cpu.vblanks(), spot()
}

// Run `test` on a stack frame of its own, with the machine's registers and
// clock put back after it and no event let in: the game sees nothing of it.
@(private = "file")
test_apart :: proc(obj: u32, test: proc(obj, out: u32) -> Interaction) -> Interaction {
	c := &cpu.state
	saved, due := c^, cpu.next_event
	cpu.next_event = io.EVENT_OFF
	defer {
		c^ = saved
		cpu.next_event = due
	}
	c.r[29] -= FRAME
	return test(obj, c.r[29] + FRAME_CELL)
}

@(private = "file")
world_test :: proc(obj, out: u32) -> Interaction {
	c := &cpu.state
	c.r[4], c.r[5], c.r[6], c.r[7] = obj + OBJ_POS, cpu.lbu(obj + OBJ_DIRECTION), 0, out
	game_call(WAY_IN, WAY_IN_RET)
	return c.r[2] != 0 ? .Enter : .None
}

// STAND_CONFIRM's tests.
@(private = "file")
field_test :: proc(obj, cell: u32) -> Interaction {
	c := &cpu.state
	interact.person = NPC_COUNT
	for turn in u32(0) ..< TURNS {
		direction := (cpu.lbu(obj + OBJ_DIRECTION) + cpu.lbu(CONFIRM_TURNS + turn)) & 7
		c.r[4], c.r[5], c.r[6], c.r[7] = obj + OBJ_POS, cell, direction, 1
		game_call(NEXT_POS, NEXT_POS_RET)
		c.r[4], c.r[5], c.r[6] = cell, obj, direction
		game_call(NPC_AT, NPC_AT_RET)
		if slot := c.r[2]; slot < NPC_COUNT {
			interact.person = slot
			return cpu.lbu(NPCS + slot * NPC_SIZE + NPC_TYPE) == NPC_THING ? .Check : .Talk
		}
		c.r[4], c.r[5] = cell, direction
		game_call(EXAMINE_AT, EXAMINE_AT_RET)
		if c.r[2] != 0 {
			return .Check
		}
	}
	// The leader's own tile: its cell x and z, and the layer.
	pos := obj + OBJ_POS
	c.r[4], c.r[5], c.r[6] = cpu.lbu(pos + 2), cpu.lbu(pos + 10), cpu.lbu(pos + 12)
	game_call(ATTR_LOOKUP, ATTR_RET)
	switch c.r[2] & 0xf0 {
	case 0x70, 0xe0, 0xb0:
		return .Act
	}
	for m in SCRIPTED_MAPS {
		if cpu.lhu(MAP_ID) == m {
			return .Act
		}
	}
	return .None
}
