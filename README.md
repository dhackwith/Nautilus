# Nautilus

A fishing addon for World of Warcraft: Forever. One key does the fishing, and a nautilus shell grows a chamber with every catch.

![The shell](docs/shell.png)

![Past days' shells](docs/shells.png)

## Use

Put a fishing pole on and the shell shows. Click it, then press the key to fish with. Each press then does the first of these that applies:

1. The line is out: pulls it in.
2. No lure on the pole: puts one on.
3. No Well Fed buff: eats fishing food, and waits until the buff comes.
4. Otherwise: casts.

Right-click the shell for the rest. `/nautilus help` lists the commands.

- **Chambers**: a colour for each fish, hollow for one that got away. Point at one for what it was. The last 84 are drawn.
- **Thread round the shell**: the lure's ten minutes.
- **In the mouth**: the bobber while the line is out, otherwise what the key does next. The game has no event for a fish biting, so the bobber doesn't show one.
- **Shells**: a shell for each day you fished, with its place and worth. A new shell starts the session again and leaves the day's.
- **Cooked**: the catch's worth cooked. Open your Cooking window once so it can read your recipes.

Prices are Auctionator's when it is installed, otherwise the vendor's.

With [Forever Armoury](https://foreverarmoury.app)'s fishing part on, Nautilus leaves the key, the gear and the sounds to it and only grows the shell.

## Files

| | |
|---|---|
| `Engine.lua` | the key, gear, sounds, session, prices and cooking |
| `Shell.lua`, `Art.lua` | draw a shell from a list of catches |
| `Window.lua` | the window, menu, tips, small shell and shelf |
| `tools/art.py` | draws `Textures/` and `docs/icon.png`, writes `Art.lua` (needs Pillow) |
| `tools/pictures.py` | draws the pictures in `docs/` from the addon's own code |
| `tools/release.py` | `python tools/release.py 1.0.0` builds `release/Nautilus-1.0.0.zip` |
| `test/run.py` | the checks, in a made-up game (`pip install lupa pillow numpy`) |

`docs/curseforge.md` is the text for the addon's page.

## Licence

MIT. Parts of the fishing come from Forever Armoury's addon (MIT, Michael Healy). The font is Barlow Semi Condensed (SIL Open Font License). The reel is cut from a recording by [paulprit](https://freesound.org/people/paulprit/packs/28410/) (CC0).
