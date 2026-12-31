#!/usr/bin/env python3
"""Places the gates of the ring oscillators by hand. Writes src/placement.cfg.

Why: the tile is about 90 % full. Without this file the layout tool pushes the gates of some rings far apart, their
wires get long, and rings with the same gates run at very different speeds (up to 32 % in a test layout). Here every
ring is a small tidy block:
  - the 64 crowd rings use one pattern of 12 gates, repeated 64 times. Each ring sits next to the ring it is linked to.
  - all other rings are flat loops in two rows, grouped around the gate that reads them.
  - the fastest ring has long wires on purpose, because the first counter stage must be able to follow it.
  - the gates that lead from the rings to the counter sit between the rings, so that their wires stay short.
  - the heavy load rings sit on the outer supply straps, so that the current has short ways.
All other gates are placed by the layout tool. The circuit itself is not changed.

Run:  python3 make_placement.py
Each line of the result is "instance x y orientation" in um. LibreLane reads it through MACRO_PLACEMENT_CFG in
src/config.json. The rows are the 39 rows of a 1x1 tile, the columns are the 409 sites of a row.
"""
import os

SITE, ROW, X0, Y0 = 0.48, 3.78, 2.88, 3.78
W = {"inv_1": 3, "inv_2": 4, "inv_4": 6, "inv_8": 10, "nand2_1": 4, "nand2_2": 6, "nand3_1": 5, "nand4_1": 6, "nor2_2": 6, "nor3_2": 9,
     "a21oi_2": 8, "a22oi_1": 6, "xor2_1": 8, "xnor2_1": 8, "mux2_1": 10, "buf_1": 4, "and2_1": 5,
     "and3_1": 7, "and4_1": 8, "tielo": 4, "tiehi": 4, "dlygate4sd3_1": 9, "dfrbp_1": 29}
cells = {}                     # instance -> (cell, site, row, flipped)
used = {}                      # (row, site) -> instance


def put(inst, cell, site, row, flip=False):
    """Fix one gate. flip mirrors it left to right."""
    assert inst not in cells, inst
    for s in range(site, site + W[cell]):
        assert (row, s) not in used, "%s overlaps %s at row %d site %d" % (inst, used.get((row, s)), row, s)
        used[(row, s)] = inst
    assert 0 <= row < 39 and 0 <= site and site + W[cell] <= 409, inst
    cells[inst] = (cell, site, row, flip)


def lines():
    out = []
    for inst, (cell, site, row, flip) in cells.items():
        o = ("FN" if flip else "N") if row % 2 == 0 else ("S" if flip else "FS")
        out.append("%s %.3f %.3f %s" % (inst, X0 + site * SITE, Y0 + row * ROW, o))
    return out


B = "core.u_bank."


