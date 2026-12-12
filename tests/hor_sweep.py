#!/usr/bin/env python3
"""Hor+ sweep: every map section at 4:3, 16:9 and 21:9, from one save.

    python3 tests/hor_sweep.py run   BIN OUT [-jN] [--only MAP[.SEC] ...] [--cards DIR] [--slot N.M]
    python3 tests/hor_sweep.py table OUT TABLE

`run` reads overlays/map_spots.tsv (`bof4tools map-spots`: one arrival tile per
section). For each section it runs the port headless three times from copies of
the same cards, once per width (BOF4_WIDE columns per side: 0 with widescreen
off is the 4:3 control, 52 is 16:9, 120 is 21:9), has the autoplay `request`
the section, and dumps frames. It keeps the most informative frame of the 4:3
run, the frames at the same present from the wide runs, and scores the margins:

  fill     share of the margin that is not black (luminance 12 or more)
  edge     brightness of the 6 picture columns at the 4:3 edge against the 6
           margin columns beside them: bright content that stops dead at the
           edge into black is a scene clipped there
  mirror   how closely the margin is the picture's edge reflected (a mirrored
           ornament, not more scene)

OUT/results.tsv has one row per section with those numbers and the class per
side (ok, void, clipped, mirror, flat), and OUT/frames/ the pictures (PNG with
Pillow, else PPM). The sweep never writes a card: autosave is off and the cards
are copies. A section that needs story state may crash or never give control
back; the exit codes are in results.tsv (0 ran, 3 autoplay timed out, 1 crashed).

`table` folds results.tsv and tests/hor_review.tsv (what was seen by eye) into
the one-row-per-section table kept in docs/hor-plus-sweep.tsv.
"""
import argparse
import csv
import glob
import os
import shutil
import subprocess
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import numpy as np

try:
    from PIL import Image
except ImportError:
    Image = None

TESTS = Path(__file__).resolve().parent
ROOT = TESTS.parent
SPOTS = ROOT / "overlays" / "map_spots.tsv"
REVIEW = TESTS / "hor_review.tsv"

DUMP_FROM = 1000   # the request lands near present 1000 from a loaded card
DUMP_EVERY = 40
GIVE_UP = 240      # seconds of host time for one run
BLACK = 12         # luminance below this counts as black
E = 6              # columns compared either side of the 4:3 edge


def read_ppm(path):
    """A P6 dump as an HxWx3 array."""
    with open(path, "rb") as f:
        assert f.readline().strip() == b"P6"
        w, h = map(int, f.readline().split())
        f.readline()
        return np.frombuffer(f.read(), dtype=np.uint8).reshape(h, w, 3).astype(np.int16)


def lum(a):
    return a.mean(axis=2)


def run_one(bin_, out, cards, slot, row, wide):
    """One headless run; returns (dir, exit code, dumped frames)."""
    m, s = row["map"], row["section"]
    d = Path(out) / "work" / f"{m}_{s}_w{wide}"
    shutil.rmtree(d, ignore_errors=True)
    (d / "dump").mkdir(parents=True)
    route = d / "route.auto"
    # `until field` after the request returns while the new map is still
    # loading, so wait, then wait for control again, then let the scene settle.
    route.write_text(
        "timeout 20000\nuntil field\ntimeout 900\n"
        f"request {m} {s} {row['x']} {row['z']} {row['facing']}\n"
        "wait 60\nuntil field\nwait 90\nquit\n")
    for n in (1, 2):
        shutil.copy(Path(cards) / f"bof4_slot{n}.mcd", d / f"s{n}.mcd")
    (d / "config.ini").write_text(
        "[window]\ndetail = 1\nsmooth_motion = false\npause_unfocused = false\n"
        f"widescreen = {'true' if wide else 'false'}\n[camera]\nthird_person = false\n"
        "[save]\nautosave = false\n[battle]\nauto_start = false\n")
    env = dict(os.environ, BOF4_HEADLESS="1", BOF4_GPU="sw", BOF4_FAST="1", BOF4_CHEAT="1",
               BOF4_CONFIG=str(d / "config.ini"), BOF4_MCD=str(d / "s1.mcd"), BOF4_MCD2=str(d / "s2.mcd"),
               BOF4_AUTOLOAD=slot, BOF4_AUTO=str(route), BOF4_DUMP=str(d / "dump"),
               BOF4_DUMP_FROM=str(DUMP_FROM), BOF4_DUMP_EVERY=str(DUMP_EVERY))
    if wide:
        env["BOF4_WIDE"] = str(wide)
    try:
        code = subprocess.run([bin_], cwd=ROOT / "port", env=env, capture_output=True, timeout=GIVE_UP).returncode
    except subprocess.TimeoutExpired:
        code = -9
    return d, code, sorted(glob.glob(f"{d}/dump/frame_*.ppm"))


