"""Ice events for the spell VFX overhaul (Phase 15) and the duel variants.

User, 2026-12-25, on whether to ask before building these: "you don't need
to ask me, just do your best based on my taste so far". So these are the
director's picks, none heard by the user. All five are world layer: physical,
noise-led, no melody (AudioDirection rules 2 and 3, "an attack, not a chime").

  status_melt     ice melting off a rig that cast red: a dry crack, then steam
  projectile_ice  Frost Nip's shot in flight (duels): thin cold air, a few ticks
  shield_shove    Shield's shockwave (duels): air pressed outward, a glass edge
  impact_stasis   Stasis lands: a strike, the casing closing, a low thunk
  ice_shatter     a freeze ends: brittle and dry, pieces falling

Three things break like glass in this game. They are kept apart like this:
  shield_break  an air release (a low whumpf) under the crack
  ice_shatter   dry: no low end, no hiss
  status_melt   hiss: steam after the crack

    python tools/sfx/render.py --lane ice
"""

from __future__ import annotations

import numpy as np

import synth as s
import ym
from cues import lane_colour as colour
from cues import lane_fire as fire
from cues import lane_nature as nature
from cues import pilot_md as base  # read-only: patches and helpers

LANE = {"id": "ice", "label": "Ice events: melt, shot, shockwave, Stasis, shatter"}

TAKES = [
    {"id": "pick", "label": "Director's pick"},
]

F = nature.F
norm = nature.norm
dac = nature.dac
chip = nature.chip
GLASS_BAND = nature.GLASS_BAND
GLASS_RATE = nature.GLASS_RATE
STONE_RATE = nature.STONE_RATE
AIR_RATE = nature.AIR_RATE

WIDE_CRACK_BAND = (1500.0, 7500.0)
STEAM_BAND = (1500.0, 7000.0)         # reaches down far enough for a phone speaker
COLD_AIR_HZ = (4200.0, 5200.0)     # the shot's air: high and steady, where fire's sweeps down low
COLD_BODY_BAND = (1100.0, 2000.0)  # a thinner layer under it, so a phone speaker carries the shot
SHOVE_RUSH_HZ = (500.0, 2600.0)    # the shockwave's air opens upward as the ring spreads
SHATTER_FLOOR_HZ = 300.0

MELT_SEC = 0.5
FLIGHT_SEC = 1.2
SHOVE_SEC = 0.6
STASIS_SEC = 0.9
STASIS_CLOSE_SEC = 0.3             # the casing closes this long after the strike
SHATTER_SEC = 0.45

BODY_GAIN = 0.8
FROST_BED_GAIN = 0.5
STASIS_STAMP_GAIN = 0.7            # as the coloured hits (lane_hits.HIT_STAMP_GAIN)


def melt() -> np.ndarray:
    """A dry crack as the ice lets go, two chips, then steam hissing off."""
    crack = dac(nature.snap(0.04, WIDE_CRACK_BAND, 2101, half_life=0.006), GLASS_RATE)
    chips = dac(nature.grains(0.14, 45.0, GLASS_BAND, 2102, length=(0.002, 0.005),
                              level=lambda p: 1.0 - 0.6 * p), GLASS_RATE) * 0.3
    steam = norm(s.bandpass(s.noise(MELT_SEC, 2103), *STEAM_BAND)) * nature.swell_env(MELT_SEC, 0.05, 0.09, power=1.5)
    steam = steam * (0.7 + 0.3 * base.breath(MELT_SEC, 18.0, 2104)[: len(steam)])
    return chip(MELT_SEC + 0.05, crack, (chips, 0.02), (dac(steam, GLASS_RATE) * 0.42, 0.02))


def flight() -> np.ndarray:
    """Thin cold air going past, fluttering unevenly, with sparse glass
    ticks. No pitch and no downward sweep (that is fire's flight)."""
    centre = s.glide(COLD_AIR_HZ[0], COLD_AIR_HZ[1], FLIGHT_SEC)
    rush = norm(s.swept_bandpass(s.noise(FLIGHT_SEC, 2201), centre, q=1.8))
    shape = nature.swell_env(FLIGHT_SEC, 0.04, 0.45, power=1.3)
    flutter = 0.55 + 0.45 * base.breath(FLIGHT_SEC, 9.0, 2202)[: len(rush)]
    ticks = nature.grains(FLIGHT_SEC * 0.8, 9.0, GLASS_BAND, 2203, length=(0.002, 0.004),
                          level=lambda p: 1.0 - 0.7 * p)
    body = norm(s.bandpass(s.noise(FLIGHT_SEC, 2204), *COLD_BODY_BAND)) * shape * flutter
    return chip(FLIGHT_SEC + 0.05, dac(rush * shape * flutter, GLASS_RATE), dac(body, GLASS_RATE) * 0.5,
                (dac(ticks, GLASS_RATE) * 0.25, 0.03))


