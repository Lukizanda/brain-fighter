"""Shared helpers for props modelled in headless Blender. See README.md.

Author in studs, in Roblox axes: +Y up, origin at the middle of the prop's
underside. One mesh per palette role: Studio colours each part from ART.PAL, so
a prop stays recolourable and copies can batch.
"""
import math

import bmesh
import bpy
from mathutils import Matrix, Vector

SMOOTH_ANGLE = math.radians(40)  # edges sharper than this stay hard


def to_blender(x, y, z):
    """Roblox (+Y up) to Blender (+Z up); the glTF exporter turns it back."""
    return (x, -z, y)


def lathe(bm, profile, segments):
    """Revolve [(radius, y), ...] about the Y axis, listed bottom to top on the
    outside. A radius of 0 at either end closes it with a fan."""
    rings = []
    for radius, y in profile:
        if radius == 0:
            rings.append([bm.verts.new(to_blender(0, y, 0))])
            continue
        ring = []
        for i in range(segments):
            a = 2 * math.pi * i / segments
            ring.append(bm.verts.new(to_blender(radius * math.cos(a), y, -radius * math.sin(a))))
        rings.append(ring)
    _skin(bm, rings)


def rounded_plate(bm, layers, corner_segments):
    """Stack rounded squares [(half_width, corner_radius, y), ...], bottom to
    top, and cap the top. The underside stays open: it sits on the floor."""
    rings = []
    for half, radius, y in layers:
        ring = []
        for quarter in range(4):
            cx = (half - radius) * (1 if quarter in (0, 3) else -1)
            cz = (half - radius) * (1 if quarter in (0, 1) else -1)
            for i in range(corner_segments + 1):
                a = math.pi / 2 * (quarter + i / corner_segments)
                ring.append(bm.verts.new(to_blender(
                    cx + radius * math.cos(a), y, -(cz + radius * math.sin(a)))))
        rings.append(ring)
    _skin(bm, rings)
    bm.faces.new(rings[-1])


def _skin(bm, rings):
    for low, high in zip(rings, rings[1:]):
        count = max(len(low), len(high))
        for i in range(count):
            j = (i + 1) % count
            if len(low) == 1:
                bm.faces.new((low[0], high[j], high[i]))
            elif len(high) == 1:
                bm.faces.new((low[i], low[j], high[0]))
            else:
                bm.faces.new((low[i], low[j], high[j], high[i]))


def finish(bm, name):
    """Triangulate, shade, and link the mesh as an object called `name`."""
    bmesh.ops.triangulate(bm, faces=bm.faces)
    for face in bm.faces:
        face.smooth = True
    for edge in bm.edges:
        if len(edge.link_faces) == 2 and edge.calc_face_angle(0) > SMOOTH_ANGLE:
            edge.smooth = False
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


# Palette roles as the previews show them (ART.PAL in levelart/prelude.luau).
PALETTE = {
    "GymSteel": (70, 76, 90), "GymSteelLight": (150, 156, 170), "GymLine": (236, 232, 222),
    "GymPaint": (44, 58, 84), "GymWainscot": (108, 142, 136), "GymTimber": (146, 116, 86),
    "GymTimberDark": (98, 80, 64), "GymVinyl": (88, 103, 118), "GymVinylLight": (108, 122, 138),
    "GymDoor": (198, 196, 190), "GymDoorDark": (160, 160, 158), "GymLampShade": (96, 128, 122),
    "GymMatDark": (180, 168, 146), "Crystal": (196, 206, 232),
}

# The shapes below take Roblox-axis coordinates and an optional Matrix that
# places them. Each adds one closed piece, its faces turned outward for you.


def solids(*roles):
    """An empty mesh per role, for a prop made of several solids."""
    return {role: bmesh.new() for role in roles}


def finish_all(meshes):
    return {role: finish(bm, role) for role, bm in meshes.items()}


def _add(bm, rings, faces, matrix):
    """Add rings of Vectors as one piece; `faces` gets the piece and its vertex rings."""
    piece = bmesh.new()
    faces(piece, [[piece.verts.new(p) for p in ring] for ring in rings])
    _join(bm, piece, matrix)


def _join(bm, piece, matrix):
    bmesh.ops.recalc_face_normals(piece, faces=piece.faces)
    made = {}
    for v in piece.verts:
        p = matrix @ v.co if matrix else v.co
        made[v] = bm.verts.new(to_blender(*p))
    for f in piece.faces:
        bm.faces.new([made[v] for v in f.verts])
    piece.free()


