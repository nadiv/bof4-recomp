// The pictures the touch screen's buttons show (touch_ui.odin): the camp
// menu's command icons, read from the player's disc (SYSTEM/CAMP.EMI) when the
// controls first show, so the repository holds none of the game's art.
//
// CAMP.EMI starts with its entry table; entry 3 is a 4-bit texture page laid
// out as the disc loads it into VRAM, in blocks of 32 halfwords by 32 rows,
// two across, and entry 4 a row of colour tables. The icons are 12 x 12, side
// by side from u 48, v 128, with the table at colour 144.
package qol

import "core:fmt"

import disc "ps:core/disc"
import host "ps:psx/host"
import spu "ps:psx/spu"

// The icons in the page's order, and as the buttons' picture numbers.
@(private)
Touch_Pic :: enum u8 {
	None,
	Item,
	Special,
	Equip,
	Status,
	Change,
	Setting,
	Save,
}

@(private = "file")
SHEET_FILE :: "BIN/SYSTEM/CAMP.EMI"
// The entry table's mark, after its two counts.
@(private = "file")
EMI_MARK :: "MATH_TBL"
@(private = "file")
EMI_MARK_AT :: 8
@(private = "file")
PAGE_AT :: 0x16000
@(private = "file")
CLUT_AT :: 0x1e000 + 144 * 2
@(private = "file")
BLOCK :: 2048 // a block's bytes: 32 rows of 32 halfwords
@(private = "file")
ICON :: 12
@(private = "file")
ICON_U :: 48
@(private = "file")
ICON_V :: 128

@(private)
touch_icons_load :: proc() {
	data, ok := disc.read_file(spu.disc_image(), SHEET_FILE, context.temp_allocator)
	if !ok || len(data) < CLUT_AT + 32 || string(data[EMI_MARK_AT:][:len(EMI_MARK)]) != EMI_MARK {
		fmt.eprintfln("qol: no button icons in %s; the buttons show words", SHEET_FILE)
		return
	}
	colours: [16]u32
	for &c, i in colours {
		v := u32(data[CLUT_AT + 2 * i]) | u32(data[CLUT_AT + 2 * i + 1]) << 8
		if v == 0 {
			continue // clear
		}
		widen :: proc(x: u32) -> u32 {return x << 3 | x >> 2}
		c = 0xff000000 | widen(v & 31) << 16 | widen(v >> 5 & 31) << 8 | widen(v >> 10 & 31)
	}
	pixels: [ICON * ICON]u32
	for pic in Touch_Pic.Item ..= Touch_Pic.Save {
		left := ICON_U + (int(pic) - 1) * ICON
		for y in 0 ..< ICON {
			for x in 0 ..< ICON {
				u, v := left + x, ICON_V + y
				halfword := u / 4
				block := v / 32 * 2 + halfword / 32
				at := PAGE_AT + block * BLOCK + v % 32 * 64 + halfword % 32 * 2 + u % 4 / 2
				pair := data[at]
				pixels[y * ICON + x] = colours[u & 1 != 0 ? pair >> 4 : pair & 15]
			}
		}
		host.touch_icon_set(u8(pic), ICON, ICON, pixels[:])
	}
}
