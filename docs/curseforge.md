# The CurseForge page

| Field | |
|---|---|
| Game | World of Warcraft |
| Name | Nautilus |
| Summary | One key for fishing, and a shell that grows a chamber with every catch. |
| Logo | `docs/icon.png` |
| Main category | Professions > Fishing |
| License | MIT |
| Source | https://github.com/dhackwith/Nautilus |
| Issues | https://github.com/dhackwith/Nautilus/issues |
| File | `release/Nautilus-1.0.0.zip`, Release, game version 1.60.1 (Forever), changelog "First release." |
| Optional dependency | Auctionator |

Gallery, with these captions (they are drawn from the addon's code, not taken in the game; replace them with screenshots):

- `docs/shell.png`: A session's catch, with the line out. Rendered from the addon with sample catches.
- `docs/chamber.png`: Point at a chamber to see what it was. Rendered from the addon with sample catches.
- `docs/shells.png`: A shell for each day you fished. Rendered from the addon with sample catches.

## Description

Nautilus does your fishing on one key and draws the session as a nautilus shell. Every catch adds a chamber.

### One key

With a fishing pole on, each press does the next thing:

1. Pulls the line in, if it is out
2. Puts a lure on the pole
3. Eats fishing food
4. Casts

Each action takes a press of yours. No key is bound until you choose one: click the shell, then press the key. In a fight the key goes back to what it was.

### The shell

- Each kind of fish has its colour. One that got away leaves a dark chamber.
- Point at a chamber to see what it was and what it is worth.
- The thread round the shell is your lure. It shortens as the lure wears off and turns red in the last minute.
- Under it: what the catch is worth, gold an hour, and the time.
- Every day you fish leaves its shell on a shelf, with the place and what it earned.
- Mini is the same shell, smaller.

### While you fish

- Your fishing gear goes on with the pole, and your own comes back when it goes off.
- Other sounds go quiet so you hear the splash, and come back after.
- A reel clicks softly while your line is out.
- The Cooked panel works out what the catch is worth cooked, from your own recipes.

The gear and the sounds can be turned off. Right-click the shell for the menu, or type `/nautilus help`.

Prices come from Auctionator if you have it, otherwise from the vendor.

Made for World of Warcraft: Forever.

[Source and issues on GitHub](https://github.com/dhackwith/Nautilus)
