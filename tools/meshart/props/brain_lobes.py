"""Professor Brain's two lobes. Each is a groove body (an ellipsoid) with fold
ribbons lying on it; where neighbouring ribbons meet, they cut a clean crease.

Mesh data is in the lobe's own frame, its centre at the origin; the objects
stand where the lobes stand. Lines: brain_paths.json, from brain_folds.py. Sizes: BrainBodyConstants.
"""
from itertools import cycle

import bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

from brain_constants import C, crown
from brain_folds import load, normal, project, resample
from brain_uv import body_uv, lay_out
from meshkit import finish, to_blender

MAX_TRIS = 9000
SIDES = {"Left": -1, "Right": 1}
GROUPS = ("Groove", "FoldDark", "FoldLight")
# Phase 1, as BrainBody.grooveColor and BrainDress.paint work it out.
BODY_RGB = (214, 48, 40)


def group_rgb(body):
    return {
        "Groove": tuple(c * (1 - C.GROOVE_DARKEN) for c in body),
        "FoldDark": body,
        "FoldLight": tuple(c + (255 - c) * C.FOLD_LIGHTEN for c in body),
    }


GROUP_RGB = group_rgb(BODY_RGB)
PREVIEW_RGB = {side + group: GROUP_RGB[group] for side in SIDES for group in GROUPS}

BODY_SEGMENTS, BODY_RINGS = 16, 9

STATION = 0.61       # studs between cross-sections on a straight run
BEND_DENSITY = 0.6   # more of them in bends: studs of line a radian counts as
ACROSS = 8           # quads across a fold; the outer one each side is its skirt
ARCH = np.radians(62)  # the rest share the arch, this far down each flank
CAP_STATIONS = 2     # extra cross-sections that round off each end
WIDTH_MAX = 1.05     # half-width where no neighbour is near
WIDTH_MIN = 0.5
CREASE = -0.22       # folds run this far into each other, so no groove gapes
SKIRT = 0.17         # the edges run this far under the groove body
ROUNDNESS = 2        # 2 = a round back, lower = more peaked, higher = flatter
# A fold squeezed narrow is lower too: share of the full height at no width.
NARROW_HEIGHT = 0.6
# Against today's folds, which the tallest of these reach and none pass.
CROWN = 0.97
# The folds take turns at these heights, so they crest past each other.
CRESTS = (1, 0.66, 0.9, 0.6, 0.8)
# The whole lobe is this much shallower front to back, so that folds stand as
# tall there as on the sides and still end where today's do.
DEPTH = np.array([1, 1, 0.93])
DEPTH_MAX = 4.84     # where today's folds end, front and back
# Near an end a fold is at most this wide for the room its end has, plus this
# much for each stud back from it, so ends are round and not blunt.
END_WIDTH, END_FLARE = 1.1, 0.6
# Along its run a fold swells and dips, so it is flesh and not a hose.
SWELL = 0.24         # share of the height lost in a dip
PINCH = 0.06         # share of the width lost in a dip
SWELL_LENGTH = 1.9   # studs from swell to swell
SMOOTH_PASSES = 3
PATH_PASSES = 5      # rounds off kinks in the lines themselves
# The inside of a bend stops about at its centre, or the fold would turn over.
BEND_ROOM = 1.1
# A face is dropped when every sampled spot on it has another surface more than
# this above it: it is inside the brain, and no view or squash can show it.
BURIED = 0.03
MIN_SIDEWAYS = 1e-3


def unit(v):
    return v / np.linalg.norm(v, axis=-1, keepdims=True)


def soften(values, passes=SMOOTH_PASSES):
    for _ in range(passes):
        padded = np.concatenate([values[:1], values, values[-1:]])
        values = (padded[:-2] + 2 * padded[1:-1] + padded[2:]) / 4
    return values


