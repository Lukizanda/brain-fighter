"""Coloured hits: the colour signatures of the casts, carried onto the hits.

User, 2026-12-17: "let's just build with your recommendations right now based
on my preferences, we can tweak as we play test". The director's picks, none
heard by the user:

  impact_damage  red    the spark-and-whump opening and the low tilt
  impact_freeze  blue   the two glass ticks and the high tilt
  impact_heal    green  the bell and shimmer the user picked for green casts
                        ("a magical twinkle sound, like chimes or bells")

Unlike the casts, the hit's own start is NOT held down under the signature:
an impact needs its peak (AudioDirection: "no distinct boom").

  now   as shipped, for comparison
  pick  with the colour

    python tools/sfx/render.py --lane hits
"""

from __future__ import annotations

import importlib
import json

import numpy as np

from cues import lane_colour as colour
from cues import lane_green as green
from kit import SAMPLE_RATE

LANE = {"id": "hits", "label": "Coloured hits"}

TAKES = [
    {"id": "now", "label": "As shipped"},
    {"id": "pick", "label": "With the colour"},
]

# cue id -> (colour, label, upload name)
HITS = {
    "impact_damage": ("red", "Damage hit", "BF_Red_Damage_Hit"),
    "impact_freeze": ("blue", "Freeze hit", "BF_Blue_Freeze_Hit"),
    "impact_heal": ("green", "Heal hit", "BF_Green_Heal_Hit"),
}
# The builders behind the shipped hits (chosen.json may by now point here).
SHIPPED_SOURCE = {
    "impact_damage": ("fire", "b"),
    "impact_freeze": ("nature", "b"),
    "impact_heal": ("nature", "a"),
}
SHIPPED = {
    cue: importlib.import_module(f"cues.lane_{lane}").CUES[take][cue]
    for cue, (lane, take) in SHIPPED_SOURCE.items()
}

norm = colour.norm
place = colour.place

# Under the casts' 0.9: a hit already has its own strike.
HIT_STAMP_GAIN = 0.7
HEAL_SHIMMER_GAIN = 0.8
HEAL_SHIMMER_SEED = 6500


def coloured_hit(cue_id: str) -> np.ndarray:
    hue = HITS[cue_id][0]
    shipped = norm(SHIPPED[cue_id]())
    body = norm(colour.tilt(shipped, hue))
    if hue == "green":
        top, gain = green.shimmer(shipped, HEAL_SHIMMER_SEED), HEAL_SHIMMER_GAIN
    else:
        top, gain = colour.STAMPS[hue](), HIT_STAMP_GAIN
    total = max(len(body), len(top)) / SAMPLE_RATE
    return place(total, (body, colour.BODY_GAIN, 0.0), (top, gain, 0.0))


def _cue(cid, label, note_text):
    return {"id": cid, "label": label, "group": "Hits", "band": "gameplay", "note": note_text}


SHEET = [
    _cue("impact_damage", "Damage hit (Firebolt, boss volley, Wizard bolt)", "Red: spark and low whump on the strike."),
    _cue("impact_freeze", "Freeze hit (Frost Nip, Stasis)", "Blue: two glass ticks on the strike."),
    _cue("impact_heal", "Heal hit (Mend, Sanctuary)", "Green: a bell, then twinkles through and past the landing."),
]

CUES: dict[str, dict] = {
    "now": dict(SHIPPED),
    "pick": {cue: (lambda c=cue: coloured_hit(c)) for cue in HITS},
}

# Director's picks on the user's go-ahead (2026-12-17); unheard.
CHOSEN = {cue: "pick" for cue in HITS}
