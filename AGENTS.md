# Notes for AI assistants

KFLauncher is a Windows launcher (Godot 4.6.3) that shows a page of game icons. People in the group add their own games to it. Most of the time you'll be here to **publish someone's game**, and that doesn't need any change to this repo.

## Publish or update a game
The person can also do this without you: they drop the built game onto the launcher and press Upload.

Use `tools/kf_publish.py`. It needs Python, `pip install cryptography`, and the GitHub tool `gh` signed in as the person.

1. Once: the person makes their own **public** GitHub repo with a README. Then run `python tools/kf_publish.py setup --name "Sam" --repo sam/my-games`. If they already made a maker card in the launcher, add `--key` with the path to that `maker-key.pem` so the identity stays the same.
2. Once: give the person the maker card it prints, to send to the launcher's owner.
3. Every version: build the game for Windows, check it starts, then run
   `python tools/kf_publish.py publish --name "..." --version 1.1 --folder <built game> --exe Game.exe --line "..." --notes "What changed" --cover cover.png --upload`
   **If you can push to the repo but can't create releases** (Claude Code on the web can't), use `--push` instead of `--upload`.
   Committing the game to the repo yourself does nothing: the launcher only reads the signed `games.json` this tool makes.
   For a web game use `--url https://...` instead of `--folder` and `--exe`.

To change only the picture: `python tools/kf_publish.py picture --name "..." --cover new.png --upload` (or `--push`).

Ask the person before you publish: it goes out to everyone's PCs. Publish the built game, not its source. Raise the version every time. Any engine is fine (Stride, Unity, Godot, Unreal and so on). `docs/CONNECT-A-GAME.md` has the details, including how a game can read the party's room code.

## Never
- Commit, print or upload a `.pem` file. `maker-key.pem` and `update_private.pem` are private keys.
- Change `core/update_public.pem`, or weaken the checks in `core/signing.gd`, `core/library.gd` or `core/boot.gd`. They stop a bad file reaching everyone's PCs.
- Push to the `download` branch unless the owner asked for a release. Everything there is live.

## Changing the launcher itself
Make a branch and open a pull request. The owner decides what goes in and is the only one who can sign a release.

- `launcher/` is the interface, `core/` is the party, library, updater and publishing, `games/` is Hitlist and King Thief. The name is in `core/brand.gd`.
- Run the tests in `tests/` before you propose a change: `godot --headless -s tests/test_party.gd`, and the same for `test_king`, `test_sim`, `test_modifiers`, `test_visible`. `tests/test_library.sh` needs the owner's key.
- In GDScript, `if a: x; if b: y` on one line followed by `else:` attaches the `else` to the second `if`. Use separate lines.