def shove() -> np.ndarray:
    """The push at 0 s: a glass crack on a short muffled thump, then air
    rushing outward, its band opening upward as the ring spreads, with a
    sheen of glass behind it. Brighter and airier than the shield breaking,
    which is a low whumpf."""
    crack = dac(nature.snap(0.04, GLASS_BAND, 2301, half_life=0.006), GLASS_RATE)
    push = dac(nature.thud(0.2, cut_hz=900.0, half_life=0.025, sub=0.1, start_hz=160.0, end_hz=80.0,
                           seed=2302, drive=1.4), STONE_RATE) * 0.6
    centre = s.glide(SHOVE_RUSH_HZ[0], SHOVE_RUSH_HZ[1], SHOVE_SEC, curve=0.6)
    rush = norm(s.swept_bandpass(s.noise(SHOVE_SEC, 2303), centre, q=1.0)) * nature.swell_env(SHOVE_SEC, 0.012, 0.1, power=1.2)
    sheen = dac(nature.grains(0.4, 60.0, GLASS_BAND, 2304, length=(0.002, 0.004),
                              level=lambda p: (1.0 - p) ** 1.5), GLASS_RATE) * 0.25
    return chip(SHOVE_SEC + 0.05, crack, push, dac(rush, GLASS_RATE) * 0.7, (sheen, 0.03))


def stasis_hit() -> np.ndarray:
    """Blue's two glass ticks on a hard, low, out-of-key ice strike; the
    casing crackling shut round the target; a low thunk as it closes at
    0.3 s, under the strike; a short groan as it settles."""
    strike = base.ice_hit(nature.LOW_ICE_HZ)
    crack = dac(nature.snap(0.05, WIDE_CRACK_BAND, 2401, half_life=0.008), GLASS_RATE) * 0.6
    closing = dac(nature.grains(STASIS_CLOSE_SEC, 80.0, GLASS_BAND, 2402, length=(0.002, 0.005),
                                density=lambda p: 0.8 + 2.5 * p ** 2, level=lambda p: 0.4 + 0.6 * p),
                  GLASS_RATE) * 1.6
    # A bed of frost under the grains, rising, so the gap before the thunk
    # is never silence (two events with nothing between read as two sounds).
    frost = norm(s.bandpass(s.noise(STASIS_CLOSE_SEC, 2404), *GLASS_BAND)) * s.ramp(0.3, 1.0, STASIS_CLOSE_SEC)
    closing = ym.place(len(closing), closing, dac(frost, GLASS_RATE) * FROST_BED_GAIN)
    thunk = nature.ice_boom(2403) * 0.5
    settle_sec = STASIS_SEC - STASIS_CLOSE_SEC - 0.1
    settle = dac(nature.groan(settle_sec, 2405, rate=(45.0, 20.0), level=lambda p: (1.0 - p) ** 1.5), STONE_RATE) * 0.3
    body = norm(chip(STASIS_SEC + 0.05, strike, crack, (closing, 0.03), (thunk, STASIS_CLOSE_SEC),
                     (settle, STASIS_CLOSE_SEC + 0.05)))
    stamp = colour.STAMPS["blue"]()
    return colour.place(STASIS_SEC + 0.05, (body, BODY_GAIN, 0.0), (stamp, STASIS_STAMP_GAIN, 0.0))


