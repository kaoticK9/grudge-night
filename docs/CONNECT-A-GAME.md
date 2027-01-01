# Put your game in the launcher

Any Windows game works, whatever it was made with. So does any web game with an https address. Your game needs no changes.

Using an AI assistant? Give it this repo's [AGENTS.md](../AGENTS.md). It can pack and publish your game with `tools/kf_publish.py`, without opening the launcher.

## Once
1. Make a free GitHub account and a new **public** repo, with **Add a README** ticked.
2. In the launcher, open **Publish** and create your maker card.
3. Copy the card and send it to the launcher's owner. It's safe to share.
4. Back up `maker-key.pem` (**Publish > My maker card > Back up my key**). Never share it or put it in a repo.

## For every new game or update
1. **Publish > My games**. Fill it in, choose the game's folder, and press **Pack it up**.
2. Press **Open GitHub and my files**, drag the files onto the page, and press **Publish release**. Leave **Set as the latest release** on.
3. Press **Check it's live**.

Raise the version number each time, or nobody gets the update. Packing skips `.git` folders and key files (`.pem`, `.key`, `.pfx`, `.env`). Updates are unpacked over the old version, so saves next to the game survive.

## For the owner: approving a maker
**Publish > Approve makers**, choose `update_private.pem`, paste the card, approve, then drag `catalog.json` onto the GitHub page that opens. An approved maker can only change their own games.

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
