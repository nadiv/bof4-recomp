// The burst of the dragon's summon, in the forest Fou-Lu first walks (map
// 041a), carried out to the corners of a wide picture. The area's code builds
// it as a spiral mesh about the console's centre: 8 rings of 32 textured quads
// (semi-transparent), each ring turned one step of the 4096-step circle's 128
// from its inner edge to its outer. The ring edges lie at 200 / (9 - k)
// columns, so the last is at 200, the corner of the 4:3 picture, and the
// formula has no ring after it. A wide picture showed the burst as an oval cut
// off at that circle, with the sky around it.
//
// After the game's rings, a wide picture gets one more of 32 quads: the last
// ring's outer edge is its inner, its outer edge lies out where the picture's
// corners are, with the same turn, and it reads the last ring's texture cells
// from the far row back, so the texture is continuous at the join. The 4:3
// picture is the console's: nothing is added without a wide one.
package qol

import "core:fmt"
import "core:math"

import cpu "ps:psx/cpu"

// The routine, in map 041a's area code (AREAD026).
@(private = "file")
BURST_DRAW :: 0x801f2e14
@(private = "file")
BURST_SLOT :: 0x801f0800
@(private = "file")
BURST_OVERLAY :: 0x119
// The prim layer it draws in, and a textured quad's bytes.
@(private = "file")
BURST_LAYER :: 2
@(private = "file")
BURST_QUAD :: 0x28
// Quads to a ring, and how far its edge turns in a quad, of 4096 to the circle.
@(private = "file")
BURST_STEPS :: 32
@(private = "file")
BURST_TURN :: 128
// The last ring's outer radius and its inner, and the centre.
@(private = "file")
BURST_LAST :: 200
@(private = "file")
BURST_INNER :: 100
@(private = "file")
BURST_X :: 0xa0
@(private = "file")
BURST_Y :: 0x78
// The angles' steps the last ring and the new one use, 7 + k to 10 + k for the
// quad k: a table is indexed by the step.
@(private = "file")
BURST_ANGLES :: 10 + BURST_STEPS
// The game's own trigonometry, x's factor and y's, of an angle of 4096 to the
// circle, 4096 for 1.
@(private = "file")
BURST_COS :: 0x80168c54
@(private = "file")
BURST_SIN :: 0x80168b84
// A quad's corners' x (y follows), and u of each (v follows), from its start.
@(private = "file")
BURST_CORNER := [4]u32{0x8, 0x10, 0x18, 0x20}
@(private = "file")
BURST_UV := [4]u32{0xc, 0x14, 0x1c, 0x24}
// GP0's textured quad, less the blend bit, and its code's offset.
@(private = "file")
BURST_CODE :: 0x2e
@(private = "file")
BURST_CODE_AT :: 7

@(private = "file")
wide_burst: struct {
	draw: cpu.Func_Proc,
}

@(private)
wide_burst_init :: proc() -> bool {
	ok: bool
	wide_burst.draw, ok = cpu.hook_overlay(BURST_DRAW, BURST_SLOT, BURST_OVERLAY, burst_draw)
	if !ok {
		fmt.eprintf("qol: wide burst function not found\n")
	}
	return ok
}

@(private = "file")
burst_draw :: proc() {
	wide_burst.draw()
	if cpu.host_wide != 0 {
		burst_extend(i32(cpu.host_wide))
	}
}

// The point at `radius` columns from the centre, at the angle of step n.
@(private = "file")
burst_at :: proc(cos, sin: [BURST_ANGLES]i32, radius: i32, n: int) -> (x, y: i32) {
	return (radius * cos[n]) >> 12 + BURST_X, (radius * sin[n]) >> 12 + BURST_Y
}

@(private = "file")
burst_extend :: proc(margin: i32) {
	end := cpu.lw(SPRITE_PACKETS)
	first := end - BURST_STEPS * BURST_QUAD
	cos, sin: [BURST_ANGLES]i32
	for n in 7 ..< BURST_ANGLES {
		cos[n] = i32(game_routine(BURST_COS, {u32(n * BURST_TURN), 0, 0, 0, 0}))
		sin[n] = i32(game_routine(BURST_SIN, {u32(n * BURST_TURN), 0, 0, 0, 0}))
	}
	// The game's last ring: quads of this shape, or the routine ran another
	// way (a full pool dropped some) and nothing is added.
	for k in 0 ..< BURST_STEPS {
		q := first + u32(k) * BURST_QUAD
		if cpu.lbu(q + BURST_CODE_AT) != BURST_CODE {
			return
		}
		steps := [4]int{7 + k, 8 + k, 8 + k, 9 + k}
		for n, i in steps {
			radius: i32 = i < 2 ? BURST_INNER : BURST_LAST
			x, y := burst_at(cos, sin, radius, n)
			at := q + BURST_CORNER[i]
			if i32(i16(cpu.lhu(at))) != x || i32(i16(cpu.lhu(at + 2))) != y {
				return
			}
		}
	}
	// The corners of the wide picture from the centre, and the ring that
	// reaches them: a quad's edge is a chord, which lies inside the circle by
	// the cosine of half a step.
	dx, dy := f64(160 + margin), f64(120)
	reach := i32(math.sqrt(dx * dx + dy * dy) / math.cos(f64(BURST_TURN) * math.PI / 4096) + 4)
	for k in 0 ..< BURST_STEPS {
		q := first + u32(k) * BURST_QUAD
		at := cpu.lw(SPRITE_PACKETS)
		for i in u32(0) ..< BURST_QUAD / 4 {
			cpu.sw(at + i * 4, cpu.lw(q + i * 4))
		}
		// The inner edge is the last ring's outer, and reads its far row.
		cpu.sw(at + BURST_CORNER[0], cpu.lw(q + BURST_CORNER[2]))
		cpu.sw(at + BURST_CORNER[1], cpu.lw(q + BURST_CORNER[3]))
		cpu.sh(at + BURST_UV[0], cpu.lhu(q + BURST_UV[2]))
		cpu.sh(at + BURST_UV[1], cpu.lhu(q + BURST_UV[3]))
		cpu.sh(at + BURST_UV[2], cpu.lhu(q + BURST_UV[0]))
		cpu.sh(at + BURST_UV[3], cpu.lhu(q + BURST_UV[1]))
		for i in 2 ..< 4 {
			x, y := burst_at(cos, sin, reach, 7 + i + k)
			cpu.sh(at + BURST_CORNER[i], u32(x))
			cpu.sh(at + BURST_CORNER[i] + 2, u32(y))
		}
		game_routine(PRIM_COMMIT, {BURST_LAYER, BURST_QUAD, 0, 0, 0})
		if cpu.lw(SPRITE_PACKETS) == at {
			return // pool full: the game dropped the piece
		}
	}
}
