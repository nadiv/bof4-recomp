// The Android app's launcher icon, drawn from the player's disc, so the
// repository holds none of the game's art (as with the touch buttons' pictures,
// port/src/qol/touch_icons.odin).
//
// The title logo is in SYSTEM/DEMO2.EMI: 8-bit texture pages laid out as the
// disc loads them into VRAM (blocks of 64 bytes by 32 rows, four across), each
// followed by its table of 256 colours. The title screen draws the logo from
// the page at VRAM x 768 (entry 2, colours in entry 3) in three draws, found
// with BOF4_TRACE=gpu on a title frame:
//
//   the page's top 256 x 145 at screen x 286,   y 96 (the logo's right half)
//   piece u 120, v 145, 68 x 96  at screen x 542, y 96
//   piece u 188, v 145, 68 x 49  at screen x 542, y 192
//
// The "IV" is the right edge of the first and the other two, which end the
// logo at x 610. Only its gold letters are kept: the brown outline is a rough
// texture that runs into the letter beside them, and the logo is small (the
// letters are 94 x 111 pixels), so what is kept is how much gold each pixel
// has, scaled by a Lanczos filter and sharpened at the edge, and the letters
// are painted in one gold with the outline drawn again at the icon's size.
//
// The result is the foreground of an adaptive icon (android/app/src/main/res
// has its background), at each density, in <res dir>/drawable-<density>/.
package tools

import "core:math"

import "ps:core"

APP_ICON_USAGE :: "Usage: bof4tools app-icon <disc dir> <res dir>"

@(private = "file")
EMI_FILE :: "BIN/SYSTEM/DEMO2.EMI"
// The entries of that file: the logo's right page, then its colours.
@(private = "file")
PAGE_ENTRY :: 2
@(private = "file")
CLUT_ENTRY :: 3
@(private = "file")
PAGE_SIZE :: 256 * 256
@(private = "file")
BLOCK_W :: 64
@(private = "file")
BLOCK_H :: 32
@(private = "file")
BLOCKS_ACROSS :: 4

// The "IV" in logo coordinates (the logo's top left is screen x 0, y 96): the
// columns of the first draw it takes from, where the other two start, and
// the rows.
@(private = "file")
IV_FROM_X :: 506
@(private = "file")
IV_TO_X :: 610
@(private = "file")
LOGO_H :: 145
@(private = "file")
PAGE_AT_X :: 286
@(private = "file")
PIECE_AT_X :: 542
@(private = "file")
PIECE_SPLIT_Y :: 96

// What is a letter's gold: its pixels are about 206, 165, 57, and green well
// over blue tells them from the brown outline, the "TM"'s ink and the red
// letters beside. The pixels the logo has of it (a different disc has another
// number) are counted; the ones next to them are part gold, by the same
// measure, where the picture is softened between gold and brown.
@(private = "file")
GOLD_MIN_RED :: 150
@(private = "file")
GOLD_MIN_GREEN :: 110
@(private = "file")
GOLD_MIN_GREEN_OVER_BLUE :: 55
@(private = "file")
GOLD_COUNT :: 4838
// Green over blue: none (all brown) below the first, all gold from the second.
@(private = "file")
GOLD_FROM :: 20
@(private = "file")
GOLD_TO :: 100
// The letters' colour at their top and at their bottom.
@(private = "file")
GOLD_TOP :: [3]f32{224, 184, 72}
@(private = "file")
GOLD_BOTTOM :: [3]f32{192, 146, 46}

// The adaptive icon's layer is 108 dp and a launcher shows a circle of 72 dp
// of it at most; the letters, outline included, stay within that.
@(private = "file")
LETTERS_H :: 176.0 / 432.0 // of the layer
@(private = "file")
OUTLINE :: [3]f32{62, 22, 12}

@(private = "file")
Density :: struct {
	dir: string,
	px:  int, // the layer's size: 108 dp
}

@(private = "file")
DENSITIES := [?]Density {
	{"drawable-mdpi", 108},
	{"drawable-hdpi", 162},
	{"drawable-xhdpi", 216},
	{"drawable-xxhdpi", 324},
	{"drawable-xxxhdpi", 432},
}

