# Put your game in the launcher

Any Windows game works, whatever it was made with. So does any web game with an https address. Your game needs no changes.

Using an AI assistant? Give it this repo's [AGENTS.md](../AGENTS.md). It can pack and publish your game with `tools/kf_publish.py`, without opening the launcher.

## Drop it in
1. Drop your finished game anywhere on the launcher: its folder, a `.zip` or an `.exe`. You can drop a cover picture with it.
2. Check the name and press **Upload to the launcher**.
3. The first time, sign in to GitHub in your browser with the code the launcher shows. You need a free GitHub account. The launcher never sees your password. It makes a public repo called `kf-games` on your account for your games.
4. The first time, the owner also has to approve you. The launcher sends the request as an issue on this repo. After that, your games appear for everyone by themselves, usually within a few minutes.

**To update a game**, drop the new build in. The launcher recognizes it and raises the version number.

**To change only the picture**, go to **Add a game > Pictures** and pick the game, or just drop a picture on the launcher.

**To delete a game from the list**, click it and choose **Delete from the list**. Installed copies and the files on GitHub stay, and it can be put back from **Add a game > Admin**.

Anything you upload is public. Packing skips `.git` folders and key files (`.pem`, `.key`, `.pfx`, `.env`). Updates are unpacked over the old version, so saves next to the game survive. A packed game can be up to 2 GB.

Your maker ID is a key on your PC. Back up `maker-key.pem` (**Add a game > My maker ID > Back up my key**), and never share it. If your AI already set one up with `tools/kf_publish.py`, the launcher uses that one.

## For the owner: approving a maker
**Add a game > Admin**, choose `update_private.pem` once, and press **Approve** next to the person. An approved maker can only change their own games.

**Make admin** lets someone delete any game from the list and put back the ones they deleted. They can't approve people or change the launcher. You can undo anything they delete.

## Optional: join the party automatically
When the launcher starts a game it sets these environment variables. If the host opened it for the party, everyone gets the same room.

| Name | Example | Meaning |
|---|---|---|
| `GRUDGE_PLAYER` | `Riley` | The player's name |
| `GRUDGE_ROOM` | `9f31c2a07be4` | Same for everyone in the party. Empty if they opened it alone |
| `GRUDGE_HOST` | `1` or `0` | Whether this player should host |
| `GRUDGE_SEAT` | `0` to `3` | Their seat in the party |
| `GRUDGE_PLAYERS` | `4` | How many people are in the party |

A game can use the room as its lobby name or join code, so nobody has to type one. Treat all of them as text a player could have changed.

## If your game uses Steam's test app (480)
The launcher uses it too. While your game is running, the launcher stops sending and receiving Steam messages so the two don't get each other's, and the party is kept. Use your own lobby for your game.

## A game that already has its own update feed
If it publishes a `latest.json` with `version`, `downloadUrl` and `sha256`, the owner can list it in `tools/catalog.json` with `"kind": "follow"`, and the launcher follows that feed.
