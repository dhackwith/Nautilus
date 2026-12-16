--[[ Nautilus: one key for fishing, and a shell that grows with what you catch.

     With a fishing pole on and out of a fight, each press of the fishing key does one thing, the first that applies:
       1. line is out            -> pick up the bobber
       2. pole has no lure       -> put a lure on
       3. no Well Fed buff       -> eat fishing food
       4. otherwise              -> cast Fishing
     Every action is a key press of the player's own; the addon only decides what the next press does.

     This file is the fishing: the key, the gear, the sounds, the session and its worth. It is started at login by
     N.Engine(), which answers the table the window is drawn from. Shell.lua draws a shell, Window.lua the rest.

     Forever Armoury has a fishing part of its own that does the same. With that on, Nautilus leaves the key, the gear
     and the sounds to it and only grows the shell (N.Elsewhere).

     Parts of this file come from Forever Armoury's addon, MIT License, Copyright (c) 2026 Michael Healy. ]]

local ADDON, N = ...
local HERE = "Interface\\AddOns\\" .. ADDON .. "\\"

local function out(text)
  local chat = DEFAULT_CHAT_FRAME or ChatFrame1
  chat:AddMessage(tostring(text))
end
local function say(msg) out("|cffe8c9a0Nautilus:|r " .. msg) end
N.Say = say

local function cvarGet(n) return (C_CVar and C_CVar.GetCVar and C_CVar.GetCVar(n)) or (GetCVar and GetCVar(n)) end
-- "10" and "10.000000" are the same setting
local function cvarSame(a, b)
  return a == b or (tonumber(a) ~= nil and tonumber(a) == tonumber(b))
end
-- true when the setting now has the value
local function cvarSet(n, v)
  if v == nil or cvarGet(n) == nil then return false end
  if C_CVar and C_CVar.SetCVar then pcall(C_CVar.SetCVar, n, tostring(v)) else pcall(SetCVar, n, tostring(v)) end
  return cvarSame(cvarGet(n), tostring(v))
end
local function deepCopy(t)
  if type(t) ~= "table" then return t end
  local copy = {}
  for k, v in pairs(t) do copy[k] = deepCopy(v) end
  return copy
end

-- The addon that has the fishing key already, by name; nil when Nautilus has it.
function N.Elsewhere()
  local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
  if not loaded then return nil end
  if loaded("ForeverArmouryFishing") then return "Forever Armoury Fishing" end
  local db = loaded("ForeverArmoury") and ForeverArmouryDB
  if type(db) == "table" and type(db.parts) == "table" and db.parts.fishing then return "Forever Armoury" end
end
local elsewhere = N.Elsewhere

-- A copper amount, short: 56.5g, or silver (45s) or copper (8c) below a gold.
local function gold(copper)
  copper = math.floor((copper or 0) + 0.5)
  if copper >= 10000 then return (("%.1f"):format(copper / 10000):gsub("%.0$", "")) .. "g" end
  if copper >= 100 then return math.floor(copper / 100) .. "s" end
  return copper .. "c"
end
local function clock(sec)
  sec = math.floor(sec)
  if sec < 3600 then return ("%d:%02d"):format(math.floor(sec / 60), sec % 60) end
  return ("%d:%02d:%02d"):format(math.floor(sec / 3600), math.floor(sec / 60) % 60, sec % 60)
end
N.Gold, N.Clock = gold, clock

--[[ The whole engine, run once. ]]
function N.Engine()
  if type(NautilusDB) ~= "table" then NautilusDB = {} end
  local DB = NautilusDB

  local DEFAULTS = {
    key = "",           -- no key until you choose one: nothing is bound on the addon's own word
    lure = "auto",      -- "auto", "off" or an item id
    food = "auto",      -- "auto", "off" or an item id
    autoLoot = true, shown = true,
    gear = true,        -- put the fishing gear on when the pole goes on, and your own back when it comes off
    gloves = "auto",    -- "auto" (the pair with the most Fishing), "off" or an item id
    splash = true,      -- while the pole is on: the bobber heard with the game in the background, other sounds down
    reel = true, reelLevel = 0.5,      -- the reel's clicks while the line is out, and how loud
    sound = true,       -- a sound when a lure or a meal starts and is done
    days = {},          -- a shell a day, oldest first (see today)
    -- total: everything the line brought in, clams and crates included; what is in them is not caught
    -- seq: the shell, a chamber a catch, oldest first: "item id:how many", or "-" for one that got away
    session = { state = "idle", elapsed = 0, casts = 0, catches = 0, away = 0, total = 0, fish = {}, seq = {} },
  }
  local CHAMBERS = 84   -- a shell's chambers kept: more would be too small to see

  -- lures, best first: item id, Fishing skill needed to use it
  local LURES = { { 6533, 100 }, { 6532, 100 }, { 7307, 100 }, { 6530, 50 }, { 6811, 50 }, { 6529, 0 } }
  -- foods that give Fishing skill in WoW Forever (as Well Fed, for 15 minutes), best first: item id, level needed
  local FOODS = {
    { 8957, 45 },     -- Spinefin Halibut        +18
    { 13930, 35 },    -- Filet of Redgill        +18
    { 4594, 25 },     -- Rockscale Cod           +12
    { 4593, 15 },     -- Bristle Whisker Catfish +8
    { 5476, 5 },      -- Fillet of Frenzy        +5
    { 6316, 5 },      -- Loch Frenzy Delight     +3
  }
  local LURE_BONUS = { [263] = 25, [264] = 50, [265] = 75, [266] = 100 }   -- by the pole's lure enchant
  local WELL_FED = "Well Fed"
  local EATING = "Food"           -- the buff you have while you sit and eat
  local EAT_SECONDS = 10          -- Well Fed comes after 10 seconds of eating
  local EAT_GRACE = 3             -- after the press, how long the eating buff has to show up (once it has been seen at all)

  local function spellName(id)
    return (C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)) or (GetSpellInfo and GetSpellInfo(id))
  end
  local FISHING = spellName(7620) or "Fishing"
  local ESCAPED = ERR_FISH_ESCAPED or "Your fish got away!"

  ------------------------------------------------------------------------
  -- game helpers
  ------------------------------------------------------------------------
  local function itemCount(id)
    return (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id)) or (GetItemCount and GetItemCount(id)) or 0
  end
  local function itemInstant(id)
    if C_Item and C_Item.GetItemInfoInstant then return C_Item.GetItemInfoInstant(id) end
    if GetItemInfoInstant then return GetItemInfoInstant(id) end
  end
  local function itemName(id)
    local n = (C_Item and C_Item.GetItemInfo and C_Item.GetItemInfo(id)) or (GetItemInfo and GetItemInfo(id))
    return n or ("item " .. id)
  end
  local function hasPole()
    local id = GetInventoryItemID("player", 16)
    if not id then return false end
    local _, _, _, _, _, class, sub = itemInstant(id)
    return class == 2 and sub == 20
  end
  local function lureOn() return GetWeaponEnchantInfo() == true end
  -- Your buffs. In a fight (and wherever else the game keeps auras secret) an addon may not read
  -- them, and trying raises an error: there the last reading is used instead.
  local function aurasReadable()
    if InCombatLockdown() then return false end
    if C_Secrets and C_Secrets.ShouldAurasBeSecret then
      local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
      if not ok or secret then return false end
    end
    return true
  end
  local buffCache, buffCacheAt = { byName = {}, n = 0 }, -1
  local function buffs()
    local now = GetTime()
    if now - buffCacheAt < 0.3 or not aurasReadable() then return buffCache end
    local fresh = { byName = {}, n = 0 }     -- name -> when it runs out (0: it doesn't), and how many there are
    local ok = pcall(function()
      for i = 1, 40 do
        local n, expires
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
          local a = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
          if a then n, expires = a.name, a.expirationTime end
        elseif UnitBuff then
          local _
          n, _, _, _, _, expires = UnitBuff("player", i)
        end
        if not n then break end
        fresh.byName[n] = type(expires) == "number" and expires or 0
        fresh.n = i
      end
    end)
    if ok then buffCache, buffCacheAt = fresh, now end
    return buffCache
  end
  local function hasBuff(name) return buffs().byName[name] ~= nil end
  -- seconds a buff of yours has left; nil when you don't have it
  local function buffLeft(name)
    local expires = buffs().byName[name]
    if expires == nil then return nil end
    return expires > 0 and math.max(0, expires - GetTime()) or 0
  end
  local function fishingSkill()
    -- this client lists professions the newer way; the skill list is the older clients' way
    if GetProfessions and GetProfessionInfo then
      local _, _, _, fish = GetProfessions()
      if fish then
        local _, _, rank, _, _, _, _, bonus = GetProfessionInfo(fish)
        if type(rank) == "number" then return rank, type(bonus) == "number" and bonus or 0 end
      end
    end
    if not (GetNumSkillLines and GetSkillLineInfo) then return nil end
    for i = 1, GetNumSkillLines() do
      local name, _, _, rank, _, bonus = GetSkillLineInfo(i)
      if name == FISHING then return rank, bonus or 0 end
    end
  end

  -- What gear, the lure and buffs add to Fishing. The game's own bonus number is 0 on this client,
  -- so it is read from the tooltips: "Equip: Increased Fishing +35.", "Fishing Lure (+75 Fishing Skill)",
  -- "... gain 18 Fishing Skill".
  local scanTip
  local function tooltipLines(kind, a, b)
    if C_TooltipInfo then
      local data
      if kind == "inv" and C_TooltipInfo.GetInventoryItem then data = C_TooltipInfo.GetInventoryItem("player", a)
      elseif kind == "bag" and C_TooltipInfo.GetBagItem then data = C_TooltipInfo.GetBagItem(a, b)
      elseif kind == "link" and C_TooltipInfo.GetHyperlink then data = C_TooltipInfo.GetHyperlink(a)
      elseif kind == "buff" and C_TooltipInfo.GetUnitBuff then data = C_TooltipInfo.GetUnitBuff("player", a) end
      if data and data.lines then
        local out = {}
        for _, l in ipairs(data.lines) do out[#out + 1] = l.leftText end
        return out
      end
    end
    scanTip = scanTip or CreateFrame("GameTooltip", "NautilusScan", nil, "GameTooltipTemplate")
    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE"); scanTip:ClearLines()
    if kind == "inv" then scanTip:SetInventoryItem("player", a)
    elseif kind == "bag" then scanTip:SetBagItem(a, b)
    elseif kind == "link" then scanTip:SetHyperlink(a)
    else scanTip:SetUnitBuff("player", a) end
    local out = {}
    for i = 1, scanTip:NumLines() do
      local fs = _G["NautilusScanTextLeft" .. i]
      out[#out + 1] = fs and fs:GetText()
    end
    return out
  end
  local function fishingLines(kind, a, b)
    local ok, lines = pcall(tooltipLines, kind, a, b)
    local out = {}
    if ok and type(lines) == "table" then
      for _, t in ipairs(lines) do
        if type(t) == "string" and t:find(FISHING, 1, true) and not t:find("^Requires") then out[#out + 1] = t end
      end
    end
    return out
  end
  local bonusAt, bonusWas = 0, nil
  local function fishingBonuses()
    local now = GetTime()
    if bonusWas and now - bonusAt < 1 then return bonusWas end
    local gear, lure, buffs_ = 0, 0, 0
    for slot = 1, 19 do
      if GetInventoryItemID("player", slot) then
        for _, t in ipairs(fishingLines("inv", slot)) do
          if t:find("Lure", 1, true) then
            if slot == 16 then lure = tonumber(t:match("(%d+)")) or 0 end    -- the lure on the pole
          else
            gear = gear + (tonumber(t:match("%+%s*(%d+)")) or 0)
          end
        end
      end
    end
    if lureOn() then
      local _, _, _, enchant = GetWeaponEnchantInfo()
      lure = LURE_BONUS[enchant or 0] or lure
    else
      lure = 0
    end
    if aurasReadable() then
      for i = 1, buffs().n do
        for _, t in ipairs(fishingLines("buff", i)) do
          buffs_ = buffs_ + (tonumber(t:match("(%d+)")) or 0)
          break
        end
      end
    elseif bonusWas then
      buffs_ = bonusWas.buffs       -- can't be read now: as it last was
    end
    bonusAt, bonusWas = now, { gear = gear, lure = lure, buffs = buffs_ }
    return bonusWas
  end

  local skipLure, skipFood = false, false   -- given up on for now (it kept failing)
  local function pickLure()
    if DB.lure == "off" or skipLure then return nil end
    if type(DB.lure) == "number" then return itemCount(DB.lure) > 0 and DB.lure or nil end
    local skill = fishingSkill()
    for _, l in ipairs(LURES) do
      if itemCount(l[1]) > 0 and (not skill or skill >= l[2]) then return l[1] end
    end
  end
  local function pickFood()
    if DB.food == "off" or skipFood then return nil end
    if type(DB.food) == "number" then return itemCount(DB.food) > 0 and DB.food or nil end
    local level = UnitLevel("player") or 60
    for _, f in ipairs(FOODS) do
      if itemCount(f[1]) > 0 and level >= f[2] then return f[1] end
    end
  end

  ------------------------------------------------------------------------
  -- the key
  ------------------------------------------------------------------------
  local owner = CreateFrame("Frame", "NautilusBinds", UIParent)
  local function secureButton(name)
    local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    b:RegisterForClicks("AnyUp", "AnyDown")
    return b
  end
  local castBtn = secureButton("NautilusCast")
  castBtn:SetAttribute("type", "spell")
  castBtn:SetAttribute("spell", FISHING)
  local lureBtn = secureButton("NautilusLure")
  lureBtn:SetAttribute("type", "macro")
  local foodBtn = secureButton("NautilusFood")
  foodBtn:SetAttribute("type", "macro")
  local waitBtn = CreateFrame("Button", "NautilusWait", UIParent)   -- does nothing: the key while you eat

  local channeling = false
  local eatPressedAt           -- a meal is on: when the key ate (nil: not eating)
  local eatStartedAt           -- when the eating buff showed up
  local eatSeenAt              -- when the eating buff was last seen
  local applying = false       -- a lure is going on

  -- A sound when a lure or a meal starts and another when it is done, on the Master channel so they
  -- are heard whatever the effects and music volumes are.
  -- Quiet interface sounds, none of them one the game uses for whispers or alerts.
  local CUES = { start = 862, done = 3175 }
  local function cue(kind)
    if not (DB.sound and PlaySound) or elsewhere() then return end
    pcall(PlaySound, CUES[kind], "Master")
  end
  local mode                   -- what the key does now: "bobber", "lure", "food", "wait", "cast" or nil
  local modeItem, lastFood     -- the lure or food the key uses now, and the food eaten last (for "wait")
  local refresh                -- asks for the window to be redrawn, set further down
  local gearToggle             -- fishing gear on, or your own back, set further down

  -- The key picks up the bobber with "interact with target", which only reaches objects the game
  -- soft-targets. The game's defaults have that off (SoftTargetInteract 0), only straight ahead
  -- (Arc 0) and only out to 10 yards, and a bobber lands further out than that. So while the line is
  -- out these are turned on, and your own settings are put back when it comes in.
  -- Your settings are kept in the saved variables, not just in memory, so that after a crash or a
  -- disconnect mid-cast they are put back at the next login. Some of these settings can't be changed
  -- in a fight: then they go back when the fight ends.
  local SOFT = { SoftTargetInteract = 3, SoftTargetInteractArc = 2, SoftTargetInteractRange = 30,
                 SoftTargetIconGameObject = 1, SoftTargetIconInteract = 1 }
  local function softTarget(on)
    if on then
      if InCombatLockdown() or elsewhere() then return end
      if not DB.savedCVars then
        DB.savedCVars = {}
        for n in pairs(SOFT) do DB.savedCVars[n] = cvarGet(n) end
      end
      for n, v in pairs(SOFT) do cvarSet(n, v) end
    elseif DB.savedCVars then
      if InCombatLockdown() then return end    -- PLAYER_REGEN_ENABLED tries again
      local all = true
      for n, v in pairs(DB.savedCVars) do
        if not cvarSet(n, v) then all = false end
      end
      if all then DB.savedCVars = nil end      -- otherwise kept, to try again later
    end
  end

  -- The splash: while a pole is on, the game keeps playing sound when another window is in front, and music,
  -- ambience, voices, emotes and pets go quiet so the bobber's splash stands out; effects go to full. Your own settings are kept in the saved
  -- variables, like the soft-target ones, and put back when the pole comes off, at logout and at the next login
  -- after a crash. A setting this game doesn't have is left alone.
  local SPLASH = { Sound_EnableSoundWhenGameIsInBG = 1, Sound_EnableMusic = 0, Sound_EnableAmbience = 0,
                   Sound_EnableDialog = 0, Sound_EnableEmoteSounds = 0, Sound_EnablePetSounds = 0, Sound_SFXVolume = 1 }
  -- The reel (below) plays on the voices' channel, the one with a volume of its own that nothing else uses at the
  -- water's edge: with it on that channel is on, at the reel's volume, whether or not the splash is.
  local reel = {}
  function reel.want()
    local want = {}
    if DB.splash then
      for n, v in pairs(SPLASH) do want[n] = v end
    end
    if DB.reel then
      want.Sound_EnableSoundWhenGameIsInBG = 1
      want.Sound_EnableDialog = 1
      want.Sound_DialogVolume = DB.reelLevel
    end
    return want
  end
  local function splash(on)
    if on and (DB.splash or DB.reel) and not elsewhere() then
      DB.savedSound = DB.savedSound or {}
      local want = reel.want()
      for n, v in pairs(DB.savedSound) do      -- what is no longer wanted (the splash or the reel turned off) goes back
        if want[n] == nil and cvarSet(n, v) then DB.savedSound[n] = nil end
      end
      for n, v in pairs(want) do
        if DB.savedSound[n] == nil then DB.savedSound[n] = cvarGet(n) end
        cvarSet(n, v)
      end
    elseif DB.savedSound then
      local all = true
      for n, v in pairs(DB.savedSound) do
        if not cvarSet(n, v) then all = false end
      end
      if all then DB.savedSound = nil end      -- otherwise kept, to try again later
    end
  end

  -- At each cast, with the splash on and a pole on: any of its settings put back since (by the game at a login, the
  -- options, another addon) are made the splash's again. Yours, kept when it started, stay as they were kept.
  local function splashKeep()
    if not ((DB.splash or DB.reel) and hasPole()) or elsewhere() then return end
    for n, v in pairs(reel.want()) do
      local now = cvarGet(n)
      if now ~= nil and not cvarSame(now, tostring(v)) then splash(true); return end
    end
  end

  local function setSplash(v)
    DB.splash = v and true or false
    splash(hasPole())
    say("splash " .. (DB.splash and "on: with a pole on, the bobber is heard with the game in the background and other sounds go quiet." or "off: your sound settings are as you had them."))
  end

  -- The reel's clicks, heard from the cast until the line comes in, so that with your eyes elsewhere you know by ear
  -- whether you are fishing: a few soft ones about once a second with a longer pause now and then. They are cut from
  -- a recording of a real fly reel by paulprit (freesound.org/people/paulprit/packs/28410, CC0).
  local REELS = 6             -- Sounds/flyreel1.mp3 ... flyreel6.mp3
  function reel.stop(fade)
    reel.turning = nil
    if reel.handle and StopSound then pcall(StopSound, reel.handle, fade or 400) end
    reel.handle = nil
  end
  function reel.sync()
    if not (channeling and DB.reel) or elsewhere() then
      if reel.turning then reel.stop() end
      return
    end
    if not reel.turning then
      reel.turning = {}
      reel.turn(reel.turning, 0.6)         -- after the cast's own sound
    end
  end
  -- The reel turned after `wait` seconds and again and again, until `turning` is no longer the one at work. Never the
  -- same turn twice running.
  function reel.turn(turning, wait)
    C_Timer.After(wait, function()
      if reel.turning ~= turning then return end
      local n = math.random(REELS - 1)
      if n >= (reel.last or REELS) then n = n + 1 end
      reel.last = n
      local ok, will, handle = pcall(PlaySoundFile, HERE .. "Sounds\\flyreel" .. n .. ".mp3", "Dialog")
      reel.handle = ok and will and handle or nil
      reel.turn(turning, math.random() < 0.25 and 2 + math.random() * 1.5 or 0.85 + math.random() * 0.4)
    end)
  end
  function reel.set(v)
    DB.reel = v and true or false
    splash(hasPole())
    reel.sync()
    say("reel " .. (DB.reel and "on: heard while your line is out." or "off."))
  end

  -- The meal is followed by its buffs: the key waits while the eating buff is on and Well Fed hasn't
  -- come yet. Well Fed ends the wait (casting then stops the eating, which no longer matters). The
  -- eating buff gone without Well Fed means you stood up or moved: the next press eats again. A food
  -- that was eaten the full 10 seconds and gave no Well Fed, or that never went down, counts against it.
  -- Until the eating buff has been seen once under the name above, a meal with no such buff is not
  -- taken for one that never went down: it gets the full 10 seconds, and Well Fed alone decides.
  local foodTries = 0
  local function foodFailed()
    foodTries = foodTries + 1
    if foodTries >= 2 then
      skipFood = true
      say("no Well Fed buff after eating twice, so the key leaves food alone. /nautilus food auto to try again.")
    end
  end
  local function eatCheck()
    if not eatPressedAt then return end
    if not aurasReadable() then return end     -- the buffs can't be read now: nothing to go by
    local now = GetTime()
    if hasBuff(WELL_FED) then
      eatPressedAt, eatStartedAt, foodTries = nil, nil, 0
      cue("done")
    elseif hasBuff(EATING) then
      eatStartedAt = eatStartedAt or now
      eatSeenAt = now
      DB.eatingSeen = true
    elseif eatStartedAt then
      if eatSeenAt - eatStartedAt >= EAT_SECONDS + 1 then foodFailed() end   -- ate long enough for it
      eatPressedAt, eatStartedAt = nil, nil                                   -- otherwise only interrupted
    elseif now - eatPressedAt > (DB.eatingSeen and EAT_GRACE or EAT_SECONDS + 1) then
      foodFailed()                                                      -- never started eating
      eatPressedAt = nil
    end
  end

  local function update()
    if InCombatLockdown() then return end
    ClearOverrideBindings(owner)
    mode, modeItem = nil, nil
    local mine = not elsewhere()
    if (mine and DB.key == "") or not hasPole() then
      if refresh then refresh() end
      return
    end
    local key = DB.key
    local function bind(button) if mine then SetOverrideBindingClick(owner, true, key, button) end end
    eatCheck()
    if channeling then
      mode = "bobber"
      softTarget(true)      -- the bobber has to be the thing the interact key reaches
      if mine then SetOverrideBinding(owner, true, key, "INTERACTTARGET") end
    else
      local lure = not lureOn() and pickLure()
      local food = not lure and not eatPressedAt and not hasBuff(WELL_FED) and pickFood()
      if lure then
        mode, modeItem = "lure", lure
        lureBtn:SetAttribute("macrotext", "/use item:" .. lure .. "\n/use 16")
        bind("NautilusLure")
      elseif food then
        mode, modeItem, lastFood = "food", food, food
        foodBtn:SetAttribute("macrotext", "/use item:" .. food)
        bind("NautilusFood")
      elseif eatPressedAt then
        mode = "wait"
        bind("NautilusWait")
      else
        mode = "cast"
        bind("NautilusCast")
      end
    end
    if refresh then refresh() end
  end

  -- Actions happen on the key press. The buttons get a click when the key goes down and another when
  -- it comes up, and the game's own secure buttons act on the down one while "cast on key down"
  -- (ActionButtonUseKeyDown) is on, as it is by default. The scripts below only note the click that
  -- acts, so that the other one is ignored.
  local function actingClick(down)
    local keyDown = cvarGet("ActionButtonUseKeyDown")
    if keyDown == nil then return true end           -- an older client: the first click is the one
    return (down and true or false) == (keyDown ~= "0")
  end

  -- a lure that keeps failing (wrong skill, an error) must not hold the key for good
  local lureTries, lureAt = 0, 0
  lureBtn:SetScript("PreClick", function(_, _, down)
    if not actingClick(down) then return end
    local now = GetTime()
    if now - lureAt < 7 then return end       -- the same try: putting a lure on takes a few seconds
    lureAt = now
    lureTries = lureTries + 1
    if lureTries > 3 then
      skipLure = true
      say("the lure didn't go on after 3 tries, so the key leaves lures alone. /nautilus lure auto to try again.")
      C_Timer.After(0, update)
    else
      applying = true
      cue("start")
    end
  end)

  foodBtn:SetScript("PreClick", function(_, _, down)
    if not actingClick(down) or eatPressedAt then return end
    eatPressedAt, eatStartedAt = GetTime(), nil
    cue("start")
    C_Timer.After(0.1, update)
  end)

  local waitSaid = 0
  waitBtn:RegisterForClicks("AnyDown")
  waitBtn:SetScript("OnClick", function()
    local now = GetTime()
    if eatPressedAt and now - waitSaid > 3 then
      waitSaid = now
      local left = EAT_SECONDS - (now - (eatStartedAt or eatPressedAt))
      say(("eating, %d seconds to Well Fed."):format(math.max(0, math.ceil(left))))
    end
  end)

  ------------------------------------------------------------------------
  -- the session: catch and timer
  ------------------------------------------------------------------------
  local function S() return DB.session end

  local function sessionReset()
    DB.session = deepCopy(DEFAULTS.session)
  end

  -- What a clam, a crate or a trunk caught this session holds counts as the session's too. The item
  -- just opened from the bags is noted, and loot that follows it within a few seconds is its contents.
  local openedName, openedAt = nil, 0
  local function noteOpened(bag, slot)
    local getID = (C_Container and C_Container.GetContainerItemID) or GetContainerItemID
    local ok, id = pcall(getID, bag, slot)
    if ok and id then openedName, openedAt = itemName(id), GetTime() end
  end
  if C_Container and C_Container.UseContainerItem then pcall(hooksecurefunc, C_Container, "UseContainerItem", noteOpened) end
  if UseContainerItem then pcall(hooksecurefunc, "UseContainerItem", noteOpened) end
  -- Is the loot now open what an item held? true and the item's name when it is one caught this
  -- session; true alone when the game says the loot is an item's and a pole is on (the opening
  -- wasn't seen); false otherwise.
  local function openedLoot()
    local s = S()
    if s.state ~= "running" then return false end
    if openedName and GetTime() - openedAt < 3 then
      if s.fish[openedName] then return true, openedName end
      return false           -- something else from your bags, not a catch of this session
    end
    if hasPole() and GetLootSourceInfo and GetNumLootItems() > 0 then
      local ok, guid = pcall(GetLootSourceInfo, 1)
      if ok and type(guid) == "string" and guid:find("^Item%-") then return true end
    end
    return false
  end

  local lootSeen = false
  -- from: nil for a catch; otherwise loot out of an opened item, whose name it is when known
  local logLoot, logCaught, logCast, logAway      -- the day's shell takes what was caught (set further down, with the prices)
  local grew                    -- tells the window the shell has a new chamber
  local function recordLoot(opened, from)
    if lootSeen then return end
    lootSeen = true
    local s = S()
    if s.state == "running" and not opened then
      s.catches = (s.catches or 0) + 1
      if lureOn() then          -- Luremaster, as it turns out: catches with a lure on, and those that brought two or more
        s.lureCatches = (s.lureCatches or 0) + 1
        local got = 0          -- the extra fish may come in the same slot or a slot of its own
        for i = 1, GetNumLootItems() do got = got + (tonumber(select(3, GetLootSlotInfo(i))) or 1) end
        if got >= 2 then s.lureExtra = (s.lureExtra or 0) + 1 end
      end
    end
    if not opened then logCaught() end
    -- the clam or crate opened is used up: its contents take its place in the count
    local box = opened and from and s.fish[from]
    if box then
      box.n = box.n - 1
      if box.n <= 0 then
        s.fish[from] = nil
      end
    end
    for i = 1, GetNumLootItems() do
      local link = GetLootSlotLink(i)
      local icon, name, qty = GetLootSlotInfo(i)
      if link and name then logLoot(link, name, tonumber(qty) or 1) end
      if link and name and s.state == "running" then
        local f = s.fish[name]
        if not f then f = { n = 0, icon = icon, link = link }; s.fish[name] = f end
        f.n = f.n + (tonumber(qty) or 1)
        if not opened then s.total = (s.total or 0) + (tonumber(qty) or 1) end    -- caught, not found in a clam
      end
    end
    if DB.autoLoot and not opened and not elsewhere() then
      for i = GetNumLootItems(), 1, -1 do LootSlot(i) end
    end
  end

  ------------------------------------------------------------------------
  -- what it is worth
  ------------------------------------------------------------------------
  -- A clam, a crate or a trunk is there to be opened: it counts for nothing itself, and what is in
  -- it counts once it is opened. Told by the "<Right Click to Open>" line of its tooltip.
  -- A locked chest ("Locked" in its tooltip) is opened only once a rogue or a key has unlocked it, often
  -- on another character: it is worth its auction price if it has one, otherwise nothing, and said to be locked.
  local OPEN_LINE = ITEM_OPENABLE or "<Right Click to Open>"
  local LOCKED_LINE = LOCKED or "Locked"
  -- The containers the line brings in, by item id, for when the tooltip isn't there yet or words it otherwise.
  local CONTAINERS = {
    [7973] = "open", [5523] = "open", [5524] = "open", [15874] = "open",          -- clams
    [6351] = "open", [6352] = "open", [6353] = "open", [6357] = "open",           -- crates and a small chest
    [13874] = "open", [21113] = "open", [21150] = "open", [21228] = "open",       -- crates and trunks
    [6354] = "locked", [6355] = "locked", [13875] = "locked", [13918] = "locked", -- locked chests
  }
  local openable = {}
  -- "open", "locked" or false, and whether that is known yet (false while the tooltip hasn't loaded)
  local function opening(link)
    if openable[link] ~= nil then return openable[link], true end
    local found = CONTAINERS[tonumber(tostring(link):match("item:(%d+)")) or 0] or false
    local ok, lines = pcall(tooltipLines, "link", link)
    local ready = ok and type(lines) == "table" and #lines > 1
    if ready then
      for _, t in ipairs(lines) do
        if type(t) == "string" then
          if t:find(LOCKED_LINE, 1, true) == 1 or t:find("Lockpicking", 1, true) then found = "locked"
          elseif not found and (t == OPEN_LINE or t:find("Click to Open", 1, true)) then found = "open" end
        end
      end
      openable[link] = found      -- kept once the tooltip was really there
    end
    return found, ready or found ~= false
  end
  -- What one of an item fetches, and where that price came from: "ah" (Auctionator's) or "vendor" (the vendor's, with
  -- none from the auction house). Nil when the game hasn't the item yet.
  local function priceOf(link)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if api and api.GetAuctionPriceByItemLink then
      local ok, price = pcall(api.GetAuctionPriceByItemLink, ADDON, link)
      if ok and type(price) == "number" and price > 0 then return price, "ah" end
    end
    local sell = tonumber(select(11, (C_Item and C_Item.GetItemInfo or GetItemInfo)(link)))
    return sell or 0, "vendor"
  end

  -- The prices are looked up again only when the catch changes, or every 30 seconds for new scans.
  local VALUE_EVERY = 30
  local valueKey, valueAt, valueWas
  -- each kind's price as last looked up, by name: { each = copper, from = "ah" | "vendor" | "open" | "locked" }
  local each = {}
  -- What the catch fetches, how many kinds at the vendor's price, how many to open and how many locked.
  local function sessionValue()
    -- the catch as it stands: a clam opened for a pearl leaves the count the same, so every kind is in it
    local parts = {}
    for name, f in pairs(S().fish) do parts[#parts + 1] = name .. "=" .. f.n end
    table.sort(parts)
    local key = tostring(S()) .. ":" .. table.concat(parts, ",")
    if key == valueKey and GetTime() - valueAt < VALUE_EVERY then return unpack(valueWas) end
    local total, vendor, closed, locked = 0, 0, 0, 0
    local unsure = false      -- a tooltip not loaded yet: looked at again in a second, not in 30
    each = {}
    for name, f in pairs(S().fish) do
      local kind, known = false, true
      if f.link then kind, known = opening(f.link) end
      if not known then unsure = true end
      local price, from
      if f.link and kind ~= "open" then price, from = priceOf(f.link) end
      local priced = from == "ah"
      if kind == "open" then
        closed = closed + f.n
        each[name] = { each = 0, from = "open" }         -- worth what is in it
      elseif priced then
        total = total + price * f.n
        each[name] = { each = price, from = from }
      elseif kind == "locked" then
        locked = locked + f.n
        each[name] = { each = 0, from = "locked" }
      elseif f.link then
        total = total + (price or 0) * f.n
        vendor = vendor + 1
        each[name] = { each = price or 0, from = "vendor" }
      end
    end
    valueKey, valueAt, valueWas = key, unsure and (GetTime() - VALUE_EVERY + 1) or GetTime(), { total, vendor, closed, locked }
    return total, vendor, closed, locked
  end

  -- A shell a day, kept apart from the session (Reset doesn't touch it): DB.days = { { d = "2026-12-13", zone, sub (where
  -- the last cast was), casts, away, value (copper, at the prices when caught), seq (as the session's) }, ... }.
  local DAYS = 365
  local function today()
    local d = date("%Y-%m-%d")
    local day = DB.days[#DB.days]
    if not day or day.d ~= d then
      day = { d = d, zone = "", sub = "", casts = 0, away = 0, value = 0, seq = {} }
      DB.days[#DB.days + 1] = day
      while #DB.days > DAYS do table.remove(DB.days, 1) end
    end
    return day
  end
  local function chamber(what)
    for _, seq in ipairs({ S().state == "running" and S().seq or false, today().seq }) do
      if seq then
        seq[#seq + 1] = what
        while #seq > CHAMBERS do table.remove(seq, 1) end
      end
    end
    if grew and S().state == "running" then grew() end
  end
  logCast = function()
    local day = today()
    day.casts = day.casts + 1
    day.zone = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
    day.sub = (GetSubZoneText and GetSubZoneText()) or ""
  end
  logAway = function()
    local day = today()
    day.away = day.away + 1
    chamber("-")
  end
  -- the chamber is the first thing the line brought in, with any more of the same in other slots
  logCaught = function()
    local id, n = nil, 0
    for i = 1, GetNumLootItems() do
      local it = tonumber(tostring(GetLootSlotLink(i)):match("item:(%d+)"))
      id = id or it
      if it and it == id then n = n + (tonumber(select(3, GetLootSlotInfo(i))) or 1) end
    end
    if id then chamber(id .. ":" .. n) end
  end
  logLoot = function(link, _, qty)
    local kind = opening(link)
    if kind == "open" then return end             -- worth what is in it, once opened
    local price, from = priceOf(link)
    if kind == "locked" and from == "vendor" then return end
    local day = today()
    day.value = day.value + (price or 0) * qty
  end

  ------------------------------------------------------------------------
  -- Cooking: Master Chef, and what the catch would fetch cooked
  ------------------------------------------------------------------------
  -- Master Chef is a perk of the Professions Legacy tree (tree 1187, node 110289). Its rank is the
  -- account's, from the tree; its chance of an extra result is read from the perk's own tooltip at that rank.
  -- Luremaster is in the same tree (node 110293): with a lure on, a chance of an extra fish.
  local CHEF_TREE, CHEF_NODE, LURE_NODE = 1187, 110289, 110293
  local COOKING = 185          -- the Cooking skill line
  local function percentIn(lines)
    local first
    for _, t in ipairs(lines or {}) do
      if type(t) == "string" then
        local v = tonumber(t:match("(%d+%.?%d*)%%"))
        if v and t:lower():find("chance", 1, true) then return v / 100 end
        first = first or v
      end
    end
    return first and first / 100 or nil
  end
  local function chanceOf(config, entry, rank)
    if C_TooltipInfo and C_TooltipInfo.GetTraitEntry then
      local ok, data = pcall(C_TooltipInfo.GetTraitEntry, entry, rank)
      if ok and type(data) == "table" and data.lines then
        local lines = {}
        for _, l in ipairs(data.lines) do lines[#lines + 1] = l.leftText end
        local v = percentIn(lines)
        if v then return v end
      end
    end
    -- the perk's spell, as the game words it
    local T = C_Traits
    local ok, e = pcall(T.GetEntryInfo, config, entry)
    local def = ok and type(e) == "table" and e.definitionID
    local ok2, d = pcall(T.GetDefinitionInfo, def)
    local spell = ok2 and type(d) == "table" and d.spellID
    if spell and C_Spell and C_Spell.GetSpellDescription then
      local ok3, text = pcall(C_Spell.GetSpellDescription, spell)
      if ok3 then return percentIn({ text }) end
    end
    return nil
  end
  local perkAt, perkWas = {}, {}
  -- A perk of the Professions tree: { rank, max, chance (0 to 1, nil when the game won't say), known (the tree was read) }
  local function perk(node)
    if perkWas[node] and GetTime() - perkAt[node] < 30 then return perkWas[node] end
    local out = { rank = 0, max = 5 }
    local T = C_Traits
    if T and T.GetConfigIDByTreeID and T.GetNodeInfo then
      local ok, config = pcall(T.GetConfigIDByTreeID, CHEF_TREE)
      local ok2, info
      if ok and config then ok2, info = pcall(T.GetNodeInfo, config, node) end
      if ok2 and type(info) == "table" and tonumber(info.ranksPurchased) then
        out.known = true
        out.rank = tonumber(info.ranksPurchased)
        out.max = tonumber(info.maxRanks) or out.max
        local entry = (type(info.activeEntry) == "table" and info.activeEntry.entryID) or (info.entryIDs and info.entryIDs[1])
        if out.rank == 0 then out.chance = 0
        elseif entry then out.chance = chanceOf(config, entry, out.rank) end
      end
    end
    perkAt[node], perkWas[node] = GetTime(), out
    return out
  end
  local function masterChef() return perk(CHEF_NODE) end
  local function luremaster() return perk(LURE_NODE) end

  -- What the session's catch fetches raw, and cooked: each kind cooked by the recipe of yours that makes the most of it
  -- (Master Chef's extra results counted at its chance, the recipe's other reagents taken off at their price, what is
  -- left over from a cook sold raw). Rows { name, n, raw, cooked = nil without a recipe, into, unpriced = the dish has
  -- no auction price }, the raw total and the cooked total (raw for what has no recipe).
  local function itemLink(id) return select(2, (C_Item and C_Item.GetItemInfo or GetItemInfo)(id)) or ("item:" .. id) end
  local function itemNameOf(id) return ((C_Item and C_Item.GetItemInfo or GetItemInfo)(id)) or ("item " .. id) end
  -- Gear that makes cooking faster, worn or in the bags, by its tooltip (a line about cooking with a percent in it): the
  -- best of them, { speed (0 to 1), name, worn }, or nil. Faster is taken as haste: a cook takes its time / (1 + speed).
  local speedAt, speedWas = -100, nil
  local function cookSpeedOf(lines)
    for _, t in ipairs(lines or {}) do
      if type(t) == "string" and t:lower():find("cook", 1, true) then
        local v = tonumber(t:match("(%d+%.?%d*)%%"))
        if v then return v / 100 end
      end
    end
  end
  local function cookingGear(wornOnly)
    if not wornOnly and speedWas ~= nil and GetTime() - speedAt < 30 then return speedWas or nil end
    local best
    local function try(kind, a, b, id, worn)
      if not id then return end
      local ok, lines = pcall(tooltipLines, kind, a, b)
      local v = ok and cookSpeedOf(lines)
      if v and (not best or v > best.speed) then best = { speed = v, name = itemNameOf(id), worn = worn } end
    end
    for slot = 1, 19 do try("inv", slot, nil, GetInventoryItemID("player", slot), true) end
    if wornOnly then return best end
    local C = C_Container
    if C and C.GetContainerNumSlots and C.GetContainerItemID then
      for bag = 0, 4 do
        for slot = 1, C.GetContainerNumSlots(bag) or 0 do try("bag", bag, slot, C.GetContainerItemID(bag, slot), false) end
      end
    end
    speedAt, speedWas = GetTime(), best or false
    return best
  end
  -- A recipe's time to cook without faster gear, in seconds: DB.cookTimes[recipe] = { base, measured = timed on a real
  -- cook }. The game's cast time is taken when the Cooking window is read; a cook you make times it for real.
  local function cookTimeSeen(recipe, sec, measured)
    if not (recipe and sec and sec > 0) then return end
    DB.cookTimes = DB.cookTimes or {}
    local was = DB.cookTimes[recipe]
    if was and was.measured and not measured then return end
    local worn = cookingGear(true)
    DB.cookTimes[recipe] = { base = sec * (1 + (worn and worn.speed or 0)), measured = measured or nil }
  end
  local function isRecipe(id)
    for _, r in ipairs(DB.cookbook or {}) do if r.recipe == id then return true end end
  end

  -- The recipes you know, read when the Cooking window is open: DB.cookbook = { { recipe, name, out = item id, outN = how
  -- many one cook makes, reagents = { { id, n }, ... } }, ... }, kept until the window is opened again.
  local function readCookbook()
    local T = C_TradeSkillUI
    if not (T and T.GetAllRecipeIDs and T.GetRecipeSchematic and T.GetRecipeInfo) then return end
    local okB, base = pcall(T.GetBaseProfessionInfo or function() end)
    if not (okB and type(base) == "table" and (base.professionID == COOKING or base.parentProfessionID == COOKING)) then return end
    local okI, ids = pcall(T.GetAllRecipeIDs)
    if not okI or type(ids) ~= "table" then return end
    local book = {}
    for _, rid in ipairs(ids) do
      local okR, info = pcall(T.GetRecipeInfo, rid)
      if okR and type(info) == "table" and info.learned then
        local okS, sch = pcall(T.GetRecipeSchematic, rid, false)
        if okS and type(sch) == "table" and sch.outputItemID then
          local reagents = {}
          for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
            local r = slot.reagents and slot.reagents[1]
            if r and r.itemID and slot.required ~= false and (slot.reagentType == nil or slot.reagentType == 1) then
              reagents[#reagents + 1] = { id = r.itemID, n = tonumber(slot.quantityRequired) or 1 }
            end
          end
          if #reagents > 0 then
            book[#book + 1] = { recipe = rid, name = info.name, out = sch.outputItemID, outN = tonumber(sch.quantityMin) or 1, reagents = reagents }
            local okC, sp = pcall(C_Spell and C_Spell.GetSpellInfo or function() end, rid)
            if okC and type(sp) == "table" and tonumber(sp.castTime) then cookTimeSeen(rid, sp.castTime / 1000) end
          end
        end
      end
    end
    if #book > 0 then DB.cookbook = book; DB.cookbookAt = time(); if refresh then refresh() end end
  end

  local function cookedValue(chance)
    local rows, rawTotal, cookedTotal = {}, 0, 0
    for name, f in pairs(S().fish) do
      local id = f.link and tonumber(tostring(f.link):match("item:(%d+)"))
      if id and f.n > 0 and opening(f.link) ~= "open" then
        local each = priceOf(f.link)
        local raw = (each or 0) * f.n
        local best
        for _, r in ipairs(DB.cookbook or {}) do
          local need
          for _, g in ipairs(r.reagents) do if g.id == id then need = g.n end end
          if need then
            local cooks = math.floor(f.n / need)
            local dish, from = priceOf(itemLink(r.out))
            local others = 0
            for _, g in ipairs(r.reagents) do if g.id ~= id then others = others + (priceOf(itemLink(g.id)) or 0) * g.n end end
            local made = cooks * r.outN * (1 + (chance or 0))
            local value = made * (dish or 0) - cooks * others + (f.n - cooks * need) * (each or 0)
            if not best or value > best.cooked then
              best = { cooked = value, into = itemNameOf(r.out), made = made, unpriced = from == "vendor", recipe = r.recipe, cooks = cooks }
            end
          end
        end
        local row = { name = name, n = f.n, raw = raw }
        if best then for k, v in pairs(best) do row[k] = v end end
        rows[#rows + 1] = row
        rawTotal = rawTotal + raw
        row.pays = best and best.cooked > raw
        cookedTotal = cookedTotal + (row.pays and best.cooked or raw)
      end
    end
    table.sort(rows, function(a, b) return (a.cooked or a.raw) > (b.cooked or b.raw) end)
    return rows, rawTotal, cookedTotal
  end

  local function itemIcon(id)
    local get = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
    return id and get and get(id) or nil
  end

  -- What cooking the catch comes to: the rows that can be cooked, what it all fetches with the ones that pay cooked,
  -- and how long that takes (unknown: cooks not timed yet).
  local function cooked()
    local all, raw, total = cookedValue(masterChef().chance)
    local rows, sec, unknown, gear = {}, 0, 0, cookingGear()
    for _, r in ipairs(all) do
      if r.into then
        r.icon = S().fish[r.name] and S().fish[r.name].icon
        rows[#rows + 1] = r
        local t = DB.cookTimes and DB.cookTimes[r.recipe]
        if r.pays and r.cooks > 0 then
          if t then sec = sec + r.cooks * t.base / (1 + (gear and gear.speed or 0)) else unknown = unknown + r.cooks end
        end
      end
    end
    return rows, raw, total, sec, unknown
  end

  -- Many events ask for a redraw, several a second when busy, and a redraw reads tooltips and prices: refresh() only
  -- asks, and the window is drawn at most every REDRAW_EVERY seconds.
  local REDRAW_EVERY = 0.25
  local redrawWanted = false
  refresh = function() redrawWanted = true end

  -- the clock, the waiting redraw, and once a second a look at the lure and the food buff
  local ui                    -- the window, once it is made (Window.lua): draw, times, show, grew
  local tick, sinceDraw, lureWas, fedWas, perHourTick = 0, 0, nil, nil, 0
  local driver = CreateFrame("Frame")
  driver:SetScript("OnUpdate", function(_, dt)
    local s = S()
    if s.state == "running" then s.elapsed = s.elapsed + dt end
    sinceDraw = sinceDraw + dt
    if redrawWanted and sinceDraw >= REDRAW_EVERY then
      redrawWanted, sinceDraw = false, 0
      if ui then ui.draw() end
    end
    tick = tick + dt
    if tick < 1 then return end
    tick = 0
    if channeling and UnitChannelInfo and UnitChannelInfo("player") == nil then
      channeling = false       -- the line came in without the game saying so
      softTarget(false)
      update()
    end
    reel.sync()
    local lure, fed = lureOn(), hasBuff(WELL_FED)
    if lure ~= lureWas or fed ~= fedWas or eatPressedAt then    -- while eating: every second
      if lure then
        lureTries = 0
        if applying then applying = false; cue("done") end
      end
      lureWas, fedWas = lure, fed
      if not channeling then update() end    -- update() looks at the meal
    end
    if ui then ui.times() end
    -- the per-hour figures fall while nothing is caught: drawn again every few seconds while the clock runs
    perHourTick = perHourTick + 1
    if s.state == "running" and perHourTick >= 5 then perHourTick = 0; redrawWanted = true end
  end)

  ------------------------------------------------------------------------
  -- events
  ------------------------------------------------------------------------
  local ev = CreateFrame("Frame")
  local poleWas = false
  local keyDownSaid = false

  -- "Your fish got away!": whichever way the game says it (an event, or the line in the middle of
  -- the screen), counted once
  local escapedAt = 0
  local function gotAway(from, text)
    if type(text) ~= "string" then return end
    local hit = text == ESCAPED or text:lower():find("fish got away", 1, true) ~= nil
    if DB.debug and (hit or text:lower():find("fish", 1, true)) then
      say(("debug: %s \"%s\" - session %s%s"):format(from, text, S().state, hit and ", a got-away" or ""))
    end
    if not hit or GetTime() - escapedAt < 1 then return end
    escapedAt = GetTime()
    logAway()
    if S().state ~= "running" then return end
    S().away = S().away + 1
    refresh()
  end
  if UIErrorsFrame and hooksecurefunc then
    pcall(hooksecurefunc, UIErrorsFrame, "AddMessage", function(_, text) gotAway("screen", text) end)
  end

  ------------------------------------------------------------------------
  -- the fishing gear
  ------------------------------------------------------------------------
  -- When the pole goes on, whatever in your bags adds more Fishing than what you wear in the same
  -- place is put on too: a hat, boots, gloves with a Fishing enchant. What it adds is read from the
  -- item's tooltip, enchant included. What you wore is remembered (in the saved variables) and put
  -- back when the pole comes off. Armour can't be changed in a fight: then it waits for the fight to end.
  local SLOT_OF = { INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_CHEST = 5, INVTYPE_ROBE = 5,
                    INVTYPE_WAIST = 6, INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10,
                    INVTYPE_FINGER = 11, INVTYPE_TRINKET = 13, INVTYPE_CLOAK = 15 }
  local HANDS, MAINHAND, OFFHAND = 10, 16, 17

  local function bagSlots(bag)
    return (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag))
        or (GetContainerNumSlots and GetContainerNumSlots(bag)) or 0
  end
  local function bagItemID(bag, slot)
    if C_Container and C_Container.GetContainerItemID then return C_Container.GetContainerItemID(bag, slot) end
    if GetContainerItemID then return GetContainerItemID(bag, slot) end
  end
  -- what an item adds to Fishing, by its tooltip (the lure on a pole is not the item's own)
  local function fishingOf(kind, a, b)
    local n = 0
    for _, t in ipairs(fishingLines(kind, a, b)) do
      if not t:find("Lure", 1, true) then n = n + (tonumber(t:match("%+%s*(%d+)")) or 0) end
    end
    return n
  end
  local function remember(inv)
    DB.worn = DB.worn or {}
    if DB.worn[inv] == nil then DB.worn[inv] = GetInventoryItemID("player", inv) or false end
  end
  -- true when the item from the bag was sent to its place. keep: what it takes the place of is
  -- remembered, to be put back later
  local function wearFromBag(bag, slot, inv, keep)
    local pick = (C_Container and C_Container.PickupContainerItem) or PickupContainerItem
    if not (pick and EquipCursorItem) then return false end
    if GetCursorInfo and GetCursorInfo() then return false end    -- you are holding something: it isn't dropped
    local ok = pcall(pick, bag, slot)
    if ok and CursorHasItem and not CursorHasItem() then ok = false end
    if ok then
      if keep then
        remember(inv)
        if inv == MAINHAND then remember(OFFHAND) end    -- a pole takes both hands
      end
      ok = pcall(EquipCursorItem, inv)
    end
    if not GetCursorInfo or GetCursorInfo() then ClearCursor() end    -- still held: it didn't go on
    return ok
  end

  local gearWaiting            -- "on" or "back": couldn't be done in the fight, done when it ends

  -- The changes are made one at a time, each when the one before has landed: asked for in the same
  -- moment, only one of them takes.
  -- a job: { id, inv (the place it goes), bag, slot (where it was seen), keep, name }
  local gearJobs, gearBusy, gearDone = {}, false, nil
  local function gearActive() return gearBusy or #gearJobs > 0 end
  local function findInBags(job)
    if job.bag and bagItemID(job.bag, job.slot) == job.id then return job.bag, job.slot end
    for bag = 0, 4 do
      for slot = 1, bagSlots(bag) do
        if bagItemID(bag, slot) == job.id then return bag, slot end
      end
    end
  end
  local gearStep
  local function gearLanded(job, deadline)
    if GetInventoryItemID("player", job.inv) == job.id then
      job.ok = true
    elseif GetTime() < deadline and not InCombatLockdown() then
      C_Timer.After(0.1, function() gearLanded(job, deadline) end)
      return
    end
    gearBusy = false
    gearStep()
  end
  gearStep = function()
    if gearBusy then return end
    local job = table.remove(gearJobs, 1)
    if not job then
      local done = gearDone
      gearDone = nil
      if done then done() end
      return
    end
    if InCombatLockdown() then        -- a fight began: the rest when it ends
      gearWaiting = job.back and "back" or "on"
      gearJobs, gearDone = {}, nil
      return
    end
    if GetInventoryItemID("player", job.inv) == job.id then
      job.ok = true
      return gearStep()
    end
    local bag, slot = findInBags(job)
    if bag and wearFromBag(bag, slot, job.inv, job.keep) then
      gearBusy = true
      gearLanded(job, GetTime() + 2)
    else
      return gearStep()
    end
  end
  local function gearNames(jobs, ok)
    local out = {}
    for _, j in ipairs(jobs) do
      if (j.ok or false) == ok then out[#out + 1] = j.name end
    end
    return table.concat(out, ", ")
  end

  -- what the bags hold for fishing: the best pole, and by place the item that adds the most
  local function gearSee()
    local best, pole, gloves = {}, nil, {}
    local custom = type(DB.gloves) == "number" and DB.gloves or nil
    for bag = 0, 4 do
      for slot = 1, bagSlots(bag) do
        local id = bagItemID(bag, slot)
        if id then
          local _, _, _, loc, _, class, sub = itemInstant(id)
          local inv = loc and SLOT_OF[loc]
          if class == 2 and sub == 20 then
            local n = fishingOf("bag", bag, slot)
            if not pole or n > pole.n then pole = { id = id, bag = bag, slot = slot, n = n, inv = MAINHAND } end
          elseif inv then
            local n = fishingOf("bag", bag, slot)
            if inv == HANDS then gloves[#gloves + 1] = { id = id, n = n } end
            if inv == HANDS and custom then n = (id == custom) and n + 1000 or 0 end   -- the pair you named, whatever it adds
            if inv == HANDS and DB.gloves == "off" then n = 0 end
            if n > 0 and (not best[inv] or n > best[inv].n) then best[inv] = { id = id, bag = bag, slot = slot, n = n, inv = inv } end
          end
        end
      end
    end
    -- what is worn in the same places
    for inv, b in pairs(best) do
      local wornId = GetInventoryItemID("player", inv)
      b.worn = wornId and fishingOf("inv", inv) or 0
      if inv == HANDS and custom then b.worn = (wornId == custom) and b.worn + 1000 or 0 end
    end
    return best, pole, gloves
  end

  -- withPole: also put the best pole on (you asked; the pole going on doesn't need it)
  -- loud: say what went on and what didn't
  local function gearOn(withPole, loud)
    if gearActive() then return end
    if InCombatLockdown() then gearWaiting = "on" return end
    gearWaiting = nil
    local best, pole = gearSee()
    local jobs = {}
    if withPole and pole and not hasPole() then
      jobs[#jobs + 1] = pole
    end
    for _, inv in ipairs({ 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 13, 15 }) do
      local b = best[inv]
      if b and b.n > b.worn then jobs[#jobs + 1] = b end
    end
    for _, j in ipairs(jobs) do j.keep, j.name = true, itemName(j.id) end
    if #jobs == 0 then
      if loud then say((hasPole() or not withPole) and "the best fishing gear is already on." or "no fishing pole in your bags.") end
      return
    end
    gearJobs = { unpack(jobs) }      -- the run takes them off its own list
    gearDone = function()
      local on, off = gearNames(jobs, true), gearNames(jobs, false)
      if loud and on ~= "" then say("fishing gear on: " .. on .. ".") end
      if (loud or DB.debug) and off ~= "" then say("didn't go on: " .. off .. ".") end
    end
    gearStep()
  end

  -- your own gear back. weapons: also what the pole took the place of (not when you changed weapon yourself)
  local function gearBack(weapons, loud)
    if gearActive() then return end
    if not DB.worn then
      if loud then say("nothing to put back.") end
      return
    end
    if InCombatLockdown() then gearWaiting = "back" return end
    gearWaiting = nil
    local jobs = {}
    for _, inv in ipairs({ MAINHAND, OFFHAND, 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 13, 15 }) do
      local id = DB.worn[inv]
      local weapon = (inv == MAINHAND or inv == OFFHAND)
      if id and GetInventoryItemID("player", inv) ~= id and (weapons or not weapon) then
        jobs[#jobs + 1] = { id = id, inv = inv, back = true, name = itemName(id) }
      end
    end
    gearJobs = { unpack(jobs) }      -- the run takes them off its own list
    gearDone = function()
      local left = false
      for _, j in ipairs(jobs) do
        if not j.ok and itemCount(j.id) > 0 then left = true end   -- still yours but didn't go on: kept for the next time
      end
      if not left then DB.worn = nil end
      local on, off = gearNames(jobs, true), gearNames(jobs, false)
      if loud then say(on ~= "" and ("back on: " .. on .. ".") or "nothing to put back.") end
      if (loud or DB.debug) and off ~= "" then say("didn't go back on: " .. off .. ".") end
    end
    gearStep()
  end

  -- /nautilus gear list: what the addon sees, to tell why something doesn't go on
  local function gearList()
    local best, pole, gloves = gearSee()
    say("fishing gear as the addon sees it:")
    out("  pole: " .. (hasPole() and "on" or (pole and (itemName(pole.id) .. " in your bags") or "none on, none in your bags")))
    local any = false
    for _, inv in ipairs({ 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 13, 15 }) do
      local b = best[inv]
      if b then
        any = true
        out(("  place %d: %s in your bags adds %d, what you wear adds %d"):format(inv, itemName(b.id), b.n % 1000, b.worn % 1000))
      end
    end
    if not any then out("  nothing else in your bags adds Fishing.") end
    for _, g in ipairs(gloves) do
      out(("  gloves in your bags: %s, Fishing +%d"):format(itemName(g.id), g.n))
    end
    if GetInventoryItemID("player", HANDS) then
      out(("  gloves you wear: %s, Fishing +%d"):format(itemName(GetInventoryItemID("player", HANDS)), fishingOf("inv", HANDS)))
      for _, t in ipairs(fishingLines("inv", HANDS)) do out("    \"" .. t .. "\"") end
    end
    out("  gloves setting: " .. (type(DB.gloves) == "number" and itemName(DB.gloves) or tostring(DB.gloves)))
  end

  gearToggle = function()
    if InCombatLockdown() then say("not in a fight.") return end
    if gearActive() then return end
    if hasPole() and DB.worn then gearBack(true, true) else gearOn(true, true) end
  end

  local function onEquip()
    local pole = hasPole()
    if pole ~= poleWas then
      poleWas = pole
      if DB.gear and not elsewhere() then
        if pole then gearOn(false) else gearBack(false) end
      end
      if not pole then softTarget(false) end
      splash(pole)
      if DB.shown and ui then ui.show(pole) end
    end
    update()
  end

  for k, v in pairs(DEFAULTS) do if DB[k] == nil then DB[k] = deepCopy(v) end end
  if type(DB.session) ~= "table" or type(DB.session.fish) ~= "table" or type(DB.session.seq) ~= "table" then sessionReset() end
  if S().state == "running" then S().state = "paused" end    -- the clock doesn't run while you were away: the next cast picks it up

  -- What a login does, and the part being turned on: a look at the pole, the gear and the key.
  local function enterWorld()
    C_Timer.After(1, function()
      if channeling and UnitChannelInfo and UnitChannelInfo("player") == nil then channeling = false end
      if not channeling then softTarget(false) end   -- settings left over from a crash mid-cast
      poleWas = not hasPole()      -- so the first look counts as a change
      onEquip()
      local other = elsewhere()
      if other and not DB.otherSaid then
        DB.otherSaid = true
        say(other .. "'s fishing has the key, the gear and the sounds, so Nautilus only grows the shell. Turn its fishing off (/fa fishing off) and reload to fish with Nautilus alone.")
      elseif not other then DB.otherSaid = nil end
      if cvarGet("ActionButtonUseKeyDown") == "0" and not keyDownSaid and DB.key ~= "" then
        keyDownSaid = true
        say("the game is set to act when a key comes up, so the fishing key does too. To act on the press, turn on \"Cast action keybinds on key down\" in the game's options.")
      end
      if ForeverAnglerDB and ForeverAnglerDB.enabled and (ForeverAnglerDB.key or "F") == DB.key then
        say("Forever Angler's one-key fishing is on the same key (" .. DB.key .. "). Type /angler off so the two don't fight over it.")
      end
    end)
  end

  ev:SetScript("OnEvent", function(_, e, a1, a2, a3)
    if e == "PLAYER_ENTERING_WORLD" then
      enterWorld()
    elseif e == "UNIT_SPELLCAST_CHANNEL_START" or e == "UNIT_SPELLCAST_CHANNEL_STOP" then
      if not a3 or spellName(a3) ~= FISHING then return end
      channeling = (e == "UNIT_SPELLCAST_CHANNEL_START")
      if channeling then
        local s = S()
        if s.state == "idle" or s.state == "paused" then s.state = "running" end   -- a cast starts the clock, unless you pressed Stop
        if s.state == "running" then s.casts = s.casts + 1 end
        logCast()
        splashKeep()
      else
        softTarget(false)
      end
      reel.sync()
      update()
    elseif e == "PLAYER_REGEN_DISABLED" then
      ClearOverrideBindings(owner)       -- in a fight the key is yours again
      mode = nil
      eatPressedAt, eatStartedAt = nil, nil   -- a meal a fight broke into doesn't count against the food
    elseif e == "PLAYER_REGEN_ENABLED" then
      C_Timer.After(0.2, function()
        if not channeling then softTarget(false) end   -- settings that couldn't go back in the fight
        if gearWaiting == "on" and hasPole() then gearOn(false)
        elseif gearWaiting == "back" and not hasPole() then gearBack(false)
        else gearWaiting = nil end
        update()
      end)
    elseif e == "PLAYER_EQUIPMENT_CHANGED" then
      C_Timer.After(0.2, onEquip)
    elseif e == "UNIT_INVENTORY_CHANGED" or e == "UNIT_AURA" or e == "BAG_UPDATE_DELAYED" then
      if lureOn() then
        lureTries = 0
        if applying then applying = false; cue("done") end
      end
      if not channeling then update() end      -- update() looks at the meal
    elseif e == "UNIT_SPELLCAST_START" then
      if a3 and isRecipe(a3) and UnitCastingInfo then          -- a cook: its real time
        local _, _, _, from, to = UnitCastingInfo("player")
        if tonumber(from) and tonumber(to) then cookTimeSeen(a3, (to - from) / 1000, true) end
      end
    elseif e == "TRADE_SKILL_SHOW" or e == "TRADE_SKILL_LIST_UPDATE" then
      C_Timer.After(0.5, readCookbook)
    elseif e == "SKILL_LINES_CHANGED" then
      refresh()
    elseif e == "LOOT_READY" then
      if IsFishingLoot and IsFishingLoot() then
        recordLoot(); refresh()
      else
        local opened, from = openedLoot()
        if opened then recordLoot(true, from); refresh() end
      end
    elseif e == "LOOT_CLOSED" then
      lootSeen = false
    elseif e == "UI_ERROR_MESSAGE" or e == "UI_INFO_MESSAGE" or e == "CHAT_MSG_SYSTEM" then
      gotAway(e, a1); gotAway(e, a2)
    elseif e == "PLAYER_LOGOUT" then
      softTarget(false)
      reel.stop(0)
      splash(false)      -- the game writes its settings at logout: yours, not the splash's
    end
  end)

  for _, name in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
                          "PLAYER_EQUIPMENT_CHANGED", "BAG_UPDATE_DELAYED", "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "LOOT_READY", "LOOT_CLOSED",
                          "UI_ERROR_MESSAGE", "UI_INFO_MESSAGE", "CHAT_MSG_SYSTEM", "PLAYER_LOGOUT", "SKILL_LINES_CHANGED" }) do pcall(ev.RegisterEvent, ev, name) end
  for _, name in ipairs({ "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_START", "UNIT_INVENTORY_CHANGED",
                          "UNIT_AURA" }) do pcall(ev.RegisterUnitEvent, ev, name, "player") end

  ------------------------------------------------------------------------
  -- what the window is drawn from, and does
  ------------------------------------------------------------------------
  local E = {
    db = DB, session = S, chambers = CHAMBERS, cooked = cooked, itemIcon = itemIcon, itemName = itemName, itemLink = itemLink,
    hasPole = hasPole, refresh = refresh, masterChef = masterChef, capturing = false,
  }
  function E.attach(window) ui = window; grew = window.grew; enterWorld() end
  function E.out() return channeling end
  function E.next() return mode, mode == "wait" and lastFood or modeItem end
  function E.value()
    local total, vendor, closed, locked = sessionValue()
    return total, vendor, closed, locked, each
  end
  function E.price(id) return (priceOf(itemLink(id))) end
  function E.skill()
    local rank = fishingSkill()
    if rank then return rank, fishingBonuses(), luremaster() end
  end
  function E.lure()
    local has, ms = GetWeaponEnchantInfo()
    return has == true and hasPole() and type(ms) == "number" and math.floor(ms / 1000) or nil
  end
  function E.food()
    local left = buffLeft(WELL_FED)
    return left and math.floor(left), eatPressedAt ~= nil
  end
  function E.step(field)
    if DB[field] == "off" then DB[field] = DB[field .. "Last"] or "auto" else DB[field .. "Last"] = DB[field]; DB[field] = "off" end
    if field == "lure" then skipLure = false; lureTries = 0 else skipFood = false; foodTries = 0 end
    if not InCombatLockdown() then update() end
    refresh()
  end
  function E.toggle()
    local s = S()
    s.state = s.state == "running" and "stopped" or "running"
    refresh()
  end
  function E.reset() sessionReset(); refresh() end
  function E.setKey(k) DB.key = k; say("the fishing key is " .. k .. "."); update() end
  function E.gear() gearToggle() end
  function E.wearing() return hasPole() and DB.worn ~= nil end
  function E.setSplash(v) setSplash(v) end
  function E.setReel(v) reel.set(v) end

  local function setItem(field, arg, list)
    if arg == "auto" or arg == "off" then
      DB[field] = arg
    elseif arg ~= "" then
      local id = tonumber(arg:match("item:(%d+)") or arg)
      if not id then
        for _, row in ipairs(list) do
          if itemName(row[1]):lower() == arg:lower() then id = row[1] break end
        end
      end
      if not id then say("shift-click the item into the chat line after /nautilus " .. field .. ", or use auto or off.") return end
      DB[field] = id
    end
    if field == "lure" then skipLure = false; lureTries = 0 else skipFood = false; foodTries = 0 end
    local v = DB[field]
    say(field .. ": " .. (type(v) == "number" and itemName(v) or v) .. ".")
    if not InCombatLockdown() then update() end
  end

  function E.command(msg)
    msg = (msg or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, arg = msg:match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()
    local yes                              -- true for on, false for off, nil for anything else
    if arg == "on" then yes = true elseif arg == "off" then yes = false end
    if cmd == "" or cmd == "show" then DB.shown = true; ui.show(true)
    elseif cmd == "hide" then DB.shown = false; ui.show(false)
    elseif cmd == "key" and arg ~= "" then
      if InCombatLockdown() then say("not in a fight.") return end
      if arg:lower() == "none" then DB.key = ""; say("no fishing key."); update() else E.setKey(arg:upper()) end
    elseif cmd == "lure" then setItem("lure", arg, LURES)
    elseif cmd == "food" then setItem("food", arg, FOODS)
    elseif cmd == "gear" and yes ~= nil then
      DB.gear = yes
      say("fishing gear with the pole: " .. arg .. ".")
      if yes and hasPole() then gearOn(false) end
    elseif cmd == "gear" and arg == "list" then gearList()
    elseif cmd == "gear" then gearToggle()
    elseif cmd == "gloves" then
      if arg == "auto" or arg == "off" then DB.gloves = arg
      elseif arg ~= "" then
        local id = tonumber(arg:match("item:(%d+)") or arg)
        local loc = id and select(4, itemInstant(id))
        if loc ~= "INVTYPE_HAND" then say("shift-click a pair of gloves into the chat line after /nautilus gloves, or use auto or off.") return end
        DB.gloves = id
      end
      say("fishing gloves: " .. (type(DB.gloves) == "number" and itemName(DB.gloves) or DB.gloves) .. ".")
      if arg ~= "" and DB.gear and hasPole() then gearOn(false) end
    elseif cmd == "loot" and yes ~= nil then DB.autoLoot = yes; say("looting the catch by itself: " .. arg .. ".")
    elseif cmd == "sound" and yes ~= nil then DB.sound = yes; say("sounds for lures and food: " .. arg .. ".")
    elseif cmd == "splash" and yes ~= nil then setSplash(yes)
    elseif cmd == "reel" and yes ~= nil then reel.set(yes)
    elseif cmd == "reel" and tonumber(arg) and tonumber(arg) >= 0 and tonumber(arg) <= 100 then
      DB.reelLevel = tonumber(arg) / 100
      splash(hasPole())
      say("reel volume " .. arg .. "%.")
    elseif cmd == "mini" then ui.setMini(yes == nil and not DB.mini or yes == true)
    elseif cmd == "shells" or cmd == "log" then DB.shown = true; ui.show(true); ui.panel("shells")
    elseif cmd == "cook" then DB.shown = true; ui.show(true); ui.panel("cook")
    elseif cmd == "start" or cmd == "stop" then
      if (S().state == "running") ~= (cmd == "start") then E.toggle() end
    elseif cmd == "reset" then E.reset(); say("a new shell.")
    elseif cmd == "debug" then DB.debug = not DB.debug; say("debug " .. (DB.debug and "on." or "off."))
    else
      say("the fishing key is " .. (DB.key ~= "" and DB.key or "not set yet") .. ". Right-click the shell for everything, or:")
      out("  /nautilus - the shell; /nautilus hide")
      out("  /nautilus key F - the fishing key; key none")
      out("  /nautilus lure auto | off | [item], food auto | off | [item]")
      out("  /nautilus gear - fishing gear on, or your own back; gear on | off - with the pole; gear list")
      out("  /nautilus gloves auto | off | [item] - which gloves count as fishing gloves")
      out("  /nautilus reel on | off | 0-100 - the reel's clicks while your line is out, and how loud")
      out("  /nautilus splash on | off - with a pole on, hear the bobber over everything else")
      out("  /nautilus sound on | off - when a lure or a meal starts and is done")
      out("  /nautilus loot on | off - loot the catch by itself")
      out("  /nautilus shells, cook, mini, start, stop, reset")
    end
  end
  return E
end