def reach(points, towards, everything):
    """Studs from each point, along `towards`, to where another stretch of line
    is as near: half-way to a neighbour, or the centre of the line's own bend."""
    d = everything[None] - points[:, None]
    sideways = (d * towards[:, None]).sum(axis=2)
    limit = np.where(sideways > MIN_SIDEWAYS, (d**2).sum(axis=2) / (2 * np.maximum(sideways, MIN_SIDEWAYS)), np.inf)
    return np.clip(limit.min(axis=1) - CREASE, WIDTH_MIN, WIDTH_MAX)


def ribbon(line, everything, crest=1, level=False):
    """Rows of points across one fold, from end to end, then its two tips.
    `crest` scales its height; a `level` fold keeps its height all along."""
    p = resample(line, STATION, BEND_DENSITY)
    up = normal(p)
    along = unit(np.gradient(p, axis=0))
    left = np.cross(up, along)
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
    ends = {0: reach(p[:1], -along[:1], everything)[0], -1: reach(p[-1:], along[-1:], everything)[0]}
    room = np.minimum(END_WIDTH * ends[0] + END_FLARE * run, END_WIDTH * ends[-1] + END_FLARE * (run[-1] - run))
    waves = round(run[-1] / SWELL_LENGTH)  # none in a short fold
    dip = np.zeros(len(p)) if level else 0.5 - 0.5 * np.cos(2 * np.pi * waves * run / run[-1])
    full = crest * (1 - SWELL * dip)
    turning = (np.gradient(along, run, axis=0) * left).sum(axis=1)  # 1 / radius, + to the left
    wide = {}
    for s in (-1, 1):
        free = soften(reach(p, s * left, everything)) * (1 - PINCH * dip)
        wide[s] = np.minimum(np.minimum(free, room), BEND_ROOM / np.maximum(s * turning, MIN_SIDEWAYS))

    # Each end is rounded off past the line's last point.
    def cap(i, sign):
        turn = np.linspace(0, np.pi / 2, CAP_STATIONS + 2)[1:-1]
        return [(p[i] + sign * along[i] * ends[i] * np.sin(a), left[i], wide[-1][i], wide[1][i], full[i], np.cos(a)) for a in turn]

    sections = cap(0, -1)[::-1]
    sections += [(p[i], left[i], wide[-1][i], wide[1][i], full[i], 1) for i in range(len(p))]
    sections += cap(-1, 1)

    rows = []
    for middle, side, w_right, w_left, swell, shrink in sections:
        row = []
        for a in (-np.pi / 2, *np.linspace(-ARCH, ARCH, ACROSS - 1), np.pi / 2):
            u = np.sin(a)
            base = project(middle + side * u * shrink * (w_left if u > 0 else w_right))
            fat = 1 if level else min((w_left + w_right) / 2 / WIDTH_MAX, 1)
            height = CROWN * crown(0) * swell * (NARROW_HEIGHT + (1 - NARROW_HEIGHT) * fat)
            lift = (height + SKIRT) * shrink * max(1 - abs(u) ** ROUNDNESS, 0) ** (1 / ROUNDNESS) - SKIRT
            row.append(base * DEPTH + normal(base) * lift)
        rows.append(row)
    tips = [project(p[i] + sign * along[i] * ends[i]) for i, sign in ((0, -1), (-1, 1))]
    return rows, [t * DEPTH - normal(t) * SKIRT for t in tips]


def skin(ribbon):
    """A ribbon as (points, faces), for the right lobe."""
    rows, tips = ribbon
    points = [q for row in rows for q in row] + tips
    wide, first, last = ACROSS + 1, len(points) - 2, len(points) - 1
    faces = []
    for r in range(len(rows) - 1):
        for i in range(r * wide, r * wide + ACROSS):
            faces += [(i, i + wide, i + wide + 1), (i, i + wide + 1, i + 1)]
    end = first - wide
    for i in range(ACROSS):
        faces += [(first, i, i + 1), (last, end + i + 1, end + i)]
    return np.array(points), faces


def body_skin():
    bm = bmesh.new()
    add_body(bm)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.verts.index_update()
    skin = np.array([(v.co.x, v.co.z, -v.co.y) for v in bm.verts]), [tuple(v.index for v in f.verts) for f in bm.faces]
    bm.free()
    return skin