app_icon_main :: proc(args: []string) {
	usage(args, APP_ICON_USAGE, 2)
	emi := read_file(join(args[0], EMI_FILE))
	if len(emi) < 0x800 || string(emi[8:][:8]) != "MATH_TBL" {
		fail("%s is not an EMI file", join(args[0], EMI_FILE))
	}
	entries := emi_entries(emi)
	if len(entries) <= CLUT_ENTRY || len(entries[PAGE_ENTRY].data) != PAGE_SIZE || len(entries[CLUT_ENTRY].data) != 512 {
		fail("%s: not the US release's title logo", EMI_FILE)
	}
	glyph, w, h := logo_iv(entries[PAGE_ENTRY].data, entries[CLUT_ENTRY].data)
	for d in DENSITIES {
		path := join(args[1], d.dir, "ic_launcher_foreground.png")
		make_dirs(join(args[1], d.dir))
		layer := icon_layer(glyph, w, h, d.px)
		if !core.png_write(path, layer, d.px, d.px, 4) {
			fail("%s: cannot write", path)
		}
	}
	print("%d icons written to %s", len(DENSITIES), args[1])
}

// The texel at (u, v) of the page, through its colours.
@(private = "file")
page_colour :: proc(page, clut: []u8, u, v: int) -> [3]u8 {
	block := (v / BLOCK_H) * BLOCKS_ACROSS + u / BLOCK_W
	index := int(page[block * BLOCK_W * BLOCK_H + (v % BLOCK_H) * BLOCK_W + u % BLOCK_W])
	c := u16le(clut, 2 * index)
	// 5 bits a channel, to 8 the way the console's output does.
	expand :: proc(c: u16) -> u8 {
		return u8(c << 3 | c >> 2)
	}
	return {expand(c & 31), expand(c >> 5 & 31), expand(c >> 10 & 31)}
}

// How much gold each pixel of the "IV" has, 0 to 1, cropped to the letters.
@(private = "file")
logo_iv :: proc(page, clut: []u8) -> (cover: []f32, w, h: int) {
	full_w := IV_TO_X - IV_FROM_X
	green_over_blue := make([]int, full_w * LOGO_H)
	gold := make([]bool, full_w * LOGO_H)
	count := 0
	for y in 0 ..< LOGO_H {
		for x in 0 ..< full_w {
			sx := IV_FROM_X + x
			c: [3]u8
			if sx < PIECE_AT_X {
				c = page_colour(page, clut, sx - PAGE_AT_X, y)
			} else if y < PIECE_SPLIT_Y {
				c = page_colour(page, clut, 120 + sx - PIECE_AT_X, 145 + y)
			} else {
				c = page_colour(page, clut, 188 + sx - PIECE_AT_X, 145 + y - PIECE_SPLIT_Y)
			}
			r, g, b := int(c.r), int(c.g), int(c.b)
			green_over_blue[y * full_w + x] = g - b
			if r > GOLD_MIN_RED && g > GOLD_MIN_GREEN && g - b > GOLD_MIN_GREEN_OVER_BLUE {
				gold[y * full_w + x] = true
				count += 1
			}
		}
	}
	if count != GOLD_COUNT {
		fail("%s: the logo's letters are not as the US release's (%d gold pixels, not %d)", EMI_FILE, count, GOLD_COUNT)
	}
	whole := make([]f32, full_w * LOGO_H)
	x0, y0, x1, y1 := full_w, LOGO_H, 0, 0
	for y in 0 ..< LOGO_H {
		for x in 0 ..< full_w {
			near := false
			for dy in max(y - 1, 0) ..= min(y + 1, LOGO_H - 1) {
				for dx in max(x - 1, 0) ..= min(x + 1, full_w - 1) {
					near ||= gold[dy * full_w + dx]
				}
			}
			if !near {
				continue
			}
			a := clamp(f32(green_over_blue[y * full_w + x] - GOLD_FROM) / f32(GOLD_TO - GOLD_FROM), 0, 1)
			if a > 0 {
				whole[y * full_w + x] = a
				x0, y0, x1, y1 = min(x0, x), min(y0, y), max(x1, x + 1), max(y1, y + 1)
			}
		}
	}
	w, h = x1 - x0, y1 - y0
	cover = make([]f32, w * h)
	for y in 0 ..< h {
		copy(cover[y * w:][:w], whole[(y + y0) * full_w + x0:][:w])
	}
	return
}