# ---------------------------------------------------------------- the crowd
def crowd_ring(r, s0, r0):
    """One crowd ring, 24 sites wide and two rows high. Row r0 runs to the right, row r0+1 runs back. ux passes the
    signal of stage 1 on to stage 3 of the next ring."""
    p = B + "g_grp[%d].g_ring[%d].u." % (r // 8, r % 8)
    first = (("u0/u", "nand2_1"), ("g_st[1].inv.u/u", "inv_2"), ("ux/u", "nand2_1"), ("g_st[2].inv.u/u", "inv_2"),
             ("u3/u", "nand2_1"), ("g_st[4].inv.u/u", "inv_2"))
    for k, (name, cell) in enumerate(first):
        put(p + name, cell, s0 + 4 * k, r0)
    for k, i in enumerate((5, 6, 7, 8, 9, 10)):
        put(p + "g_st[%d].inv.u/u" % i, "inv_2", s0 + 20 - 4 * k, r0 + 1, True)


def crowd(site0, row0):
    """64 rings in four columns of 16, as 32 pairs. The numbers follow a closed path (column, pair from, pair to), so
    every ring sits right next to the ring it is linked to, and ring 63 ends beside ring 0. Only at the six places
    where the path changes the column is the link wire a little longer."""
    r = 0
    for col, a, b in ((0, 0, 7), (1, 7, 4), (2, 4, 7), (3, 7, 0), (2, 0, 3), (1, 3, 0)):
        up = b > a
        s0 = site0 + 32 * col + 8                # the 8 sites in front of a ring are for the read-out gates
        for u in (range(a, b + 1) if up else range(a, b - 1, -1)):
            base = row0 + 4 * u                  # a pair is four rows high
            crowd_ring(r, s0, base if up else base + 2)
            crowd_ring(r + 1, s0, base + 2 if up else base)
            # the gate that reads the two rings sits between them
            put(B + "g_grp[%d].g_pick[%d].u/u" % (r // 8, (r % 8) // 2), "a22oi_1", s0 - 6, base + 2, True)
            r += 2
    assert r == 64


# ---------------------------------------------------------------- all other rings
def g(n):
    """Name part of generate branch n (the tools number nested else-if branches this way)."""
    return "genblk1." * n


def chain(slot):
    """Gates of one ring in signal order. Gate 0 is the one that takes the enable signal."""
    inv = lambda p, n, c="inv_2", k="rest": [(p + ".g_st[0].first.u/u", "nand2_2")] + [
        (p + ".g_st[%d].%s.u/u" % (i, k), c) for i in range(1, n)]
    cell = lambda p, n, d0, c0, d, c: [(p + ".u.g_st[%d].%sk.u/u" % (i, g(d if i else d0)), c if i else c0) for i in range(n)]
    if slot == 73:                               # fanout 3: every gate is followed by its two load gates
        out = []
        for i, x in enumerate(inv("u_fo3", 11)):
            out += [x, ("u_fo3.g_st[%d].ul0/u" % i, "inv_2"), ("u_fo3.g_st[%d].ul1/u" % i, "inv_2")]
        return out
    return {
        64: lambda: inv("u_r5", 5), 65: lambda: inv("u_r21", 21), 66: lambda: inv("u_r41", 41), 91: lambda: inv("u_r11", 11),
        67: lambda: cell("g_cell[0]", 11, 0, "nand2_2", 0, "nand2_2"), 68: lambda: cell("g_cell[1]", 11, 1, "nor2_2", 1, "nor2_2"),
        69: lambda: cell("g_cell[2]", 11, 2, "nand3_1", 2, "nand3_1"), 70: lambda: cell("g_cell[3]", 11, 3, "a21oi_2", 3, "a21oi_2"),
        71: lambda: cell("g_cell[4]", 11, 7, "nand2_2", 8, "xor2_1"), 72: lambda: cell("g_cell[5]", 6, 7, "nand2_2", 9, "buf_1"),
        74: lambda: cell("g_cell2[6]", 11, 4, "nand4_1", 4, "nand4_1"), 75: lambda: cell("g_cell2[7]", 11, 5, "nor3_2", 5, "nor3_2"),
        76: lambda: cell("g_cell2[8]", 6, 7, "nand2_2", 10, "mux2_1"), 77: lambda: cell("g_cell2[9]", 11, 7, "nand2_2", 11, "xnor2_1"),
        78: lambda: cell("g_cell2[10]", 11, 6, "a22oi_1", 6, "a22oi_1"), 79: lambda: cell("g_cell2[11]", 6, 7, "nand2_2", 11, "and2_1"),
        80: lambda: inv("u_d1", 11, "inv_1", "genblk1.d1"), 81: lambda: inv("u_d4", 11, "inv_4", "genblk1.genblk1.d4"),
        82: lambda: inv("u_d8", 11, "inv_8", "genblk1.genblk1.d8"),
    }[slot]()


def split(gates):
    """How many gates go into the first of the two rows, and the width of the block in sites."""
    w = [W[c] for _, c in gates]
    return min(((max(sum(w[:k]), sum(w[k:])), k) for k in range(1, len(w))))[::-1]


def loop(gates, site, row, tap="left", first="low"):
    """A ring as a flat loop in two rows. Gate 0 and the last gate sit at the tap end, one above the other.
    site is the tap end: the first site of the block for tap = left, the site after the block for tap = right."""
    k, width = split(gates)
    r1, r2 = (row, row + 1) if first == "low" else (row + 1, row)
    s = site
    for inst, c in gates[:k]:                    # away from the tap
        if tap == "left":
            put(B + inst, c, s, r1)
            s += W[c]
        else:
            s -= W[c]
            put(B + inst, c, s, r1, True)
    s = site
    for inst, c in reversed(gates[k:]):          # and back
        if tap == "left":
            put(B + inst, c, s, r2, True)
            s += W[c]
        else:
            s -= W[c]
            put(B + inst, c, s, r2)
    return width


def cluster(center, row, tree, left=(None, None), right=(None, None)):
    """Up to four rings around the gates that read them. left and right hold the slots of the lower and upper ring.
    tree: (gate, cell, row above the lowest one). These gates sit in the 8 sites between left and right."""
    for slot, first, dr in ((left[0], "low", 0), (left[1], "high", 2)):
        if slot:
            loop(chain(slot), center, row + dr, "right", first)
    for slot, first, dr in ((right[0], "low", 0), (right[1], "high", 2)):
        if slot:
            loop(chain(slot), center + 8, row + dr, "left", first)
    for name, c, dr in tree:
        put(B + name + "/u", c, center, row + dr)


def heavy(n, center, row):
    """One heavy ring, four rows high and centred on a supply strap, so that its current is shared by several rails
    and reaches the strap from both sides."""
    p = B + "g_heavy[%d].u." % n
    put(p + "u0/u", "nand2_2", center - 8, row)
    for i in (1, 2, 3, 4):
        put(p + "u%d/u" % i, "inv_8", center - 2, row + i - 1)


def everything():
    left = 113
    crowd(left, 4)
    # Read-out of the crowd. Rings 8 g to 8 g + 7 are a column of eight half as high as the crowd, their AND gate sits
    # in the middle of it. The select gates are weak, so they sit close to the gate that joins them.
    for n, (col, row) in enumerate(((0, 12), (0, 28), (1, 28), (2, 28), (3, 28), (3, 12), (2, 12), (1, 12))):
        put(B + "g_x[%d].u/u" % n, "and4_1", left + 32 * col, row)
    for n, row in enumerate((19, 21, 23, 17)):
        put(B + "u_m%d/u" % n, "a22oi_1", left + 65, row)
    put(B + "u_z0/u", "and4_1", left + 64, 20)
    # bottom strip, to the right of the silicon art
    cluster(148, 0, [("u_q1", "and3_1", 1)], left=(70, 69), right=(71, None))
    cluster(248, 0, [("u_x9", "and4_1", 1), ("u_y9", "and2_1", 2)], left=(77, 79), right=(78, 72))
    cluster(350, 0, [("u_x10", "and4_1", 1), ("u_x11", "and4_1", 2), ("u_y10", "and2_1", 3)], left=(82, 91), right=(81, 80))
    # to the right of the crowd
    cluster(327, 4, [("u_x8", "and4_1", 1), ("u_y8", "and2_1", 2), ("u_m4", "a22oi_1", 3)], left=(66, 65), right=(68, 67))
    cluster(315, 8, [("u_m5", "a22oi_1", 0), ("u_q3", "and4_1", 1), ("u_z1", "and2_1", 2)], left=(73, 74), right=(75, 76))
    # The fastest ring has only five gates. Packed tightly it would outrun the first counter stage, so its gates are
    # set about 28 um apart on a closed path. That is the only ring whose wires are long on purpose.
    for (inst, c), (site, row) in zip(chain(64), ((244, 13), (244, 20), (273, 24), (302, 20), (302, 13))):
        put(B + inst, c, site, row)
    # the last gates of the read-out and the first two counter stages, next to it
    put(B + "u_t5/u", "nand2_2", 255, 13)
    put(B + "u_t4/u", "and2_1", 261, 13)
    put("core.u_pre/u", "dfrbp_1", 244, 14)
    put("core.u_b0/x", "xor2_1", 250, 15)
    put("core.u_b0/u", "dfrbp_1", 258, 15)
    for n in range(4):                           # beside the crowd, on the two outer supply straps
        heavy(n, 21, 8 + 6 * n)
        heavy(n + 4, 333, 13 + 6 * n)


if __name__ == "__main__":
    everything()
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "src", "placement.cfg")
    with open(path, "w") as f:
        f.write("# Written by make_placement.py: instance, x and y in um, orientation. Do not edit by hand.\n")
        f.write("art 29.76 3.78 N\n" + "\n".join(lines()) + "\n")
    print("%d gates placed, %d of 15951 sites" % (len(cells), sum(W[c[0]] for c in cells.values())))
