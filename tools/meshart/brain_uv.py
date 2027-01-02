"""Where each bit of a brain lobe lies in its texture (0 to 1, V up).

A fold is rolled out flat as a strip, so its only seams are its edges, deep in
the creases. Long strips are cut up to pack well. The groove body takes a band
along the bottom. Mirrored corners share a spot, so both lobes use one image.
"""
import numpy as np

BODY_BAND = 0.1      # share of the texture's height the groove body gets
PIECE_LENGTH = 7.0   # studs: about the longest piece of a strip
GAP = 0.008          # between pieces, so neighbours do not bleed into each other
SHRINK = 0.98        # each try at packing is this much smaller


def body_uv(bm, side, radii):
    """Longitude and latitude about the lobe's long axis."""
    layer = bm.loops.layers.uv.verify()
    at = {}
    for v in bm.verts:
        x, y, z = np.array((v.co.x * side, v.co.z, -v.co.y)) / radii
        pole = np.hypot(x, y) < 1e-4
        at[v] = None if pole else np.arctan2(y, x) / (2 * np.pi) % 1, np.arccos(np.clip(-z, -1, 1)) / np.pi
    for face in bm.faces:
        around = [at[v][0] for v in face.verts if at[v][0] is not None]
        wraps = max(around) - min(around) > 0.5
        around = [u + 1 if wraps and u < 0.5 else u for u in around]
        for loop in face.loops:
            u, v = at[loop.vert]
            u = np.mean(around) if u is None else u + 1 if wraps and u < 0.5 else u
            loop[layer].uv = GAP + u * (1 - 2 * GAP), GAP + v * (BODY_BAND - 2 * GAP)


def _pack(sizes, scale):
    """Left-to-right shelves, tallest first. None if they do not fit."""
    spots, x, y, shelf = {}, GAP, BODY_BAND + GAP, 0
    for i in sorted(range(len(sizes)), key=lambda i: -sizes[i][1]):
        w, h = np.array(sizes[i]) * scale
        if x + w > 1 - GAP:
            x, y, shelf = GAP, y + shelf + GAP, 0
        if x + w > 1 - GAP or y + h > 1 - GAP:
            return None
        spots[i] = x, y
        x, shelf = x + w + GAP, max(shelf, h)
    return spots


def lay_out(folds, wide):
    """For each fold, a function (face, corner) -> UV. A fold's points are its
    rows of `wide` points, then its two tips (see brain_lobes.skin)."""
    strips, sizes = [], []
    for points in folds:
        rows = points[:-2].reshape(-1, wide, 3)
        middle = rows[:, wide // 2]
        steps = np.linalg.norm(np.diff(middle, axis=0), axis=1)
        tip = np.linalg.norm(points[-2] - middle[0]), np.linalg.norm(points[-1] - middle[-1])
        run = tip[0] + np.concatenate([[0], np.cumsum(steps)])
        across = np.linalg.norm(np.diff(rows, axis=1), axis=2).max(axis=0)
        over = np.concatenate([[0], np.cumsum(across)])
        pieces = max(round(run[-1] / PIECE_LENGTH), 1)
        cuts = np.linspace(0, len(rows) - 1, pieces + 1).round().astype(int)
        spans = []
        for k in range(pieces):
            start = 0 if k == 0 else run[cuts[k]]
            end = run[-1] + tip[1] if k == pieces - 1 else run[cuts[k + 1]]
            spans.append((start, len(sizes)))
            sizes.append((end - start, over[-1]))
        strips.append((run, over, tip[1], cuts, spans))

    scale = 1.0
    while (spots := _pack(sizes, scale)) is None:
        scale *= SHRINK

    def mapper(strip):
        run, over, last_tip, cuts, spans = strip
        rows = len(run)

        def uv(face, corner):
            first_row = min(i // wide for i in face if i < rows * wide)
            if rows * wide + 1 in face:
                first_row = rows - 1
            piece = min(np.searchsorted(cuts, first_row, side="right") - 1, len(spans) - 1)
            start, spot = spans[piece]
            if corner < rows * wide:
                along, side = run[corner // wide], over[corner % wide]
            else:
                along, side = (0 if corner == rows * wide else run[-1] + last_tip), over[-1] / 2
            return spots[spot][0] + (along - start) * scale, spots[spot][1] + side * scale
        return uv

    return [mapper(s) for s in strips]
