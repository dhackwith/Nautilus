"""Nautilus's checks, in a made-up game (test/game.lua), a fresh Lua runtime each: the fishing (test/engine.py) and what
is seen (below). python test/run.py, after pip install lupa pillow."""
import os
import re
import sys
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "test"))
from engine import SCENARIOS  # noqa: E402

FILES = [f for f in open(os.path.join(ROOT, "Nautilus.toc"), encoding="utf-8").read().split() if f.endswith(".lua")]


def read(*path):
    with open(os.path.join(ROOT, *path), encoding="utf-8") as f:
        return f.read()


def runtime():
    for name in ("lua51", "luajit21", "luajit20"):      # the game's Lua is 5.1: its limits are the ones to meet
        try:
            return __import__("lupa." + name, fromlist=["LuaRuntime"]).LuaRuntime(unpack_returned_tuples=True)
        except ImportError:
            pass
    raise SystemExit("needs a Lua 5.1: pip install lupa")


START = r"""
if not NautilusDB then NautilusDB = { key = "F" } end
fire("PLAYER_LOGIN"); advance(2); DB = NautilusDB
W, M = NautilusWindow, NautilusMini
"""
HELP = r"""
function check(ok, what) if not ok then error("FAILED: " .. what .. "\n--- said:\n" .. allSaid(), 2) end end
function cast() channel = "Fishing"; fire("UNIT_SPELLCAST_CHANNEL_START", "player", nil, 7620); advance(0.5) end
function reelin() channel = nil; fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", nil, 7620); advance(0.5) end
function catch(id, n, id2, n2)
  cast(); reelin(); fishingLoot = true; loot = { { id, n }, id2 and { id2, n2 } or nil }
  fire("LOOT_READY"); fire("LOOT_CLOSED"); loot = {}; fishingLoot = false; advance(0.5)
end
function lose() cast(); fire("UI_ERROR_MESSAGE", 1, "Your fish got away!"); reelin(); advance(1) end
function seq(t) return table.concat(t, " ") end
function tip() return tipOf(NautilusTip) end
function tipOf(f)
  if not (f and f.shown) then return "" end
  local s = {}
  for _, r in ipairs(f.rows) do if r.left.shown ~= false then s[#s + 1] = r.left.text .. " " .. r.right.text end end
  return table.concat(s, "\n")
end
-- the pointer at a place in a frame, from its top left
function point(f, x, y) pointerAt[1], pointerAt[2] = f:GetLeft() + x, f:GetTop() + y; f.scripts.OnEnter(f); f.scripts.OnUpdate(f, 0.1) end
function menuLine(label)
  for _, r in ipairs(NautilusMenu and NautilusMenu.rows or {}) do if r.shown and r.left.text == label then return r end end
end
function rightClick(f) f.scripts.OnMouseDown(f); f.scripts.OnMouseUp(f, "RightButton") end
function pick(label, f) rightClick(f or W); local r = menuLine(label); check(r, "the menu has " .. label); r.scripts.OnClick(r); advance(0.5) end
local real = C_Spell.GetSpellName
C_Spell.GetSpellName = function(id) return id == 7620 and "Fishing" or real(id) end
"""
POLE = "inv[16] = 900; lureOnPole = true\n"

