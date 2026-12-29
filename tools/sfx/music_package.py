#!/usr/bin/env python3
"""Build the upload file for an approved song.

    python tools/sfx/music_package.py lobby  -> build/sfx/upload/BF_Music_Lobby.wav

The file is the loop with PAD_SEC of itself on each side: the loop's end before
it and its start after it. The game loops the middle (AudioPlayer.LoopRegion),
so any silence or smear Roblox's re-encoding adds at the file's edges is never
played, and a loop point that lands slightly early or late still meets
matching sound.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

import numpy as np
from scipy.io import wavfile

MUSIC = Path("build/sfx/music")
OUT = Path("build/sfx/upload")
APPROVED = Path(__file__).parent / "music" / "approved.json"
NAMES = {"lobby": "BF_Music_Lobby", "boss": "BF_Music_Boss", "versus": "BF_Music_Versus"}
PAD_SEC = 1.0
MAX_BYTES = 20_000_000    # Roblox's per-file limit


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("song", choices=NAMES)
    song = parser.parse_args().song
    source = MUSIC / f"{song}.wav"
    approved = json.loads(APPROVED.read_text(encoding="utf-8"))["songs"].get(song)
    if not approved or hashlib.sha256(source.read_bytes()).hexdigest() != approved["sha256"]:
        print(f"FAIL {song}: not the render the user approved")
        return 1
    rate, x = wavfile.read(source)
    pad = int(PAD_SEC * rate)
    OUT.mkdir(parents=True, exist_ok=True)
    path = OUT / f"{NAMES[song]}.wav"
    wavfile.write(path, rate, np.concatenate([x[-pad:], x, x[:pad]]))
    size = path.stat().st_size
    if size >= MAX_BYTES:
        print(f"FAIL {path}: {size} bytes")
        return 1
    print(f"ok {path.resolve()}: {size / 1e6:.1f} MB, {len(x) / rate + 2 * PAD_SEC:.3f} s, "
          f"loop region {PAD_SEC:.3f} to {PAD_SEC + len(x) / rate:.3f} s")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
