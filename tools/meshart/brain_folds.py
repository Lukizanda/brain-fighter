"""Where the Brain's folds run: short lines over the lobe that grow, push each
other apart and meander until they fill it, the way a real cortex packs itself.

    python tools/meshart/brain_folds.py

grows them again into brain_paths.json, which is what the build reads: the
growth is chaotic, so another numpy could draw another brain from this seed.

Each line is an (n, 3) array of points on the lobe's ellipsoid, in the lobe's
frame (right lobe: +X is the outer side).
"""
import json
from pathlib import Path

import numpy as np

from brain_constants import C

try:
    from scipy.spatial import cKDTree  # only for growing
except ImportError:  # Blender's Python, which only loads
    cKDTree = None

PATHS = Path(__file__).with_name("brain_paths.json")
DECIMALS = 4

SEED = 32
# Studs between the middles of neighbouring folds: chunkier = fewer, fatter.
# It drifts by SPACING_DRIFT over the lobe, so folds are not all one width.
SPACING = 1.16
SPACING_DRIFT = 0.14
DRIFT_LENGTH = 1.1  # studs per radian of the drift

# One fold is laid by hand and stays put: round the rim of the inner side, its
# back just over the middle plane, so the two lobes meet all the way round and
# the core never shows through. Its ends meet where the cerebellum hides them.
RIM_X = -1.9
RIM_WAVE, RIM_WAVES = 0.1, 5
RIM_START = np.radians(-50)  # from straight back (+Z) towards the top (+Y)
RIM_GAP = np.radians(14)

# The rest start as short lines, as far from each other as they can be and
# each pointing its own way, so no run has the lobe to itself.
LINES = 15
START_LENGTH = 1.6
CLEAR_OF_RIM = 0.9   # studs

STEP = 0.25          # studs between points
GROW_ROUNDS = 150
RESAMPLE_EVERY = 6   # seldom, because each resampling trims the bends a little
SETTLE_ROUNDS = 220
GROWTH = 1.3         # how much longer each link wants to be while growing
JITTER = 0.012       # studs a round, so a straight line buckles somewhere
FILL = 1.08          # line length to stop at, as a share of area / spacing
SPRING = 0.3
REPEL = 0.16
STIFFNESS = 0.19
# Points this near along their own line do not repel each other.
SELF_REACH = 1.45
# A spot farther than this from every line (in spacings) gets a short fold of
# its own, so a groove is a crease and never a gap.
HOLE = 0.78
PLUG_LENGTH = 0.8    # studs
MAX_PLUGS = 14
PLUG_ROUNDS = 60
# A line shorter than this can curl up into a knot, so it is laid straight.
CURL_LENGTH = 2.4    # studs

SPOTS = 4000
COLOURINGS = 200


def project(p):
    """Onto the ellipsoid, straight out from its centre."""
    return p / np.linalg.norm(p / C.LOBE_RADII, axis=-1, keepdims=True)


def normal(p):
    n = p / C.LOBE_RADII**2
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def _area():
    p = 1.6075  # Knud Thomsen's approximation
    a, b, c = C.LOBE_RADII**p
    return 4 * np.pi * ((a * b + a * c + b * c) / 3) ** (1 / p)


def _spots():
    """Points spread evenly over the lobe."""
    i = np.arange(SPOTS) + 0.5
    y, a = 1 - 2 * i / SPOTS, np.pi * (1 + 5**0.5) * i
    r = np.sqrt(1 - y * y)
    return np.stack([r * np.cos(a), y, r * np.sin(a)], axis=1) * C.LOBE_RADII


def _distance(spots, points):
    return cKDTree(points).query(spots)[0]


def resample(line, step, bend_density=0):
    """Points close to `step` apart, ends kept; `bend_density` packs more of
    them into bends (extra per radian turned, as studs of line)."""
    along = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    if bend_density:
        link = np.diff(line, axis=0)
        link /= np.linalg.norm(link, axis=1, keepdims=True)
        turn = np.arccos(np.clip((link[1:] * link[:-1]).sum(axis=1), -1, 1))
        along += bend_density * np.concatenate([[0], np.cumsum(turn), [turn.sum()]])
    count = max(int(round(along[-1] / step)) + 1, 3)
    at = np.linspace(0, along[-1], count)
    return project(np.stack([np.interp(at, along, line[:, k]) for k in range(3)], axis=1))


def _rim():
    a = RIM_START + np.linspace(0, 2 * np.pi - RIM_GAP, 120)
    x = (RIM_X + RIM_WAVE * np.sin(RIM_WAVES * a)) / C.LOBE_RADII[0]
    ring = np.sqrt(1 - x * x)
    return resample(np.stack([x, ring * np.sin(a), ring * np.cos(a)], axis=1) * C.LOBE_RADII, STEP)


def _short(rng, middle, length):
    sideways = np.cross(normal(middle), rng.normal(size=3))
    sideways /= np.linalg.norm(sideways)
    return resample(project(middle + np.linspace(-length / 2, length / 2, 9)[:, None] * sideways), STEP)


def _start(rng):
    lines = [_rim()]
    spots = _spots()
    away = _distance(spots, lines[0])
    free = away > CLEAR_OF_RIM
    for _ in range(LINES):
        # Near-farthest and not the farthest, so that seeds differ.
        best = np.flatnonzero(free & (away > 0.9 * away[free].max()))
        middle = spots[rng.choice(best)]
        lines.append(_short(rng, middle, START_LENGTH))
        away = np.minimum(away, np.linalg.norm(spots - middle, axis=1))
    return lines


