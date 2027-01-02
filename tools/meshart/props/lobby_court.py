"""The lobby's painted floor: every court line (GymLine) and navy area (GymPaint),
each one flat sheet with no sides, so it reads as paint. This file owns the layout;
`levelart/lobby/shell.luau` only places it.

Both colours share one height, so they must never overlap. Written in the lobby's
world x and z, then moved so the origin is the middle of the spawn circle at the
top of the floor boards.
"""
import math

from meshkit import PALETTE as PREVIEW_RGB, finish_all, solids, to_blender

MAX_TRIS = 1400
LIFT = 0.02  # paint over the boards: enough not to flicker, too little to see
# A flat sheet has no height to scale by. This speck, hidden inside the boards, gives it some.
ANCHOR_DEPTH, ANCHOR = 0.1, 0.2

LINE_W = 0.6
SPAWN_X, SPAWN_Z = -655, 28
BOUNDARY_X0, LINE_END_X = -696.9, -584  # the doors' side has no paint
BOUNDARY_Z0, BOUNDARY_Z1 = -34.9, 90.9
BAYS = ((-654, -590, 44, 84), (-654, -590, -28, 12))  # x0, x1, z0, z1
KEY_DEPTH, KEY_HALF = 10, 8
AISLE_X0, AISLE_Z, AISLE_BAND = -643, (16, 40), 1.6
# Thin lines on bare boards: nested discs or studs round the rim read as a flying
# saucer (user, 2026-12-29).
CIRCLE_R, JUMP_R = 15.5, 4.5  # outside edges of the white rings
CIRCLE_STEPS, JUMP_STEPS = 160, 72


def face(bm, points, y=LIFT):
    """One upward face from (x, z) world points, in either order."""
    verts = [bm.verts.new(to_blender(x - SPAWN_X, y, z - SPAWN_Z)) for x, z in points]
    made = bm.faces.new(verts)
    made.normal_update()
    if made.normal.z < 0:
        made.normal_flip()


def rect(bm, x0, x1, z0, z1, y=LIFT):
    face(bm, [(x0, z0), (x1, z0), (x1, z1), (x0, z1)], y)


def circle(radius, steps):
    return [(SPAWN_X + radius * math.cos(a), SPAWN_Z + radius * math.sin(a))
            for a in (2 * math.pi * i / steps for i in range(steps))]


def ring(bm, outer, steps):
    a, b = circle(outer, steps), circle(outer - LINE_W, steps)
    for i in range(steps):
        j = (i + 1) % steps
        face(bm, [a[i], a[j], b[j], b[i]])


def outline(bm, x0, x1, z0, z1):
    """A white frame whose outside edge is the rectangle."""
    w = LINE_W
    rect(bm, x0, x1, z0, z0 + w)
    rect(bm, x0, x1, z1 - w, z1)
    rect(bm, x0, x0 + w, z0 + w, z1 - w)
    rect(bm, x1 - w, x1, z0 + w, z1 - w)


def bay(line, paint, x0, x1, z0, z1):
    w, cx, mid = LINE_W, (x0 + x1) / 2, (z0 + z1) / 2
    outline(line, x0, x1, z0, z1)
    rect(line, cx - w / 2, cx + w / 2, z0 + w, z1 - w)
    for outer, s in ((x0 + w, 1), (x1 - w, -1)):
        inner = outer + s * KEY_DEPTH
        edge = inner + s * w
        rect(paint, *sorted((outer, inner)), mid - KEY_HALF, mid + KEY_HALF)
        rect(line, *sorted((inner, edge)), mid - KEY_HALF - w, mid + KEY_HALF + w)
        for z in (mid - KEY_HALF - w, mid + KEY_HALF):
            rect(line, *sorted((outer, inner)), z, z + w)


def build():
    m = solids("GymLine", "GymPaint")
    line, paint = m["GymLine"], m["GymPaint"]
    w = LINE_W

    # the hall's boundary, open on the doors' side
    rect(line, BOUNDARY_X0, LINE_END_X, BOUNDARY_Z0, BOUNDARY_Z0 + w)
    rect(line, BOUNDARY_X0, LINE_END_X, BOUNDARY_Z1 - w, BOUNDARY_Z1)
    rect(line, BOUNDARY_X0, BOUNDARY_X0 + w, BOUNDARY_Z0 + w, BOUNDARY_Z1 - w)
    for spot in BAYS:
        bay(line, paint, *spot)

    # the aisle to the middle door: a navy band with a white line on its inner side
    for z in AISLE_Z:
        half = AISLE_BAND / 2
        rect(paint, AISLE_X0, LINE_END_X, z - half, z + half)
        inner = z + half if z < SPAWN_Z else z - half - w
        rect(line, AISLE_X0, LINE_END_X, inner, inner + w)

    # the centre circle, its halfway line and the navy jump circle
    ring(line, CIRCLE_R, CIRCLE_STEPS)
    ring(line, JUMP_R, JUMP_STEPS)
    face(paint, circle(JUMP_R - w, JUMP_STEPS))
    for s in (-1, 1):
        z0, z1 = sorted((SPAWN_Z + s * (JUMP_R - w / 2), SPAWN_Z + s * (CIRCLE_R - w / 2)))
        rect(line, SPAWN_X - w / 2, SPAWN_X + w / 2, z0, z1)

    x, _, z, _ = BAYS[0]
    for bm in (line, paint):
        rect(bm, x + w, x + w + ANCHOR, z + w, z + w + ANCHOR, -ANCHOR_DEPTH)
    return finish_all(m)
