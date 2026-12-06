// Screen-sized round shapes the game draws for a 4:3 picture, grown for a
// widescreen one. Both are rings of flat or shaded quads about the screen's
// centre, none of them spanning the picture on its own, so the wide renderer
// leaves them where they are.
//
// The circle wipe, the game mode overlay's task that closes on and opens from
// the centre as the party leaves a map for the world map, draws 32 segments
// out to 212 from the centre: past a 4:3 picture's corners, 200 away. A wide
// picture's corners lie further out, so the map would show there through the
// whole wipe. IRIS_POINT places every corner of the ring: its radius grows by
// the ratio of the corners' distances, so the wipe stays a circle, covers the
// picture and runs in as many frames.
//
// The world map's shade darkens its edges with ellipses, clear within 120x90
// and black past 240x120, out to 280x180. WORLD_SHADE draws it each frame;
// its quads stretch sideways with the picture, which so darkens at its own
// edges as the 4:3 one does.
package qol

import "core:math"
import cpu "ps:psx/cpu"

// a0, a1 = the centre, a2, a3 = ^s16 x, y out, [sp+16] = radius, [sp+20] =
// angle: the point of a circle. Only the circle wipe calls it.
@(private = "file")
IRIS_POINT :: 0x80190a18
@(private = "file")
RADIUS_ARG :: 16

@(private = "file")
WORLD_SHADE :: 0x801f3cb8 // the world map overlay: commits the shade's prims

// A shaded quad's GP0 code, less the blend bits, and its corners' x.
@(private = "file")
CODE_SHADED_QUAD :: 0x38
@(private = "file")
SHADED_X := [4]u32{8, 16, 24, 32}
// Offsets in a primitive: its length in words past the tag, and its code.
@(private = "file")
PRIM_WORDS :: 3
@(private = "file")
PRIM_CODE :: 7

// The 4:3 picture's half width and height, its centre to a corner.
@(private = "file")
HALF_W :: 160
@(private = "file")
HALF_H :: 120

@(private = "file")
wide_shapes: struct {
	iris_point, world_shade: cpu.Func_Proc,
}

@(private)
wide_shapes_init :: proc() -> bool {
	wide_shapes.iris_point = hook_game_mode(IRIS_POINT, iris_point) or_return
	wide_shapes.world_shade = cpu.hook_overlay(WORLD_SHADE, SLOT_WORLD, WORLD_ID, world_shade) or_return
	return true
}

@(private = "file")
iris_point :: proc() {
	if cpu.host_wide != 0 {
		at := cpu.state.r[29] + RADIUS_ARG
		radius := f32(i16(cpu.lhu(at)))
		grow := math.hypot(f32(HALF_W + cpu.host_wide), HALF_H) / math.hypot(f32(HALF_W), HALF_H)
		cpu.sw(at, u32(i32(math.round(radius * grow))))
	}
	wide_shapes.iris_point()
}

@(private = "file")
world_shade :: proc() {
	from := cpu.lw(SPRITE_PACKETS)
	wide_shapes.world_shade()
	if cpu.host_wide == 0 {
		return
	}
	margin := i32(cpu.host_wide)
	// The prims it committed lie one after another in the frame's pool.
	for at := from; at < cpu.lw(SPRITE_PACKETS); at += 4 * (cpu.lbu(at + PRIM_WORDS) + 1) {
		if cpu.lbu(at + PRIM_CODE) & 0xfc != CODE_SHADED_QUAD {
			continue
		}
		for off in SHADED_X {
			x := i32(i16(cpu.lhu(at + off)))
			cpu.sh(at + off, u32(HALF_W + (x - HALF_W) * (HALF_W + margin) / HALF_W))
		}
	}
}
