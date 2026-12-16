"""Draws docs/shell.png, chamber.png and shells.png from the addon's own code, with a made-up week of fishing in the test game.

    python tools/pictures.py [a folder of the game's icons as .jpg]"""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "test"))
if len(sys.argv) > 1:
    os.environ["ICONS"] = sys.argv[1]
from draw import Drawing, draw  # noqa: E402
from run import play  # noqa: E402

lua = play(r"""
math.randomseed(4); inv[16] = 900; lureOnPole = true
for id, n in pairs({ [13888] = "Darkclaw Lobster", [13755] = "Raw Winter Squid", [13893] = "Large Raw Mightfish", [7080] = "Essence of Water", [13760] = "Raw Sunscale Salmon" }) do items[id] = { n, "", 7, 0, {} } end
prices = { [13888] = 1400, [13755] = 600, [13893] = 2300, [7080] = 51600, [13760] = 620 }
local function one(a, b) local r = math.random(100); return r < 6 and "-" or r < a and "13888:2" or r < b and "13755:2" or r < 95 and "13893:1" or r < 98 and "13760:1" or "7080:1" end
local days = {}
for i, d in ipairs({ { 90, 412000, 60, 85 }, { 240, 903000, 35, 60 }, { 160, 655000, 52, 85 }, { 60, 188000, 20, 90 } }) do
  days[i] = { d = ("2025-12-%02d"):format(9 + i), zone = "Azshara", sub = "", casts = d[1], away = 5, value = d[2], seq = {} }
  for k = 1, 84 do days[i].seq[k] = one(d[3], d[4]) end
end
NautilusDB = { key = "F", days = days }
<START>
for _ = 1, 84 do local id, n = one(52, 85):match("(%d+):(%d)"); if id then catch(tonumber(id), tonumber(n)) else lose() end end
DB.session.elapsed = 1512; cast(); advance(2)
""")
g = lua.globals()
deep = (0.10, 0.26, 0.31)


def picture(frame, name, edge, more=0):
    x, y, w, h = Drawing(lua, ROOT).rect(g[frame])
    draw(lua, os.path.join(ROOT, "docs", name), ROOT, (x - edge, y - 14, w + 2 * edge + more, h + 28), 2, deep)


picture("NautilusWindow", "shell.png", 30)
# the pointer on one of the chambers
x, y, w, h = Drawing(lua, ROOT).rect(g.NautilusWindow)
lua.execute("NautilusWindow.left, NautilusWindow.top = %f, %f; point(NautilusWindow, 168, -132)" % (x, y + h))
picture("NautilusWindow", "chamber.png", 30, 90)
lua.execute("NautilusWindow.scripts.OnLeave(NautilusWindow)")
lua.execute('SlashCmdList.NAUTILUS("shells"); advance(1)')
picture("NautilusSide", "shells.png", 14)
