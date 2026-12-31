# Grudge Night

Little games for four friends who are about to stop being friends. Windows, online through Steam.

**[Download the latest version](https://github.com/kaoticK9/grudge-night/raw/download/GrudgeNight-Windows.zip)**, unzip the whole folder, open Steam and run `GrudgeNight.exe`. After that the game updates itself.

![A player hiding as a plant](docs/props.jpg)

## Hitlist
You're hunting someone in a crowd, and someone is hunting you. Blend in, find your target, bonk them with a giant hammer. Gadgets, surprise events, and a vote on how the next round goes wrong.

Two maps: a market square and a museum full of statues that look a lot like guests.

## King Thief
One crown. Only the person wearing it scores, and everyone else has a hammer. The arena floats, and every few seconds it does something terrible.

![King Thief](docs/king.jpg)

## Playing together
One person hosts and shares the invite code. Everyone else pastes it in. Empty seats can be bots.

![Voting on a modifier](docs/vote.jpg)

Windows may warn about an unknown app because the game isn't code-signed. Steam will show you as playing "Spacewar", its test app.

## For developers
Made with Godot 4.6.3. `core/` is the party, invite codes and updater, `launcher/` is the menu and lobby, `games/` has one folder per game (`sim.gd` holds each game's rules).
Tests: `godot --headless -s tests/test_party.gd` (also `test_sim`, `test_modifiers`, `test_visible`, `test_king`). Releases: `tools/release.sh`.

Uses [Godot](https://godotengine.org/license), [GodotSteam](https://godotsteam.com), Bowlby One and Archivo. Licenses are in `dist-files/licenses`.
