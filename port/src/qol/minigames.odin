// Which minigame is being played, for the touch controls (touch_ui.odin). Each
// one has code of its own in an overlay, so the function that runs it is
// hooked: its buttons show while the game calls it (in a state that reads
// them), and not merely while the map is loaded, where a minigame's boxes and
// scenes take a tap instead.
package qol

import "core:fmt"

import cpu "ps:psx/cpu"

import "ps:core"

@(private)
Minigame_Play :: enum u8 {
	None,
	Crane,   // AREAE032, map 0820
	Sailing, // AREAE033, map 0821
	Ride,    // AREAE035, map 0823: the sandflier over the desert
	Race,    // AREAE036, map 0824
	Gondola, // AREAD052, map 0434
	Trap,    // AREAM001, map 1001: a foot caught
	Chase,   // AREAD012, map 040c
	Blocks,  // AREAD039, map 0427: pushing and pulling cubes
	Kecak,   // the faerie village's games house
}

@(private = "file")
MAP_SLOT :: 0x801f0800
@(private = "file")
CAMP_SLOT :: 0x801aa000

// The cubes are in this section of their map (u32: map, section).
@(private = "file")
BLOCKS_WHERE :: 0x8011c944
@(private = "file")
BLOCKS_ROOM :: 0x0001_0427

// The states that read the pad: the gondola's scene (u8) while it moves, and
// the trapped foot's object (u8 +6) while it is shaken.
@(private = "file")
GONDOLA_STATE :: 0x8011b7b3
@(private = "file")
GONDOLA_MOVING :: 15
@(private = "file")
TRAP_SHAKING :: 4

// Fishing (overlay 24): whether the water ahead of the leader takes a cast.
// The help box of a walked spot asks every frame, to light its Cast. The code
// stays in its slot after the spot is left, so that call is also what says a
// spot is being walked.
@(private = "file")
FISHING_ID :: 24
@(private = "file")
CAN_CAST :: 0x801b9cdc // a0 = the leader's position, a1 = facing; v0 1 when it does
@(private = "file")
CAN_CAST_BOX_RET :: 0x801b32c4 // the help box's call; others are for aiming

// Vblanks a call stands for: the games tick every second or third one.
@(private = "file")
PLAY_LAPSE :: 8

@(private = "file")
play: struct {
	original: [Minigame_Play]cpu.Func_Proc,
	latest:   Minigame_Play,
	at:       u64,
}

@(private = "file")
spot: struct {
	can_cast: cpu.Func_Proc,
	// The vblank and the map the help box was last drawn on.
	at:       u64,
	map_id:   u32,
	castable: bool,
}

@(private = "file")
can_cast :: proc() {
	box := cpu.state.r[31] == CAN_CAST_BOX_RET
	spot.can_cast()
	if box {
		spot.at, spot.map_id = cpu.vblanks(), cpu.lhu(MAP_ID)
		spot.castable = cpu.state.r[2] & 0xff != 0
	}
}

// A fishing spot is being walked.
@(private)
fishing_walking :: proc() -> bool {
	return spot.at != 0 && cpu.vblanks() - spot.at <= PLAY_LAPSE
}

// A walked spot, and the water ahead takes a cast.
@(private)
fishing_castable :: proc() -> bool {
	return fishing_walking() && spot.castable
}

// The map is the spot last walked: its menu and the rod being out are its.
@(private)
fishing_here :: proc() -> bool {
	return spot.at != 0 && spot.map_id == cpu.lhu(MAP_ID) && fishing_resident()
}

@(private = "file")
ran :: proc(game: Minigame_Play, reading := true) {
	if reading {
		now := cpu.vblanks()
		if .Game in core.trace.active && (play.latest != game || now - play.at > PLAY_LAPSE) {
			core.tracef(.Game, "minigame: %v", game)
		}
		play.latest, play.at = game, now
	}
	play.original[game]()
}

@(private)
minigames_init :: proc() -> bool {
	games := [?]struct {
		game:           Minigame_Play,
		slot, id, addr: u32,
		hook:           cpu.Func_Proc,
	} {
		{.Crane, MAP_SLOT, 581, 0x801f19f8, proc() {ran(.Crane)}}, // the arm
		{.Sailing, MAP_SLOT, 582, 0x801f3b50, proc() {ran(.Sailing)}}, // keeps the pad's words
		{.Ride, MAP_SLOT, 584, 0x801f369c, proc() {ran(.Ride)}},
		{.Race, MAP_SLOT, 585, 0x801f2080, proc() {ran(.Race)}},
		{.Gondola, MAP_SLOT, 307, 0x801f1b20, proc() {ran(.Gondola, cpu.lbu(GONDOLA_STATE) == GONDOLA_MOVING)}},
		{.Trap, MAP_SLOT, 493, 0x801f2018, proc() {ran(.Trap, cpu.lbu(cpu.state.r[4] + 6) == TRAP_SHAKING)}},
		{.Chase, MAP_SLOT, 267, 0x801f1ecc, proc() {ran(.Chase)}}, // the runners' step
		{.Blocks, MAP_SLOT, 294, 0x801f17ec, proc() {ran(.Blocks, cpu.lw(BLOCKS_WHERE) == BLOCKS_ROOM)}},
		{.Kecak, CAMP_SLOT, 37, 0x801ad800, proc() {ran(.Kecak)}},
	}
	for g in games {
		original, ok := cpu.hook_overlay(g.addr, g.slot, g.id, g.hook)
		if !ok {
			fmt.eprintf("qol: minigame function %08x not found\n", g.addr)
			return false
		}
		play.original[g.game] = original
	}
	original, ok := cpu.hook_overlay(CAN_CAST, CAMP_SLOT, FISHING_ID, can_cast)
	if !ok {
		fmt.eprintf("qol: fishing function %08x not found\n", CAN_CAST)
		return false
	}
	spot.can_cast = original
	return true
}

// The minigame whose controls are being read.
@(private)
minigame_playing :: proc() -> Minigame_Play {
	if play.latest == .None || cpu.vblanks() - play.at > PLAY_LAPSE {
		return .None
	}
	return play.latest
}