def loft(bm, rings, matrix=None, closed=False):
    """Skin rings of equal length in order. Ends are capped, or joined to each
    other when `closed`."""
    def faces(piece, rows):
        pairs = list(zip(rows, rows[1:]))
        if closed:
            pairs.append((rows[-1], rows[0]))
        for low, high in pairs:
            for i in range(len(low)):
                j = (i + 1) % len(low)
                piece.faces.new((low[i], low[j], high[j], high[i]))
        if not closed:
            for end in (rows[0], rows[-1]):
                n = len(end)
                if n % 2:
                    piece.faces.new(end)
                    continue
                # Strips across, so a bent end stays clean.
                for i in range(n // 2 - 1):
                    piece.faces.new((end[i], end[i + 1], end[n - 2 - i], end[n - 1 - i]))
    _add(bm, rings, faces, matrix)


def spin(bm, profile, segments, matrix=None, closed=False, squash=1):
    """Revolve [(radius, y), ...] about Y, scaled by `squash` along Z. An open
    profile starts and ends on the axis or is capped flat; a `closed` one is a ring."""
    eps = 1e-6
    poles = {}
    rows = []
    for i, (r, y) in enumerate(profile):
        if r < eps:
            poles[i] = y
            rows.append(None)
        else:
            rows.append([Vector((r * math.cos(a), y, r * math.sin(a) * squash))
                         for a in (2 * math.pi * k / segments for k in range(segments))])

    piece = bmesh.new()
    verts = [[piece.verts.new((0, poles[i], 0))] if row is None else [piece.verts.new(p) for p in row]
             for i, row in enumerate(rows)]
    pairs = list(zip(verts, verts[1:]))
    if closed:
        pairs.append((verts[-1], verts[0]))
    for low, high in pairs:
        for i in range(segments):
            j = (i + 1) % segments
            if len(low) == 1:
                piece.faces.new((low[0], high[i], high[j]))
            elif len(high) == 1:
                piece.faces.new((low[i], low[j], high[0]))
            else:
                piece.faces.new((low[i], low[j], high[j], high[i]))
    if not closed:
        for end in (verts[0], verts[-1]):
            if len(end) > 1:
                piece.faces.new(end)
    _join(bm, piece, matrix)


def block(bm, x0, x1, y0, y1, z0, z1, bevel=0.06, segments=1, matrix=None):
    """A box with its edges broken: one segment for a crisp chamfer, more to round it."""
    piece = bmesh.new()
    bmesh.ops.create_cube(piece, size=1)
    for v in piece.verts:
        v.co = Vector(((x0 + x1) / 2 + v.co.x * (x1 - x0), (y0 + y1) / 2 + v.co.y * (y1 - y0),
                       (z0 + z1) / 2 + v.co.z * (z1 - z0)))
    if bevel > 0:
        bmesh.ops.bevel(piece, geom=piece.edges[:], offset=bevel, segments=segments,
                        profile=0.5, affect="EDGES")
    _join(bm, piece, matrix)


def pillow(bm, center, half, square=0.4, rows=8, columns=20, matrix=None):
    """A stuffed shape between an ellipsoid (square = 1) and a box (near 0)."""
    def power(v):
        return math.copysign(abs(v) ** square, v) if abs(v) > 1e-9 else 0.0
    c, h = Vector(center), Vector(half)
    place = (matrix or Matrix()) @ Matrix.Translation(c)
    rings = []
    for i in range(1, rows):
        tilt = math.pi * i / rows - math.pi / 2
        out, y = power(math.cos(tilt)), power(math.sin(tilt))
        rings.append([Vector((h.x * out * power(math.cos(a)), h.y * y, h.z * out * power(math.sin(a))))
                      for a in (2 * math.pi * (k + 0.5) / columns for k in range(columns))])

    def faces(piece, loops):
        for low, high in zip(loops, loops[1:]):
            for i in range(columns):
                j = (i + 1) % columns
                piece.faces.new((low[i], low[j], high[j], high[i]))
        for y, loop in ((-h.y, loops[0]), (h.y, loops[-1])):
            pole = piece.verts.new((0, y, 0))
            for i in range(columns):
                piece.faces.new((loop[i], loop[(i + 1) % columns], pole))
    _add(bm, rings, faces, place)


def sweep(bm, points, section, closed=False, up=None, twist=0, matrix=None):
    """Run a section along a path of Vectors. `section` is a radius with a side
    count, (r, n), or a list of (side, up) pairs. `up` fixes which way is up for
    a flat strap; without it the section follows the path without twisting."""
    if isinstance(section, tuple):
        r, n = section
        section = [(r * math.cos(2 * math.pi * k / n), r * math.sin(2 * math.pi * k / n)) for k in range(n)]
    count = len(points)
    rings, side = [], None
    for i, p in enumerate(points):
        if closed:
            tangent = points[(i + 1) % count] - points[i - 1]
        else:
            tangent = points[min(i + 1, count - 1)] - points[max(i - 1, 0)]
        tangent = tangent.normalized()
        if up is not None:
            side = tangent.cross(Vector(up)).normalized()
        elif side is None:
            side = tangent.cross(Vector((0, 1, 0) if abs(tangent.y) < 0.9 else (1, 0, 0))).normalized()
        else:
            side = (side - tangent * side.dot(tangent)).normalized()
        over = side.cross(tangent)
        a = twist * i
        s, o = side * math.cos(a) + over * math.sin(a), over * math.cos(a) - side * math.sin(a)
        rings.append([p + s * u + o * v for u, v in section])
    loft(bm, rings, matrix, closed)


def arc(center, a, b, start, stop, steps):
    """Points on the ellipse center + a cos + b sin, between two angles in degrees."""
    c, a, b = Vector(center), Vector(a), Vector(b)
    return [c + a * math.cos(t) + b * math.sin(t)
            for t in (math.radians(start + (stop - start) * i / steps) for i in range(steps + 1))]


def catmull(points, per_span=12):
    """A smooth curve through every point."""
    out = []
    pts = [points[0] * 2 - points[1]] + points + [points[-1] * 2 - points[-2]]
    for p0, p1, p2, p3 in zip(pts, pts[1:], pts[2:], pts[3:]):
        for s in range(per_span):
            t = s / per_span
            out.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    out.append(points[-1])
    return out


def curve(points, per_span=6):
    """`catmull` for plain (x, y, z) tuples."""
    return catmull([Vector(p) for p in points], per_span)


def resample(points, step):
    """The same path in equal steps of about `step`."""
    length = sum((b - a).length for a, b in zip(points, points[1:]))
    gap = length / round(length / step)
    out, carried = [points[0]], 0
    for a, b in zip(points, points[1:]):
        span = (b - a).length
        while carried + span >= gap - 1e-9 and len(out) <= round(length / step):
            a = a.lerp(b, (gap - carried) / span)
            span = (b - a).length
            carried = 0
            out.append(a)
        carried += span
    return out