// The adaptive icon's foreground, px x px as RGBA bytes: the letters in the
// middle, outlined.
@(private = "file")
icon_layer :: proc(glyph: []f32, w, h, px: int) -> []u8 {
	gh := int(math.round(f32(px) * LETTERS_H))
	gw := int(math.round(f32(w) * f32(gh) / f32(h)))
	big := resample(glyph, w, h, gw, gh)
	ox, oy := (px - gw) / 2, (px - gh) / 2

	// The letters' coverage on the layer, with the filter's ringing clamped
	// and its softness pulled in to a pixel or two (smoothstep), and their
	// colour, lighter at the top.
	cover := make([]f32, px * px)
	colour := make([][3]f32, px * px)
	for y in 0 ..< gh {
		shade := GOLD_TOP + (GOLD_BOTTOM - GOLD_TOP) * (f32(y) / f32(gh - 1))
		for x in 0 ..< gw {
			t := clamp((big[y * gw + x] - 0.3) / 0.4, 0, 1)
			i := (y + oy) * px + x + ox
			cover[i] = t * t * (3 - 2 * t)
			colour[i] = shade
		}
	}

	// The outline: the coverage grown by a disc, a pixel for every 60 of the layer.
	r := max(2, int(math.round(f32(px) / 60)))
	grown := make([]f32, px * px)
	for y in max(oy - r, 0) ..< min(oy + gh + r, px) {
		for x in max(ox - r, 0) ..< min(ox + gw + r, px) {
			best: f32
			for dy in -r ..= r {
				for dx in -r ..= r {
					if dx * dx + dy * dy > r * r + r {
						continue
					}
					yy, xx := y + dy, x + dx
					if yy >= 0 && yy < px && xx >= 0 && xx < px {
						best = max(best, cover[yy * px + xx])
					}
				}
			}
			grown[y * px + x] = best
		}
	}

	out := make([]u8, px * px * 4)
	for i in 0 ..< px * px {
		m, d := cover[i], grown[i]
		// The letters over the outline, over nothing.
		a := m + d * (1 - m)
		if a <= 0 {
			continue
		}
		c := (colour[i] * m + OUTLINE * d * (1 - m)) / a
		out[4 * i + 0] = u8(clamp(c.r + 0.5, 0, 255))
		out[4 * i + 1] = u8(clamp(c.g + 0.5, 0, 255))
		out[4 * i + 2] = u8(clamp(c.b + 0.5, 0, 255))
		out[4 * i + 3] = u8(clamp(a * 255 + 0.5, 0, 255))
	}
	return out
}

@(private = "file")
lanczos3 :: proc(x: f32) -> f32 {
	if x == 0 {
		return 1
	}
	if abs(x) >= 3 {
		return 0
	}
	px := math.PI * x
	return 3 * math.sin(px) * math.sin(px / 3) / (px * px)
}

// A Lanczos-3 resize, one axis and then the other.
@(private = "file")
resample :: proc(src: []f32, sw, sh, dw, dh: int) -> []f32 {
	mid := make([]f32, dw * sh)
	for x in 0 ..< dw {
		first, weights := taps(x, sw, dw)
		for y in 0 ..< sh {
			acc: f32
			for wt, k in weights {
				acc += src[y * sw + clamp(first + k, 0, sw - 1)] * wt
			}
			mid[y * dw + x] = acc
		}
	}
	out := make([]f32, dw * dh)
	for y in 0 ..< dh {
		first, weights := taps(y, sh, dh)
		for x in 0 ..< dw {
			acc: f32
			for wt, k in weights {
				acc += mid[clamp(first + k, 0, sh - 1) * dw + x] * wt
			}
			out[y * dw + x] = acc
		}
	}
	return out
}

// The source positions and weights that make output position `at` of an axis
// resized from `from` to `to`: the filter widens when shrinking.
@(private = "file")
taps :: proc(at, from, to: int) -> (first: int, weights: []f32) {
	scale := f32(from) / f32(to)
	width := max(scale, 1)
	centre := (f32(at) + 0.5) * scale - 0.5
	first = int(math.floor(centre - 3 * width))
	last := int(math.ceil(centre + 3 * width))
	weights = make([]f32, last - first + 1, context.temp_allocator)
	sum: f32
	for &wt, k in weights {
		wt = lanczos3((f32(first + k) - centre) / width)
		sum += wt
	}
	for &wt in weights {
		wt /= sum
	}
	return
}