def _length(lines):
    return sum(np.linalg.norm(np.diff(l, axis=0), axis=1).sum() for l in lines)


def _spacing(p):
    return SPACING * (1 + SPACING_DRIFT * np.sin(p / DRIFT_LENGTH + (0, 1, 2)).sum(axis=1) / np.sqrt(3))


def _relax(lines, rest):
    owner = np.concatenate([np.full(len(l), i) for i, l in enumerate(lines)])
    index = np.concatenate([np.arange(len(l)) for l in lines])
    p = np.concatenate(lines)
    room = _spacing(p)
    i, j = cKDTree(p).query_pairs(room.max(), output_type="ndarray").T
    apart = (owner[i] != owner[j]) | (np.abs(index[i] - index[j]) * STEP >= SELF_REACH * SPACING)
    i, j = i[apart], j[apart]
    delta = p[i] - p[j]
    dist = np.maximum(np.linalg.norm(delta, axis=1), 1e-6)
    push = REPEL * np.maximum(1 - dist / ((room[i] + room[j]) / 2), 0) / dist
    force = np.stack([np.bincount(i, push * d, len(p)) - np.bincount(j, push * d, len(p)) for d in delta.T], axis=1)

    out, at = [lines[0]], len(lines[0])  # the rim stays where it was laid
    for line in lines[1:]:
        f = force[at:at + len(line)].copy()
        at += len(line)
        link = np.diff(line, axis=0)
        size = np.linalg.norm(link, axis=1, keepdims=True)
        pull = SPRING * (size - rest) * link / size
        f[:-1] += pull
        f[1:] -= pull
        bend = np.zeros_like(line)
        bend[1:-1] = (line[:-2] + line[2:]) / 2 - line[1:-1]
        smooth = np.zeros_like(line)  # fourth order: keeps bends round without shrinking them
        smooth[1:-1] = bend[1:-1] - (bend[:-2] + bend[2:]) / 2
        out.append(project(line + f + STIFFNESS * smooth))
    return out


def _settle(lines, rounds):
    for _ in range(rounds):
        lines = _relax(lines, STEP)
    return [lines[0]] + [resample(l, STEP) for l in lines[1:]]


def _plug(rng, lines):
    """Puts a short fold in the widest gap, lets the rest make way, repeats."""
    spots = _spots()
    for _ in range(MAX_PLUGS):
        away = _distance(spots, np.concatenate(lines)) / _spacing(spots)
        if away.max() < HOLE:
            break
        lines = _settle(lines + [_short(rng, spots[away.argmax()], PLUG_LENGTH)], PLUG_ROUNDS)
    return lines


def _uncurl(line):
    """A short line as the straight run between its two farthest points."""
    if _length([line]) > CURL_LENGTH:
        return line
    apart = np.linalg.norm(line[:, None] - line[None], axis=2)
    a, b = np.unravel_index(apart.argmax(), apart.shape)
    return resample(project(line[a] + np.linspace(0, 1, 9)[:, None] * (line[b] - line[a])), STEP)


def _two_shades(rng, lines):
    """Splits the lines so that neighbours differ along as much of them as can be."""
    touch = np.array([[(_distance(a, b) < 1.3 * SPACING).sum() for b in lines] for a in lines], dtype=float)
    touch += touch.T
    np.fill_diagonal(touch, 0)
    best, best_side = -1, None
    for _ in range(COLOURINGS):
        side = rng.choice((-1, 1), len(lines))
        while True:
            gain = side * (touch @ side)
            if gain.max() <= 0:
                break
            side[gain.argmax()] *= -1
        cut = touch[side[:, None] != side[None]].sum()
        if cut > best:
            best, best_side = cut, side * side[0]
    return best_side > 0


def grow(seed=SEED):
    """(darker lines, lighter lines); the rim is the first of the darker."""
    rng = np.random.default_rng(seed)
    lines = _start(rng)
    goal = FILL * _area() / SPACING
    for _ in range(GROW_ROUNDS):
        if _length(lines) > goal:
            break
        lines = [lines[0]] + [l + rng.normal(0, JITTER, l.shape) for l in lines[1:]]
        for _ in range(RESAMPLE_EVERY):
            lines = _relax(lines, STEP * GROWTH)
        lines = [lines[0]] + [resample(l, STEP) for l in lines[1:]]
    lines = [_uncurl(l) for l in _settle(lines, SETTLE_ROUNDS)]
    lines = [_uncurl(l) for l in _settle(_plug(rng, lines), SETTLE_ROUNDS)]
    dark = _two_shades(rng, lines)
    return [l for l, d in zip(lines, dark) if d], [l for l, d in zip(lines, dark) if not d]


def save(shades, path=PATHS):
    lists = [[np.round(line, DECIMALS).tolist() for line in lines] for lines in shades]
    path.write_text(json.dumps(dict(zip(("dark", "light"), lists)), separators=(",", ":")) + "\n")


def load(path=PATHS):
    paths = json.loads(Path(path).read_text())
    return [[np.array(line) for line in paths[shade]] for shade in ("dark", "light")]


if __name__ == "__main__":
    save(grow())
