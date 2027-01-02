"""The Brain's shape, read from BrainBodyConstants.luau so it has one source.

Points are numpy vectors and frames are 4x4 matrices, both in Roblox axes.
"""
import math
import re
from pathlib import Path
from types import SimpleNamespace

import numpy as np

SOURCE = Path(__file__).resolve().parents[2] / "src/shared/Boss/BrainBodyConstants.luau"
ENTRY = re.compile(r"^\t([A-Z_]+)\s*=\s*(.+),\s*$")


class Frame(np.ndarray):
    """A CFrame: `*` composes, as in Luau."""

    def __mul__(self, other):
        return (np.asarray(self) @ np.asarray(other)).view(Frame)


def move(x, y, z):
    m = np.eye(4)
    m[:3, 3] = x, y, z
    return m.view(Frame)


def _turn(axis, angle):
    i, j = [(1, 2), (2, 0), (0, 1)][axis]
    m = np.eye(4)
    m[i, i] = m[j, j] = math.cos(angle)
    m[i, j], m[j, i] = -math.sin(angle), math.sin(angle)
    return m


def angles(x, y, z):
    return (_turn(0, x) @ _turn(1, y) @ _turn(2, z)).view(Frame)


def look_at(eye, target):
    """CFrame.lookAt: -Z points at the target, +Y stays up."""
    back = np.subtract(eye, target) / np.linalg.norm(np.subtract(eye, target))
    right = np.cross((0, 1, 0), back)
    right /= np.linalg.norm(right)
    m = np.eye(4)
    m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = right, np.cross(back, right), back, eye
    return m.view(Frame)


def _vector(*xyz):
    return np.array(xyz, dtype=float)


# The folds he wore before these meshes: bands of ellipsoids. They are gone from
# the game; `crown` and the "current" render still measure against them.
OLD_FOLDS = {
    "FOLD_BANDS": 10,
    "FOLD_SEGMENTS": 8,
    "FOLD_REACH": 0.93,
    "FOLD_WIGGLE_RADIANS": math.radians(11),
    "FOLD_WAVES": 2.5,
    "FOLD_PHASE_STEP": 1.7,
    "FOLD_THICKNESS": 1.45,
    "FOLD_TIP_THICKNESS": 0.5,
    "FOLD_OVERLAP": 1.9,
}


def _load():
    scope = {
        "math": SimpleNamespace(rad=math.radians, pi=math.pi),
        "Vector3": SimpleNamespace(new=_vector, one=np.ones(3)),
        "CFrame": SimpleNamespace(new=move, Angles=angles),
        "Color3": SimpleNamespace(fromRGB=lambda *rgb: rgb),
        "Enum": SimpleNamespace(Material=SimpleNamespace(Plastic="Plastic")),
    }
    values = {}
    for line in SOURCE.read_text(encoding="utf-8").splitlines():
        entry = ENTRY.match(line.split("--")[0].rstrip())
        if entry:
            values[entry[1]] = eval(entry[2], {"__builtins__": {}}, scope)
    return SimpleNamespace(**OLD_FOLDS, **values)


C = _load()


def mirrored(v, side):
    return np.array([v[0] * side, v[1], v[2]])


def crown(z):
    """How far the old folds stand out of the lobe at depth `z`."""
    t2 = np.clip((z / C.LOBE_RADII[2]) ** 2, 0, 1)
    tip = C.FOLD_TIP_THICKNESS
    return C.FOLD_THICKNESS / 2 * (tip + (1 - tip) * np.sqrt(1 - t2))
