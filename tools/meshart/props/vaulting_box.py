"""A four-tier vaulting box along X, 9.2 by 4.4 at the foot, 6.1 tall. GymVinyl
is the padded top."""
from mathutils import Vector

from meshkit import PALETTE as PREVIEW_RGB, block, finish_all, loft, solids

MAX_TRIS = 1900
TIERS = 4
TIER_H = 1.27


def half_at(y):
    """Half width and depth of the sloping sides at a height."""
    t = y / (TIERS * TIER_H)
    return 4.6 - 1.2 * t, 2.2 - 0.55 * t


def frame(y, inset):
    hx, hz = half_at(y)
    hx, hz = hx - inset, hz - inset
    c = 0.12
    return [Vector(p) for p in ((hx - c, y, hz), (-hx + c, y, hz), (-hx, y, hz - c), (-hx, y, -hz + c),
                                (-hx + c, y, -hz), (hx - c, y, -hz), (hx, y, -hz + c), (hx, y, hz - c))]


def build():
    m = solids("GymTimber", "GymTimberDark", "GymVinyl", "GymLine")
    wood, dark, pad, line = (m[r] for r in m)
    for i in range(TIERS):
        y0, y1 = i * TIER_H, (i + 1) * TIER_H
        loft(wood, [frame(y0 + 0.03, 0.08), frame(y0 + 0.1, 0), frame(y1 - 0.1, 0), frame(y1 - 0.03, 0.08)])
        if i:
            loft(dark, [frame(y0 - 0.06, 0.12), frame(y0 + 0.06, 0.12)])
        # hand holes, front and back, and one in each end
        mid = (y0 + y1) / 2
        hx, hz = half_at(mid)
        for s in (-1, 1):
            for x in (-2, 2):
                block(dark, x - 0.5, x + 0.5, mid - 0.16, mid + 0.16, s * hz - 0.07, s * hz + 0.07, 0.065)
            block(dark, s * hx - 0.1, s * hx + 0.1, mid - 0.16, mid + 0.16, -0.5, 0.5, 0.065)
    hx, hz = half_at(TIERS * TIER_H)
    y = TIERS * TIER_H - 0.04
    block(pad, -hx - 0.12, hx + 0.12, y, 6.1, -hz - 0.12, hz + 0.12, 0.36, 4)
    for s in (-1, 1):
        for x in (-1.9, 1.9):
            block(line, x - 0.3, x + 0.3, 5.3, 5.42, s * (hz + 0.12) - 0.03, s * (hz + 0.12) + 0.03, 0.02)
    return finish_all(m)