def present_of(path):
    return int(os.path.basename(path)[6:11])


def best_frame(frames):
    """The most informative frame of the control run: widest spread, most lit."""
    best, score = None, -1.0
    for p in frames:
        if present_of(p) < DUMP_FROM + 100:
            continue
        a = lum(read_ppm(p))
        sc = float(a.std() * (a > BLACK).mean())
        if sc > score:
            best, score = p, sc
    return best or frames[-1]


def metrics(ctrl, wide):
    """ctrl is 240x320, wide 240x(320+2m); m columns per side."""
    mm = (wide.shape[1] - 320) // 2
    if mm == 0:
        return None
    center = wide[:, mm:mm + 320]
    out = {"center_diff": float(np.abs(center - ctrl).mean()),
           "c_black": float((lum(center) < BLACK).mean()),
           "c_std": float(center.reshape(-1, 3).std(axis=0).mean())}
    sides = (("l", wide[:, :mm], ctrl[:, :mm][:, ::-1], center[:, :E], wide[:, mm - E:mm]),
             ("r", wide[:, mm + 320:], ctrl[:, 320 - mm:][:, ::-1], center[:, 320 - E:], wide[:, mm + 320:mm + 320 + E]))
    for n, margin, mirror, c_edge, m_edge in sides:
        out[f"{n}_black"] = float((lum(margin) < BLACK).mean())
        out[f"{n}_std"] = float(margin.reshape(-1, 3).std(axis=0).mean())
        out[f"{n}_mirror"] = float(np.abs(margin - mirror).mean())
        out[f"{n}_edge"] = float(lum(c_edge).mean())
        out[f"{n}_next"] = float(lum(m_edge).mean())
    return out


def classify(mt):
    if mt["c_black"] > 0.98:
        return "black_scene"
    sides = []
    for n in "lr":
        black, std, mir = mt[f"{n}_black"], mt[f"{n}_std"], mt[f"{n}_mirror"]
        edge, nxt = mt[f"{n}_edge"], mt[f"{n}_next"]
        if black > 0.9 and edge > 25 and nxt < 8:
            sides.append("clipped")   # content to the edge, then black
        elif black > 0.9:
            sides.append("void")      # black margin, dark edge: the scene's own void
        elif mir < 6.0 and std > 6.0:
            sides.append("mirror")
        elif std < 3.0 and mt["c_std"] > 12.0:
            sides.append("flat")
        else:
            sides.append("ok")
    return "/".join(sides)


def save_frame(src, dst):
    if Image:
        Image.fromarray(read_ppm(src).astype(np.uint8)).save(f"{dst}.png")
    else:
        shutil.copy(src, f"{dst}.ppm")


