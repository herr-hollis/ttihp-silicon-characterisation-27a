#!/usr/bin/env python3
"""Silicon art for the Tiny Tapeout IHP tile: pixel text "HF".

Draws on Metal4 (GDS 50/0; TopMetal1 is forbidden by the sg13cmos5l precheck) as Manhattan rectangles only (no curves, no text objects).
Writes macros/si_art.gds, macros/si_art.lef and a preview PNG.
File format follows the Tiny Tapeout "Creating Silicon Art" guide (prBoundary 189/4); the art layer is
Metal4 because the sg13cmos5l precheck rejects TopMetal1.  Run:  python3 make_si_art.py   (needs: pip install klayout matplotlib)
"""
import klayout.db as db

CELL = "si_art"
ART_LAYER, ART_DT = 50, 0         # Metal4
PR_LAYER, PR_DT = 189, 4          # prBoundary
PITCH = 1.8                       # um per pixel; fits between the Metal4 power straps (18.03 to 61.83 um)
SITE_W, ROW_H = 0.48, 3.78        # sg13cmos5l site width and row height (um)

FONT = {  # 5 x 7 blocky capitals, no corner-only contacts
 "H": ["10001","10001","10001","11111","10001","10001","10001"],
 "O": ["11111","10001","10001","10001","10001","10001","11111"],
 "L": ["10000","10000","10000","10000","10000","10000","11111"],
 "I": ["11111","00100","00100","00100","00100","00100","11111"],
 "S": ["11111","10000","10000","11111","00001","00001","11111"],
 "F": ["11111","10000","10000","11110","10000","10000","10000"],
}
TEXT = "HF"

def bitmap():
    rows = []
    for r in range(7):
        line = ""
        for i, ch in enumerate(TEXT):
            line += FONT[ch][r] + ("0" if i < len(TEXT) - 1 else "")
        rows.append(line)
    return rows

def no_corner_contacts(rows):
    h, w = len(rows), len(rows[0])
    for y in range(h - 1):
        for x in range(w - 1):
            a, b, c, d = rows[y][x] == "1", rows[y][x+1] == "1", rows[y+1][x] == "1", rows[y+1][x+1] == "1"
            if (a and d and not b and not c) or (b and c and not a and not d):
                return False
    return True

def snap_up(v, step):
    n = int(v / step + 0.999999)
    return round(n * step, 3)

rows = bitmap()
assert no_corner_contacts(rows), "diagonal-only contact in bitmap"
H, W = len(rows), len(rows[0])
art_w, art_h = W * PITCH, H * PITCH
box_w, box_h = snap_up(art_w + 0.4, SITE_W), snap_up(art_h + 0.4, ROW_H)
ox, oy = round((box_w - art_w) / 2, 3), round((box_h - art_h) / 2, 3)

ly = db.Layout(); ly.dbu = 0.001
top = ly.create_cell(CELL)
art = ly.layer(ART_LAYER, ART_DT); pr = ly.layer(PR_LAYER, PR_DT)
reg = db.Region()
for r, line in enumerate(rows):
    y1 = oy + (H - 1 - r) * PITCH             # first row at top
    for c, v in enumerate(line):
        if v == "1":
            x0 = ox + c * PITCH
            reg.insert(db.Box(round(x0/ly.dbu), round(y1/ly.dbu), round((x0+PITCH)/ly.dbu), round((y1+PITCH)/ly.dbu)))
reg.merge()
top.shapes(art).insert(reg)
top.shapes(pr).insert(db.Box(0, 0, round(box_w/ly.dbu), round(box_h/ly.dbu)))
ly.write("macros/%s.gds" % CELL)

lef = f"""# {CELL} - silicon art macro (no pins)
VERSION 5.8 ;
NAMESCASESENSITIVE ON ;
DIVIDERCHAR "/" ;
BUSBITCHARS "[]" ;
UNITS
  DATABASE MICRONS 1000 ;
END UNITS
MACRO {CELL}
  CLASS BLOCK ;
  FOREIGN {CELL} 0 0 ;
  ORIGIN 0 0 ;
  SIZE {box_w:.3f} BY {box_h:.3f} ;
  SYMMETRY X Y ;
  OBS
    LAYER Metal4 ;
      RECT 0 0 {box_w:.3f} {box_h:.3f} ;
  END
END {CELL}
END LIBRARY
"""
open("macros/%s.lef" % CELL, "w").write(lef)

# checks on the written GDS
chk = db.Layout(); chk.read("macros/%s.gds" % CELL)
t = chk.cell(CELL); rr = db.Region(t.shapes(chk.layer(ART_LAYER, ART_DT)))
print("polygons", rr.count(), "area um2", round(rr.area()/1e6, 1), "bbox", rr.bbox())
print("all manhattan:", all(all((e.dx() == 0 or e.dy() == 0) for e in p.each_edge()) for p in rr.each()))
print("width<0.4 :", rr.width_check(400).count(), " space<0.4:", rr.space_check(400).count())
print("on 5 nm grid:", all(v % 5 == 0 for p in rr.each() for pt in p.each_point_hull() for v in (pt.x, pt.y)))
print(f"art {art_w:.1f} x {art_h:.1f} um, prBoundary/LEF {box_w} x {box_h} um, "
      f"{round(box_w/SITE_W)} sites x {round(box_h/ROW_H)} rows")

import matplotlib; matplotlib.use("Agg")
import matplotlib.pyplot as plt
fig, ax = plt.subplots(figsize=(7.2, 3.2))
for p in rr.each():
    xs = [pt.x/1000 for pt in p.each_point_hull()]; ys = [pt.y/1000 for pt in p.each_point_hull()]
    ax.fill(xs, ys, color="#b8860b")
ax.add_patch(plt.Rectangle((0, 0), box_w, box_h, fill=False, ec="#888", lw=0.8, ls="--"))
ax.set_aspect("equal"); ax.set_xlabel("x (um)", fontsize=8); ax.set_ylabel("y (um)", fontsize=8)
ax.tick_params(labelsize=7); ax.set_title("si_art on Metal4 (dashed = prBoundary)", fontsize=9, loc="left")
fig.savefig("si_art_preview.png", dpi=200, bbox_inches="tight")
