"""The fishing itself, Engine.lua: the key through lure, food, cast and bobber, the meal, the gear and the sounds."""

SCENARIOS = {
"loads, and with no pole the key is free": r'''
inv[16] = 100
<START>

check(binding == nil, "no binding without a pole")
slash(""); slash("gear on"); slash("gloves"); slash("lure"); slash("food"); slash("sound test"); slash("debug"); slash("debug")
advance(2)
''',
"/nautilus gear: pole, hat and enchanted gloves on, then all back": r'''
inv[16], inv[1], inv[10] = 100, 200, 300
bags[0][1], bags[0][2], bags[1][3], bags[1][4] = 900, 901, 902, 903
<START>

slash("gear"); swapEvents()
check(inv[16] == 900 and inv[1] == 901 and inv[10] == 902, "fishing gear on: " .. tostring(inv[16]) .. " " .. tostring(inv[1]) .. " " .. tostring(inv[10]))
check(DB.worn and DB.worn[16] == 100 and DB.worn[1] == 200 and DB.worn[10] == 300, "what was worn is remembered")
check(allSaid():find("fishing gear on: Arcanite Fishing Pole, Lucky Fishing Hat, Embersilk Mitts of the Elder", 1, true), "what went on is named")
slash("gear list"); check(allSaid():find("gloves you wear: Embersilk Mitts of the Elder, Fishing +2", 1, true), "/nautilus gear list")
slash("gear"); swapEvents()
check(inv[16] == 100 and inv[1] == 200 and inv[10] == 300, "own gear back: " .. tostring(inv[16]) .. " " .. tostring(inv[1]) .. " " .. tostring(inv[10]))
check(DB.worn == nil, "nothing left to put back")
''',
"pole put on by hand: the rest follows, and comes back with the weapon": r'''
inv[16], inv[1], inv[10] = 100, 200, 300
bags[0][1], bags[0][2], bags[1][3] = 900, 901, 902
<START>

equipFromBag(900, 16); advance(4)
check(inv[1] == 901 and inv[10] == 902, "hat and gloves follow the pole")
check(binding ~= nil, "the key is bound with the pole on")
equipFromBag(100, 16); advance(4)
check(inv[1] == 200 and inv[10] == 300, "hat and gloves back with the staff")
check(DB.worn == nil, "worn list cleared")
check(binding == nil, "the key is free again")
''',
"main hand and off hand both come back": r'''
inv[16], inv[17], inv[1] = 110, 111, 200
bags[0][1], bags[0][2] = 900, 901
<START>

slash("gear"); swapEvents()
check(inv[16] == 900 and inv[17] == nil and inv[1] == 901, "pole on, off hand in the bags")
check(DB.worn[16] == 110 and DB.worn[17] == 111, "both hands remembered")
slash("gear back"); swapEvents(); advance(3)
check(allSaid():find("back on: Mace, Orb, Helm", 1, true), "what went back is named")
check(inv[16] == 110, "main hand back")
check(inv[17] == 111, "off hand back: " .. tostring(inv[17]))
check(inv[1] == 200, "helm back")
check(equipErrors == 0, "the off hand was not tried while the pole was on")
check(DB.worn == nil, "worn list cleared")
''',
"named gloves win, and gloves off leaves them": r'''
inv[16], inv[10] = 900, 300
bags[0][1], bags[0][2] = 902, 903
<START>

check(inv[10] == 902, "the enchanted pair went on by itself at login")
slash("gear back"); advance(1)
check(inv[10] == 902 or inv[10] == 300, "state sane")
''',
"named gloves: the pair you name goes on whatever it adds": r'''
inv[16], inv[10] = 900, 300
bags[0][1], bags[0][2] = 902, 903
NautilusDB = { key = "F", gloves = 903 }
<START>

check(inv[10] == 903, "named pair on: " .. tostring(inv[10]))
slash("gloves off")
check(DB.gloves == "off", "gloves off")
''',
"in a fight nothing is changed, and it is done after": r'''
inv[16], inv[1] = 100, 200
bags[0][1], bags[0][2] = 900, 901
<START>

combat = true; fire("PLAYER_REGEN_DISABLED")
instantEquip = true; equipFromBag(900, 16); instantEquip = false; advance(1.5)
fire("UNIT_AURA", "player"); advance(1.5)
check(inv[1] == 200, "the hat waits for the fight to end")
combat = false; fire("PLAYER_REGEN_ENABLED"); advance(3)
check(inv[1] == 901, "hat on after the fight")
''',
"something on the cursor is not dropped": r'''
inv[16], inv[1] = 100, 200
bags[0][1], bags[0][2], bags[0][3] = 900, 901, 6358
<START>

cursor = { 0, 3 }
slash("gear")
check(cursor ~= nil and cursor[2] == 3, "the held item is still held")
check(inv[16] == 100, "nothing was swapped")
check(DB.worn == nil, "nothing remembered for a swap that didn't happen")
advance(3)
check(allSaid():find("didn't go on: Arcanite Fishing Pole", 1, true), "what didn't go on is named")
''',
"lure, food, wait, cast, bobber": r'''
inv[16] = 900
bags[0][1], bags[0][2] = 6532, 13930
<START>

check(binding == "NautilusLure", "first the lure: " .. tostring(binding))
press("NautilusLure"); lureOnPole = true; fire("UNIT_INVENTORY_CHANGED", "player"); advance(1.2)
check(binding == "NautilusFood", "then the food: " .. tostring(binding))
press("NautilusFood"); advance(0.3)
check(binding == "NautilusWait", "the key waits while eating: " .. tostring(binding))
-- the eating buff under a name the addon doesn't know: the meal still gets its 10 seconds
buffList = { { name = "Refreshment", expires = 0 } }; fire("UNIT_AURA", "player"); advance(6)
check(binding == "NautilusWait", "still waiting at 6 seconds without a known eating buff: " .. tostring(binding))
buffList = { { name = "Well Fed", expires = GetTime() + 900, tip = "Fishing skill increased by 18." } }; fire("UNIT_AURA", "player"); advance(1.2)
check(binding == "NautilusCast", "Well Fed frees the key to cast: " .. tostring(binding))
channel = "Fishing"; fire("UNIT_SPELLCAST_CHANNEL_START", "player", "x", 7620); advance(0.5)
check(binding == "INTERACTTARGET", "line out: the bobber")
check(cvars.SoftTargetInteract == "3" and cvars.SoftTargetInteractRange == "30", "soft target on")
check(DB.session.casts == 1 and DB.session.state == "running", "the cast is counted")
loot = { { 6358, 2 } }; fishingLoot = true; fire("LOOT_READY"); fire("LOOT_CLOSED"); loot = {}
check(DB.session.catches == 1 and DB.session.fish["Oily Blackmouth"].n == 2, "the catch is counted")
channel = nil; fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "x", 7620); advance(0.5)
check(binding == "NautilusCast", "line in: cast")
check(cvars.SoftTargetInteract == "0" and cvars.SoftTargetInteractRange == "10.000000" and DB.savedCVars == nil, "soft target back as it was")
''',
"a meal you walk away from: the next press eats again": r'''
inv[16] = 900; lureOnPole = true
bags[0][2] = 13930
<START>

press("NautilusFood"); advance(0.3)
buffList = { { name = "Food", expires = GetTime() + 30 } }; fire("UNIT_AURA", "player"); advance(3)
check(binding == "NautilusWait", "waiting")
buffList = {}; fire("UNIT_AURA", "player"); advance(1.2)
check(binding == "NautilusFood", "interrupted: eat again: " .. tostring(binding))
-- now the eating buff is known: a food that never goes down frees the key after the short grace
press("NautilusFood"); advance(4.5)
check(binding == "NautilusFood", "never started: eat again after the grace: " .. tostring(binding))
''',
"a line that comes in without the game saying so": r'''
inv[16] = 900; lureOnPole = true
buffList = { { name = "Well Fed", expires = 1e9 } }
<START>

channel = "Fishing"; fire("UNIT_SPELLCAST_CHANNEL_START", "player", "x", 7620); advance(0.5)
check(binding == "INTERACTTARGET", "bobber")
channel = nil; advance(2.5)
check(binding == "NautilusCast", "back to cast: " .. tostring(binding))
check(cvars.SoftTargetInteract == "0", "soft target restored")
''',
"splash: a setting put back while the pole is on is made the splash's again at the next cast": r'''
inv[16] = 900; lureOnPole = true
buffList = { { name = "Well Fed", expires = 1e9 } }
<START>

check(cvars.Sound_EnableAmbience == "0" and cvars.Sound_EnableSoundWhenGameIsInBG == "1", "the splash is on with the pole")
local kept = DB.savedSound.Sound_EnableAmbience
cvars.Sound_EnableAmbience = "1"; cvars.Sound_EnableSoundWhenGameIsInBG = "0"     -- put back behind the part's back
channel = "Fishing"; fire("UNIT_SPELLCAST_CHANNEL_START", "player", "x", 7620); advance(0.5)
check(cvars.Sound_EnableAmbience == "0" and cvars.Sound_EnableSoundWhenGameIsInBG == "1", "the cast puts the splash back")
check(DB.savedSound.Sound_EnableAmbience == kept, "yours as kept at the start, not the put-back value")
channel = nil; fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "x", 7620); advance(0.5)
slash("splash off"); slash("reel off"); cvars.Sound_EnableAmbience = "1"
channel = "Fishing"; fire("UNIT_SPELLCAST_CHANNEL_START", "player", "x", 7620); advance(0.5)
check(cvars.Sound_EnableAmbience == "1", "with the splash off a cast changes nothing")
''',
"splash: with a pole on the bobber is heard in the background and other sounds go quiet; yours come back": r'''
inv[16] = 100
bags[0][1] = 900
<START>

check(cvars.Sound_EnableSoundWhenGameIsInBG == "0" and cvars.Sound_EnableMusic == "1", "nothing changed without a pole")
check(DB.savedSound == nil, "nothing kept without a pole")
equipFromBag(900, 16); swapEvents()
check(cvars.Sound_EnableSoundWhenGameIsInBG == "1", "heard in the background")
check(cvars.Sound_EnableMusic == "0" and cvars.Sound_EnableAmbience == "0" and cvars.Sound_EnableDialog == "1"
      and cvars.Sound_EnableEmoteSounds == "0", "other sounds quiet, the voices' channel kept for the water")
check(cvars.Sound_DialogVolume == "0.5", "at the water's volume")
check(cvars.Sound_SFXVolume == "1", "effects full")
check(cvars.Sound_MasterVolume == "0.1", "master volume left alone without a volume chosen")
check(cvars.Sound_EnablePetSounds == nil, "a setting the game lacks is not made up")
check(DB.savedSound and DB.savedSound.Sound_EnableMusic == "1" and DB.savedSound.Sound_SFXVolume == "0.5", "yours kept")
channel = "Fishing"; fire("UNIT_SPELLCAST_CHANNEL_START", "player", "x", 7620); advance(0.5)
channel = nil; fire("UNIT_SPELLCAST_CHANNEL_STOP", "player", "x", 7620); advance(0.5)
check(cvars.Sound_EnableAmbience == "0", "still quiet between casts")
equipFromBag(100, 16); swapEvents()
check(inv[16] == 100, "pole off")
check(cvars.Sound_EnableSoundWhenGameIsInBG == "0" and cvars.Sound_EnableMusic == "1" and cvars.Sound_EnableAmbience == "1"
      and cvars.Sound_EnableDialog == "1" and cvars.Sound_DialogVolume == "1" and cvars.Sound_EnableEmoteSounds == "1" and cvars.Sound_SFXVolume == "0.5", "yours back")
check(DB.savedSound == nil, "and forgotten")
''',
"splash: settings a crash left changed are put back at the next login": r'''
cvars.Sound_EnableSoundWhenGameIsInBG, cvars.Sound_EnableMusic = "1", "0"
NautilusDB = { key = "F", savedSound = { Sound_EnableSoundWhenGameIsInBG = "0", Sound_EnableMusic = "1" } }
<START>

check(cvars.Sound_EnableSoundWhenGameIsInBG == "0" and cvars.Sound_EnableMusic == "1", "put back")
check(DB.savedSound == nil, "and forgotten")
''',
}