def visible(skins):
    """The same skins without the faces that are buried in the others."""
    points, faces = [], []
    for p, f in skins + [body_skin()]:
        faces += [tuple(i + len(points) for i in face) for face in f]
        points += [Vector(q) for q in p]
    tree = BVHTree.FromPolygons(points, faces)

    def buried(q):
        up = Vector(normal(q))
        return tree.ray_cast(Vector(q) + up * BURIED, up)[0] is not None

    def shows(corners):
        a, b, c = corners
        return not all(buried(q) for q in (a, b, c, (a + b) / 2, (b + c) / 2, (c + a) / 2, (a + b + c) / 3))

    return [(p, [face for face in f if shows(p[list(face)])]) for p, f in skins]


def add_skin(bm, skin, side, uv):
    """`uv` maps (face, corner) to the texture; both lobes share it."""
    points, faces = skin
    layer = bm.loops.layers.uv.verify()
    used = {i: bm.verts.new(to_blender(points[i][0] * side, *points[i][1:])) for i in sorted({i for f in faces for i in f})}
    for face in faces:
        made = bm.faces.new([used[i] for i in face[::side]])
        for loop, i in zip(made.loops, face[::side]):
            loop[layer].uv = uv(face, i)


def add_body(bm):
    """The groove floor: poles front and back, where folds cover them."""
    rings = []
    for r in range(1, BODY_RINGS):
        tilt = np.pi * r / BODY_RINGS
        rings.append([bm.verts.new(to_blender(*(C.LOBE_RADII * DEPTH * (
            np.sin(tilt) * np.cos(a), np.sin(tilt) * np.sin(a), -np.cos(tilt)))))
            for a in np.linspace(0, 2 * np.pi, BODY_SEGMENTS, endpoint=False)])
    poles = [bm.verts.new(to_blender(0, 0, z * C.LOBE_RADII[2] * DEPTH[2])) for z in (-1, 1)]
    for i in range(BODY_SEGMENTS):
        j = (i + 1) % BODY_SEGMENTS
        bm.faces.new((poles[0], rings[0][j], rings[0][i]))
        bm.faces.new((poles[1], rings[-1][i], rings[-1][j]))
        for a, b in zip(rings, rings[1:]):
            bm.faces.new((a[i], a[j], b[j], b[i]))


def place(bm, name, side):
    obj = finish(bm, name)
    for edge in obj.data.edges:  # the creases are where ribbons cross, not edges
        edge.use_edge_sharp = False
    obj.location = to_blender(C.LOBE_CENTRE_X * side, 0, 0)
    return obj


def build():
    dark, light = ([project(soften(line, PATH_PASSES)) for line in lines] for lines in load())
    rim = dark[0]  # level, so that it closes the gap everywhere
    everything = np.concatenate(dark + light)
    crests = cycle(CRESTS)
    skins = visible([
        skin(ribbon(line, everything, level=True) if line is rim else ribbon(line, everything, next(crests)))
        for line in dark + light
    ])
    deepest = max(abs(p[:, 2]).max() for p, _ in skins)
    if deepest > DEPTH_MAX:
        raise ValueError(f"folds end {deepest:.2f} studs out, past {DEPTH_MAX}")
    laid_out = list(zip(skins, lay_out([p for p, _ in skins], ACROSS + 1)))
    groups = {"FoldDark": laid_out[:len(dark)], "FoldLight": laid_out[len(dark):]}
    parts = {}
    for name, side in SIDES.items():
        body = bmesh.new()
        add_body(body)
        body_uv(body, side, C.LOBE_RADII * DEPTH)
        parts[name + "Groove"] = place(body, name + "Groove", side)
        for group, laid in groups.items():
            bm = bmesh.new()
            for laid_skin, uv in laid:
                add_skin(bm, laid_skin, side, uv)
            parts[name + group] = place(bm, name + group, side)
    return parts