def job(args):
    bin_, out, cards, slot, row, widths = args
    m, s = row["map"], row["section"]
    res = {"map": m, "section": s, "via": row["via"]}
    runs = {w: run_one(bin_, out, cards, slot, row, w) for w in widths}
    res["exit"] = ",".join(str(runs[w][1]) for w in widths)
    frames = {w: runs[w][2] for w in widths}
    try:
        if not all(len(frames[w]) >= 2 for w in widths):
            res["class"] = "no_frames"
            return res
        (Path(out) / "frames").mkdir(exist_ok=True)
        ctrl_path = best_frame(frames[widths[0]])
        name = os.path.basename(ctrl_path)
        res["present"] = present_of(ctrl_path)
        ctrl = read_ppm(ctrl_path)
        for w in widths:
            p = f"{runs[w][0]}/dump/{name}"
            if not os.path.exists(p):
                p = frames[w][-1]
            save_frame(p, f"{out}/frames/{m}_{s}_w{w}")
            if w == widths[0]:
                continue
            mt = metrics(ctrl, read_ppm(p))
            if mt is None:
                res[f"w{w}_class"] = "fixed43"   # the game frame stayed 320 wide
                continue
            res[f"w{w}_class"] = classify(mt)
            res[f"w{w}_l_fill"], res[f"w{w}_r_fill"] = round(1 - mt["l_black"], 2), round(1 - mt["r_black"], 2)
            for k, v in mt.items():
                res[f"w{w}_{k}"] = round(v, 2)
        res["class"] = res.get(f"w{widths[-1]}_class", "n/a")
        return res
    finally:
        for w in widths:
            shutil.rmtree(runs[w][0], ignore_errors=True)


def sweep(a):
    widths = [int(v) for v in a.widths.split(",")]
    rows = list(csv.DictReader(open(SPOTS), delimiter="\t"))
    if a.only:
        keep = set(a.only)
        rows = [r for r in rows if r["map"] in keep or f"{r['map']}.{r['section']}" in keep]
    os.makedirs(a.out, exist_ok=True)
    results = []
    with ThreadPoolExecutor(a.j) as ex:
        for i, r in enumerate(ex.map(job, [(a.bin, a.out, a.cards, a.slot, r, widths) for r in rows])):
            results.append(r)
            print(f"{i + 1}/{len(rows)} {r['map']}.{r['section']} {r.get('class')} exit {r.get('exit')}", flush=True)
    keys = []
    for r in results:
        keys += [k for k in r if k not in keys]
    with open(f"{a.out}/results.tsv", "w", newline="") as f:
        w = csv.DictWriter(f, keys, delimiter="\t", restval="")
        w.writeheader()
        w.writerows(results)


def run_status(exits):
    codes = exits.split(",")
    if "1" in codes or "-9" in codes:
        return "crash"
    return "no_control" if "3" in codes else "ok"


def margin_class(cls):
    """The two sides' classes as one word."""
    if "/" not in cls:
        return cls
    l, r = cls.split("/")
    for odd in ("clipped", "mirror", "flat"):
        if odd in (l, r):
            return odd
    if l == r:
        return "wide" if l == "ok" else "void_both"
    return "void_left" if l == "void" else "void_right"


def table(a):
    review = {}
    if REVIEW.exists():
        for r in csv.DictReader(open(REVIEW), delimiter="\t"):
            review[r["section"]] = r["tag"]
    rows = list(csv.DictReader(open(f"{a.out}/results.tsv"), delimiter="\t"))
    with open(a.table, "w", newline="") as f:
        f.write("map\tsection\trun\tclass\tl_fill\tr_fill\treview\n")
        for r in sorted(rows, key=lambda r: (r["map"], int(r["section"]))):
            key = f"{r['map']}.{r['section']}"
            f.write("\t".join([r["map"], r["section"], run_status(r["exit"]), margin_class(r["class"]),
                               r.get("w120_l_fill", ""), r.get("w120_r_fill", ""), review.get(key, "")]) + "\n")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("run")
    p.add_argument("bin")
    p.add_argument("out")
    p.add_argument("-j", type=int, default=6)
    p.add_argument("--only", nargs="*")
    p.add_argument("--widths", default="0,52,120")
    p.add_argument("--cards", default=str(TESTS / "local" / "c1"))
    p.add_argument("--slot", default="1.1")
    p.set_defaults(fn=sweep)
    p = sub.add_parser("table")
    p.add_argument("out")
    p.add_argument("table")
    p.set_defaults(fn=table)
    a = ap.parse_args()
    a.fn(a)


if __name__ == "__main__":
    main()
