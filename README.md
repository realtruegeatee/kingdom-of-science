# Kingdom of Science

A Godot 4 game about rebuilding civilization from nothing: survive, build a village, research your way to the stars.

**Phases**
1. **Stone Age (survival):** gather berries, wood, stone and fiber by hand, craft stone tools, avoid starving.
2. **Settlement (Bronze/Iron Age):** research, build farms, houses, kilns, mines and smelters; villagers staff your buildings.
3. **Industrial and Modern Age:** steel, electricity, electronics. Civics unlocks **Government**: factions, taxes, policies, elections and political events.
4. **Future Age:** fusion, AI, space program. Build the Moon Rocket to win.

**Controls:** WASD move (Shift sprint), E/Space gather, R think (+1 science), click a building in the Build tab then click the map to place it (Shift keeps placing, Esc/right-click cancels).

**Run:** `tools\Godot_v4.8-stable_win64.exe --path .` (or open the folder in the Godot editor).
Smoke test: `tools\Godot_v4.8-stable_win64_console.exe --headless --path . -s tools/sim_test.gd`

Data (techs, buildings, policies, events) lives in `scripts/data.gd`; simulation in `scripts/game_state.gd`.



- Font: Pixelify Sans (SIL OFL 1.1), see assets/fonts/OFL.txt.
- Music and sound effects are synthesised by tools/make_audio.js (original, no samples). Press M to mute.
