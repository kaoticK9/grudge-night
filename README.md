# Grudge Night

Little games for four friends who are about to stop being friends. Windows, online through Steam.

**[Download the latest version](https://github.com/kaoticK9/grudge-night/raw/download/GrudgeNight-Windows.zip)**, unzip the whole folder, open Steam and run `GrudgeNight.exe`. After that the game updates itself.

![A player hiding as a plant](docs/props.jpg)

## Hitlist
You're hunting someone in a crowd, and someone is hunting you. Blend in, find your target, bonk them with a giant hammer. Gadgets, surprise events, and a vote on how the next round goes wrong.

One person hosts and shares the invite code. Everyone else pastes it in. Empty seats can be bots.

![Voting on a modifier](docs/vote.jpg)

Windows may warn about an unknown app because the game isn't code-signed. Steam will show you as playing "Spacewar", its test app.

## For developers
Made with Godot 4.6.3. `core/` is the party, invite codes and updater, `launcher/` is the menu and lobby, `games/hitlist/` is the game (`sim.gd` has the rules).
Tests: `godot --headless -s tests/test_party.gd` (also `test_sim`, `test_modifiers`, `test_visible`). Releases: `tools/release.sh`.

Uses [Godot](https://godotengine.org/license), [GodotSteam](https://godotsteam.com), Bowlby One and Archivo. Licenses are in `dist-files/licenses`.
