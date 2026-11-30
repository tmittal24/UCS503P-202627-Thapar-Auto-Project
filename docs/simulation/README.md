# Matching simulation

`current-matching-simulation.mp4` (79 s, 1080p) animates the current matching rules from `MatchingService.java` and `Auto.java` on the campus map: pooling into the fullest compatible auto, FIFO dispatch of idle autos, seats held until the trip ends, and auto position never updated after dispatch.

Regenerate: `python tiles.py` (fetches OpenStreetMap tiles), then `python sim.py ffmpeg current-matching-simulation.mp4` (needs Pillow and ffmpeg).

Map data © OpenStreetMap contributors.
