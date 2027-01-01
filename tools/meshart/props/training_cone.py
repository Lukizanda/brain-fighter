"""Training cone: same footprint and height as ART.cone in levelart/prelude.luau."""
import bmesh

from meshkit import finish, lathe, rounded_plate

MAX_TRIS = 500
# Preview only: the game takes its colours from ART.PAL.
PREVIEW_RGB = {"GymCone": (226, 104, 36), "GymLine": (236, 232, 222)}
SEGMENTS = 20
CORNER_SEGMENTS = 3

BASE_HALF, BASE_CORNER = 0.84, 0.2
BASE_TOP, BASE_BEVEL = 0.2, 0.06

# Outside of the body, bottom to top: a flared foot, then a straight taper.
FOOT = [(0.70, BASE_TOP), (0.61, 0.27), (0.56, 0.38)]
BAND_LOW = (0.408, 1.0)
BAND_HIGH = (0.284, 1.54)
# Rolled rim, then down inside: a real cone is open at the top.
RIM = [(0.145, 2.14), (0.15, 2.2), (0.125, 2.24), (0.09, 2.22), (0.08, 2.02), (0, 2.02)]


def build():
    orange = bmesh.new()
    rounded_plate(orange, [
        (BASE_HALF, BASE_CORNER, 0),
        (BASE_HALF, BASE_CORNER, BASE_TOP - BASE_BEVEL),
        (BASE_HALF - BASE_BEVEL, BASE_CORNER - BASE_BEVEL, BASE_TOP),
    ], CORNER_SEGMENTS)
    lathe(orange, FOOT + [BAND_LOW], SEGMENTS)
    lathe(orange, [BAND_HIGH] + RIM, SEGMENTS)

    white = bmesh.new()
    lathe(white, [BAND_LOW, BAND_HIGH], SEGMENTS)
    return {"GymCone": finish(orange, "GymCone"), "GymLine": finish(white, "GymLine")}