SEEN = {
"a chamber a catch, hollow for one that got away": POLE + r"""
<START>
check(W:IsShown() and W.worth.text == "0c", "the shell shows with the pole: " .. tostring(W.worth.text))
catch(6358, 3); lose(); catch(13930, 1)
check(seq(DB.session.seq) == "6358:3 - 13930:1", "the chambers: " .. seq(DB.session.seq))
check(seq(DB.days[1].seq) == seq(DB.session.seq) and DB.days[1].casts == 3 and DB.days[1].away == 1, "and the day's")
check(DB.session.catches == 2 and DB.session.away == 1 and DB.session.casts == 3, "counted")
""",
"a catch in two slots is one chamber, by its first fish": POLE + r"""
<START>
catch(6358, 1, 6358, 1); check(seq(DB.session.seq) == "6358:2", seq(DB.session.seq))
catch(6358, 1, 13930, 5); check(seq(DB.session.seq) == "6358:2 6358:1", seq(DB.session.seq))
""",
"only the last 84 are kept": POLE + r"""
<START>
for i = 1, 90 do catch(6358, i) end
check(#DB.session.seq == 84 and DB.session.seq[84] == "6358:90" and DB.session.seq[1] == "6358:7", "the oldest go")
check(DB.session.catches == 90, "all are counted")
""",
"a new shell leaves the day's": POLE + r"""
<START>
catch(6358, 1); pick("New shell")
check(#DB.session.seq == 0 and #DB.days[1].seq == 1, "the session is empty, the day isn't")
cast(); reelin(); pick("Stop"); catch(6358, 1)
check(#DB.session.seq == 0 and #DB.days[1].seq == 2, "stopped: only the day's grows")
""",
"pointing at it: the chamber, the worth, the mouth": POLE + r"""
prices[6358], prices[13930] = 500, 2000
<START>
catch(13930, 2); lose(); catch(6358, 3)
local sh = W.shell
local function at(i, out) local e = (i - 0.5) * 0.2992; local r = 103 * math.exp(-0.14583 * e) * out; point(W, sh.x + math.cos(2.05 + e) * r, sh.y + math.sin(2.05 + e) * r) end
at(1, 0.9); check(tip():find("Oily Blackmouth x3", 1, true) and tip():find("15s", 1, true) and tip():find("The last one", 1, true), tip())
at(2, 0.9); check(tip():find("Got away", 1, true) and tip():find("1 back", 1, true), tip())
at(3, 0.9); check(tip():find("Filet of Redgill x2", 1, true) and tip():find("40s", 1, true), tip())
at(9, 0.9); check(tip():find("Cast F", 1, true) and tip():find("Lure", 1, true), "plain shell: what is next: " .. tip())
point(W, 130, -250); check(tip():find("5 in 2 catches, 1 got away", 1, true) and tip():find("Filet of Redgill x2 40s", 1, true), tip())
W.scripts.OnLeave(W); check(tip() == "", "gone with the pointer")
check(W.worth.text == "55s", "the worth: " .. W.worth.text)
""",
"waiting while the line is out": POLE + r"""
<START>
cast(); point(W, 160, -50); check(tip():find("Waiting...", 1, true), tip())
reelin(); point(W, 160, -50); check(tip():find("Cast F", 1, true), tip())
""",
"no key until one is chosen; click, then press it": "NautilusDB = { key = '' }\n" + POLE + r"""
<START>
check(binding == nil and W.under.text == "Click to set a key", tostring(W.under.text))
local function ears() for _, k in ipairs(kids) do if k.scripts.OnKeyDown then return k end end end
local function click() W.scripts.OnMouseDown(W); W.scripts.OnMouseUp(W, "LeftButton") end
click(); check(W.under.text == "Press a key", W.under.text)
ears().scripts.OnKeyDown(ears(), "LSHIFT"); check(ears(), "a modifier alone is no key")
ears().scripts.OnKeyDown(ears(), "ESCAPE"); check(not ears() and DB.key == "", "Escape leaves it")
click(); ears().scripts.OnKeyDown(ears(), "G"); advance(0.5)
check(DB.key == "G" and binding == "NautilusCast", "G casts: " .. tostring(binding))
click(); check(not ears(), "a click does nothing once there is a key")
""",
"the menu: lure, food, sounds, mini, close": POLE + r"""
<START>
pick("Lure"); check(DB.lure == "off", "lures off"); pick("Lure"); check(DB.lure == "auto", "and on")
pick("Food"); check(DB.food == "off", "food off")
pick("Reel sound"); check(DB.reel == false, "reel off"); pick("Splash"); check(DB.splash == false, "splash off")
pick("Mini"); check(M:IsShown() and not W:IsShown() and DB.mini, "mini")
catch(6358, 1); point(M, 40, -10)
pick("Full size", M); check(W:IsShown() and not M:IsShown(), "full size")
pick("Close"); check(not W:IsShown() and DB.shown == false, "closed"); slash(""); check(W:IsShown() and DB.shown, "back")
rightClick(W); check(NautilusMenu.away.shown, "open"); NautilusMenu.away.scripts.OnClick(); check(not NautilusMenu.away.shown, "a click elsewhere closes it")
""",
"the shelf: a shell a day, newest first": POLE + r"""
NautilusDB = { key = "F", days = {} }
for i = 1, 8 do NautilusDB.days[i] = { d = ("2025-01-%02d"):format(i), zone = "Azshara", sub = "Bay of Storms", casts = i * 40, away = i, value = i * 10000, seq = { "6358:1", "-" } } end
<START>
pick("Shells"); local s = NautilusSide
check(s:IsShown() and s.days[1].date.text == "8 Jan" and s.days[1].worth.text == "8g" and s.days[5].date.text == "4 Jan", "the last five days: " .. s.days[1].date.text)
s.days[1].scripts.OnEnter(s.days[1]); check(tip():find("Azshara: Bay of Storms", 1, true) and tip():find("Casts 320", 1, true), tip())
check(s.older.shown and not s.newer.shown, "older days there")
s.older.scripts.OnClick(); check(s.days[5].date.text == "1 Jan" and s.newer.shown and not s.older.shown, "the first five")
catch(6358, 1); s.scripts.OnMouseWheel(s, 1); for _ = 1, 9 do s.scripts.OnMouseWheel(s, 1) end
check(s.days[1].date.text == "Today", "today's in front: " .. s.days[1].date.text)
pick("Shells"); check(not s:IsShown(), "asked again, it closes")
""",
"the shelf before any fishing": POLE + r"""
<START>
pick("Shells"); check(shown("Each day you fish leaves a shell here."), "says so")
""",
"cooking: what the catch comes to cooked": POLE + r"""
items[13888] = { "Darkclaw Lobster", "", 0, 0, {} }; items[13933] = { "Lobster Stew", "", 0, 0, {} }
prices[13888], prices[13933] = 100000, 200000
<START>
pick("Cooked"); check(shown("Open your Cooking window once to read your recipes."), "asks for the recipes")
cookbook = { { recipe = 1, name = "Lobster Stew", learned = true, out = 13933, reagents = { { 13888, 1 } } } }; castTimes[1] = 3000
tradeSkill = 185; fire("TRADE_SKILL_SHOW"); advance(1)
check(shown("Nothing caught yet that you can cook."), "nothing yet")
catch(13888, 4); advance(31); fire("SKILL_LINES_CHANGED"); advance(1)
check(shown("Lobster Stew") and shown("x5") and shown("104g"), "four lobsters with Master Chef")
check(shown("~104g  0:12"), "and the time: " .. tostring(shown("~104g")))
""",
"the reel clicks while the line is out, never the same twice": POLE + r"""
<START>
advance(3); check(#files == 0, "quiet before")
cast(); for _ = 1, 300 do advance(0.1) end
check(#files >= 12 and #files <= 34, "about one a second: " .. #files)
for i = 2, #files do check(files[i].path ~= files[i - 1].path, "not the same twice running") end
check(files[1].path:find("^Interface\\AddOns\\Nautilus\\Sounds\\flyreel%d%.mp3$"), files[1].path)
local n = #files; reelin(); advance(5); check(#files == n, "quiet after")
""",
"with Forever Armoury's fishing on, only the shell": POLE + r"""
loaded = { ForeverArmoury = true }; ForeverArmouryDB = { parts = { fishing = true } }
local sound, soft = cvars.Sound_EnableMusic, cvars.SoftTargetInteract
<START>
check(allSaid():find("Forever Armoury's fishing has the key", 1, true), "said once")
check(binding == nil, "no key")
for _ = 1, 3 do catch(6358, 1) end
check(#DB.session.seq == 3 and W:IsShown(), "the shell grows")
check(cvars.Sound_EnableMusic == sound and cvars.SoftTargetInteract == soft and DB.savedSound == nil and DB.savedCVars == nil and #files == 0, "nothing of the game's is touched")
rightClick(W); check(not menuLine("Lure") and not menuLine("Splash") and menuLine("Shells"), "its menu has only its own")
""",
"that part off, or not turned on, Nautilus fishes": POLE + r"""
loaded = { ForeverArmoury = true }; ForeverArmouryDB = { parts = { fishing = false } }
<START>
check(binding == "NautilusCast" and not allSaid():find("has the key", 1, true), tostring(binding))
""",
"the session waits while you are away": POLE + r"""
NautilusDB = { key = "F", session = { state = "running", elapsed = 100, casts = 5, catches = 4, away = 1, total = 6, fish = {}, seq = { "6358:1" } } }
<START>
advance(10); check(DB.session.state == "paused" and DB.session.elapsed == 100, "the clock stands")
cast(); check(DB.session.state == "running", "until the next cast")
""",
"every command answers": POLE + r"""
<START>
for _, c in ipairs({ "help", "key g", "key none", "key f", "lure", "lure 6532", "lure auto", "lure nonsense", "food off", "food auto", "gear list", "gear on", "gear off", "gloves", "gloves off", "gloves auto",
                     "loot off", "loot on", "sound off", "sound on", "splash off", "splash on", "reel 30", "reel off", "reel on", "mini", "mini off", "shells", "cook", "stop", "start", "reset", "debug", "debug", "hide", "show" }) do slash(c); advance(0.5) end
check(DB.key == "F" and DB.lure == "auto" and DB.reelLevel == 0.3 and W:IsShown(), "and they did what they say")
""",
"a login in a fight starts when it ends": POLE + r"""
combat = true; InCombatLockdown = function() return combat end
NautilusDB = { key = "F" }; fire("PLAYER_LOGIN"); check(NautilusWindow == nil, "not yet")
combat = false; fire("PLAYER_REGEN_ENABLED"); advance(2); check(NautilusWindow and NautilusWindow:IsShown(), "now")
""",
}