def shatter() -> np.ndarray:
    """Brittle and dry: one wide crack, then small pieces falling and
    thinning out. No low end and no hiss."""
    crack = dac(nature.snap(0.05, (900.0, 7500.0), 2501, half_life=0.007), GLASS_RATE)
    crack2 = dac(nature.snap(0.03, GLASS_BAND, 2502, half_life=0.004), GLASS_RATE) * 0.55
    pieces = dac(nature.grains(0.38, 70.0, GLASS_BAND, 2503, length=(0.002, 0.006),
                               density=lambda p: 1.6 * (1.0 - p) + 0.15, level=lambda p: (1.0 - p) ** 1.3),
                 GLASS_RATE) * 1.2
    fall = base.dac_crackle(0.3, 70.0, seed=2504) * base.ICE_CRACKLE_GAIN * 0.8
    x = chip(SHATTER_SEC + 0.05, crack, (crack2, 0.035), (pieces, 0.02), (fall, 2 * F))
    return s.highpass(x, SHATTER_FLOOR_HZ)


# --- Demos (not uploaded) ----------------------------------------------------

DEMO_GAP_SEC = 0.5
STASIS_HOLD_SEC = 1.0      # shortened from the 2.5 s duel freeze


def _row(*parts) -> np.ndarray:
    gap = np.zeros(s.n_samples(DEMO_GAP_SEC))
    out = []
    for p in parts:
        out += [norm(p), gap]
    return np.concatenate(out)


def demo_breaks() -> np.ndarray:
    """Shield break, ice shatter, melt: the three glass breaks in a row."""
    return _row(nature.ward_break(), shatter(), melt())


def demo_flights() -> np.ndarray:
    """Firebolt's flight, then the ice shot's."""
    return _row(fire.CUES[fire.CHOSEN["projectile_red_t1"]]["projectile_red_t1"](), flight())


def demo_stasis() -> np.ndarray:
    """Stasis lands, holds, shatters."""
    hit = norm(stasis_hit())
    end = norm(shatter())
    total = STASIS_SEC + STASIS_HOLD_SEC + SHATTER_SEC + 0.2
    return colour.place(total, (hit, 1.0, 0.0), (end, 0.8, STASIS_SEC + STASIS_HOLD_SEC))


def demo_frost_hits() -> np.ndarray:
    """The freeze hit (Frost Nip), then the Stasis hit."""
    from cues import lane_hits
    return _row(lane_hits.coloured_hit("impact_freeze"), stasis_hit())


def _cue(cid, label, group, note_text, **extra):
    return {"id": cid, "label": label, "group": group, "band": "gameplay", "note": note_text, **extra}


NEW = "New ice events (director's picks, unheard)"
DEMO = "In context (demos, not uploaded)"

SHEET = [
    _cue("status_melt", "Ice melts off (a frozen or chilled rig casts red)", NEW,
         "World layer. Plays under the red cast, so short and high: a dry crack, then steam."),
    _cue("projectile_ice", "Frost Nip's shot in flight (duels)", NEW,
         "World layer. Quiet, cut when the shot lands. Thin cold air and glass ticks; must not be fire's whoosh."),
    _cue("shield_shove", "Shield's shockwave (duels)", NEW,
         "World layer. The push is at 0 s. Air pressed outward with a glass edge; not the boss's slam."),
    _cue("impact_stasis", "Stasis lands (the crystal casing)", NEW,
         "World layer. Heavier than the freeze hit: strike at 0 s, the casing closes with a thunk at 0.3 s."),
    _cue("ice_shatter", "A freeze ends (ice shatters)", NEW,
         "World layer. Dry and brittle, pieces falling. No air release (shield break) and no hiss (melt)."),
    _cue("demo_breaks", "Shield break, then ice shatter, then melt", DEMO,
         "Can you tell the three apart?", demo=True),
    _cue("demo_flights", "Firebolt in flight, then the ice shot", DEMO, "Fire against ice.", demo=True),
    _cue("demo_frost_hits", "Freeze hit, then Stasis hit", DEMO, "Is Stasis clearly the bigger one?", demo=True),
    _cue("demo_stasis", "Stasis lands, holds, shatters", DEMO, "The hold is shortened to 1 s.", demo=True),
]

CUES: dict[str, dict] = {
    "pick": {
        "status_melt": melt,
        "projectile_ice": flight,
        "shield_shove": shove,
        "impact_stasis": stasis_hit,
        "ice_shatter": shatter,
        "demo_breaks": demo_breaks,
        "demo_flights": demo_flights,
        "demo_frost_hits": demo_frost_hits,
        "demo_stasis": demo_stasis,
    },
}

# Director's picks on the user's go-ahead (2026-12-25); unheard.
CHOSEN = {cue: "pick" for cue in ("status_melt", "projectile_ice", "shield_shove", "impact_stasis", "ice_shatter")}
