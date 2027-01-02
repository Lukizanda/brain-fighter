"""Sharpened end of the pit pencils (levelart/gym/dress/hazards.luau `sharpened`).

Only the end is a mesh: shaft lengths vary, so the shaft and collar stay parts.
Authored for a REF_WIDTH shaft; scale every axis by width / REF_WIDTH. Origin is
the middle of the cone's base.
"""
import bmesh

from meshkit import finish, lathe

MAX_TRIS = 250
PREVIEW_RGB = {"Fang": (206, 200, 188), "GymSteel": (70, 76, 90)}

REF_WIDTH = 3.5  # middle of PENCIL_W
# The primitive version's numbers, so the two share a silhouette.
CONE_PER_WIDTH = 1.25
POINT_SHARE, POINT_COVER = 0.38, 1.14

SIDES = 8
# Corners out to the shaft's width: an octagon of the pyramid's width looks thin.
BASE_R = REF_WIDTH / 2
CONE_H = REF_WIDTH * CONE_PER_WIDTH
POINT_BASE_Y = CONE_H * (1 - POINT_SHARE)
TOP_Y = POINT_BASE_Y + CONE_H * POINT_SHARE * POINT_COVER
NECK_R = BASE_R * (1 - POINT_BASE_Y / TOP_Y)
# A short upright heel: the paint-side lip a sharpener leaves.
HEEL_H = 0.22
POINT_PROUD = 1.04  # graphite over wood, so the joint never shows a crack


def faceted(bm, name):
    obj = finish(bm, name)
    for edge in obj.data.edges:
        edge.use_edge_sharp = True
    for poly in obj.data.polygons:
        poly.use_smooth = False
    return obj


def build():
    wood = bmesh.new()
    lathe(wood, [(BASE_R, 0), (BASE_R, HEEL_H), (NECK_R, POINT_BASE_Y)], SIDES)
    graphite = bmesh.new()
    lathe(graphite, [(NECK_R * POINT_PROUD, POINT_BASE_Y), (0, TOP_Y)], SIDES)
    return {"Fang": faceted(wood, "Fang"), "GymSteel": faceted(graphite, "GymSteel")}