def play(body):
    lua = runtime()
    lua.execute(read("test", "game.lua"))
    load = lua.eval("function(src, name) local f, e = loadstring(src, name); if not f then error(e) end return f end")
    ns = lua.eval("{}")
    for f in FILES:
        load(read(f), "@" + f)("Nautilus", ns)
    lua.execute(HELP)
    lua.execute(body.replace("<START>", START))
    return lua


class Nautilus(unittest.TestCase):
    def test_the_pictures_and_sounds_it_names_are_there(self):
        code = "".join(read(f) for f in FILES)
        for name in set(re.findall(r'TEX \.\. "(\w+)"', code)) | {p + t for p in ("chamber", "walls", "mouth", "plain") for t in ("_l", "_m", "_s")} | {"icon"}:
            self.assertTrue(os.path.exists(os.path.join(ROOT, "Textures", name + ".tga")), name)
        for name in re.findall(r"Fonts\\\\([\w-]+\.ttf)", code):
            self.assertTrue(os.path.exists(os.path.join(ROOT, "Fonts", name)), name)
        self.assertEqual(len([f for f in os.listdir(os.path.join(ROOT, "Sounds")) if re.match(r"flyreel[1-6]\.mp3$", f)]), 6)


def _add(kind, scenarios):
    for n, (name, body) in enumerate(scenarios.items()):
        def case(self, body=body):
            play(body)
        setattr(Nautilus, "test_%s%02d_%s" % (kind, n, re.sub(r"\W", "_", name)[:70]), case)


_add("engine", SCENARIOS)
_add("seen", SEEN)

if __name__ == "__main__":
    unittest.main()
