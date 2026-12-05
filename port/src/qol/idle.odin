// The game's wait for a vblank, run without its idle turns.
//
// PsyQ's VSync spins in VSYNC_OBJ_178 until the vblank count reaches the
// wanted one, counting down a timeout. Recompiled, every turn is emulated,
// though nothing the loop reads changes before the next event: a good part of
// a frame's work on a phone's core. This replacement runs the same function,
// with the turns that cannot see a change added up at once, so the clock, the
// events and what is left in memory and registers come out as before.
package qol

import "core:fmt"

import "ps:core"
import cpu "ps:psx/cpu"
import io "ps:psx/io"

@(private = "file")
VSYNC_WAIT :: 0x8016192c // VSYNC_OBJ_178(count a0, timeout a1)
@(private = "file")
VBLANK_COUNT :: 0x80176514 // u32
// Cycles of a turn: the countdown's block and the count's check.
@(private = "file")
COUNTDOWN_CYCLES :: 16
@(private = "file")
CHECK_CYCLES :: 12

@(private = "file")
idle: struct {
	vsync_wait: cpu.Func_Proc,
}

@(private)
idle_init :: proc() -> bool {
	original, ok := cpu.hook(VSYNC_WAIT, vsync_wait)
	if !ok {
		fmt.eprintf("qol: vsync wait %08x not found\n", VSYNC_WAIT)
		return false
	}
	idle.vsync_wait = original
	return true
}

@(private = "file")
vsync_wait :: proc() {
	// A trace of blocks or stores shows every turn.
	if .Block in core.trace.active || core.trace.watching {
		idle.vsync_wait()
		return
	}
	c := &cpu.state
	if c.cycles >= cpu.next_event {io.run_events()}
	c.r[29] -= 0x20
	c.r[5] <<= 15
	left := c.r[29] + 0x10
	cpu.sw(left, c.r[5], 6)
	c.r[2] = u32(i32(cpu.lw(VBLANK_COUNT, 10)) < i32(c.r[4]) ? 1 : 0)
	waiting := c.r[2] != 0
	cpu.sw(c.r[29] + 0x18, c.r[31], 18)
	c.cycles += 18
	if waiting {
		c.r[3] = 0xffffffff
		c.cycles += 2
		for {
			if i32(cpu.lw(VBLANK_COUNT)) < i32(c.r[4]) {
				vsync_wait_skip(left)
			}
			c.r[2] = cpu.lw(left, 2) - 1
			cpu.sw(left, c.r[2], 8)
			c.cycles += COUNTDOWN_CYCLES
			if c.r[2] == c.r[3] {
				vsync_timeout()
				break
			}
			c.r[2] = u32(i32(cpu.lw(VBLANK_COUNT, 4)) < i32(c.r[4]) ? 1 : 0)
			c.cycles += CHECK_CYCLES
			if c.r[2] == 0 {
				break
			}
			if c.cycles >= cpu.next_event {io.run_events()}
		}
	}
	c.r[31] = cpu.lw(c.r[29] + 0x18, 2)
	c.r[29] += 0x20
	c.cycles += 8
}

// Add up the turns, from the top of one, that neither reach the next event
// nor end the countdown at `left`: the turn that does either runs as usual.
@(private = "file")
vsync_wait_skip :: proc(left: u32) {
	TURN :: COUNTDOWN_CYCLES + CHECK_CYCLES
	c := &cpu.state
	if cpu.next_event <= c.cycles {
		return
	}
	count := cpu.lw(left)
	turns := min((cpu.next_event - c.cycles - 1) / TURN, u64(count))
	cpu.sw(left, count - u32(turns))
	c.cycles += turns * TURN
}

// The loop's end when the vblank never came: it complains and restarts the
// interrupt's counters.
@(private = "file")
vsync_timeout :: proc() {
	c := &cpu.state
	c.r[4] = 0x80138d78
	c.r[31] = 0x80161980
	c.cycles += 6
	cpu.call(0x8016f2fc)
	c.r[31] = 0x80161988
	c.r[4] = 0
	c.cycles += 4
	cpu.call(0x8016f544)
	c.r[4] = 3
	c.r[31] = 0x80161994
	c.r[5] = 0
	c.cycles += 6
	cpu.call(0x8016f554)
	c.cycles += 4
}
