--[[ What you see: the shell with the line in its open mouth, the worth under it, the right-click menu, the small shell,
     the shelf of past days' shells and what cooking the catch comes to. Engine.lua does the fishing.

     The game doesn't tell an addon when a fish bites: the bobber floats in the mouth while the line is out. ]]

local ADDON, N = ...
local HERE = "Interface\\AddOns\\" .. ADDON .. "\\"
local TEX = HERE .. "Textures\\"

------------------------------------------------------------------------
-- type and small parts
------------------------------------------------------------------------
-- Change these two to change Nautilus's type. It has no Cyrillic, Chinese or Korean: those clients keep the game's own.
local TYPE = HERE .. "Fonts\\BarlowSemiCondensed-Medium.ttf"
local TYPE_HEAVY = HERE .. "Fonts\\BarlowSemiCondensed-SemiBold.ttf"
local OTHER = { koKR = true, zhCN = true, zhTW = true, ruRU = true }
local INK, DIM, GOLD = { 0.95, 0.93, 0.88 }, { 0.71, 0.66, 0.58 }, { 0.91, 0.79, 0.55 }

local function colour(fs, c) fs:SetTextColor(c[1], c[2], c[3]) end
local function label(parent, size, justify, heavy)
  local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  local ok = not OTHER[GetLocale and GetLocale() or "enUS"] and fs:SetFont(heavy and TYPE_HEAVY or TYPE, size, "")
  if ok == false then fs:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, "") end
  fs:SetShadowColor(0, 0, 0, 0.9); fs:SetShadowOffset(1, -1)
  fs:SetJustifyH(justify or "LEFT"); colour(fs, INK)
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  return fs
end
local function plate(f)
  local edge = f:CreateTexture(nil, "BACKGROUND", nil, -8)
  edge:SetPoint("TOPLEFT", -1, 1); edge:SetPoint("BOTTOMRIGHT", 1, -1); edge:SetColorTexture(0.29, 0.23, 0.17, 1)
  local bg = f:CreateTexture(nil, "BACKGROUND", nil, -7)
  bg:SetAllPoints(); bg:SetColorTexture(0.115, 0.092, 0.072, 0.97)
end
local function ms(sec) return ("%d:%02d"):format(math.floor(sec / 60), sec % 60) end

-- The tip beside a frame, or by the pointer with none: tip(owner, { { "left", "right" or nil, colour or nil }, ... });
-- tip() puts it away.
local tipFrame
local function tip(owner, lines)
  if not lines then if tipFrame then tipFrame:Hide() end return end
  local f = tipFrame
  if not f then
    f = CreateFrame("Frame", "NautilusTip", UIParent)
    f:SetFrameStrata("TOOLTIP"); f:SetClampedToScreen(true); plate(f)
    f.rows = {}
    tipFrame = f
  end
  local wide = 0
  for i, l in ipairs(lines) do
    local r = f.rows[i]
    if not r then
      r = { left = label(f, 14), right = label(f, 14, "RIGHT") }
      r.left:SetPoint("TOPLEFT", 10, -7 - (i - 1) * 18); r.right:SetPoint("TOPRIGHT", -10, -7 - (i - 1) * 18)
      f.rows[i] = r
    end
    r.left:SetText(l[1]); colour(r.left, l[3] or (l[2] and DIM or INK)); r.right:SetText(l[2] or "")
    r.left:Show(); r.right:Show()
    wide = math.max(wide, r.left:GetStringWidth() + (l[2] and r.right:GetStringWidth() + 18 or 0))
  end
  for i = #lines + 1, #f.rows do f.rows[i].left:Hide(); f.rows[i].right:Hide() end
  f:SetSize(wide + 20, #lines * 18 + 12)
  f:ClearAllPoints()
  if owner then f:SetPoint("BOTTOMLEFT", owner, "TOPRIGHT", 4, 4)
  else
    local k = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / k + 16, y / k - 14)
  end
  f:Show()
end

------------------------------------------------------------------------
-- the right-click menu
------------------------------------------------------------------------
-- Lines of { label, value, what it does }, or false for a rule. A click anywhere else closes it.
local menu
local function openMenu(items)
  tip()
  local m = menu
  if not m then
    local away = CreateFrame("Button", nil, UIParent)
    away:SetAllPoints(UIParent); away:SetFrameStrata("FULLSCREEN_DIALOG"); away:Hide()
    away:RegisterForClicks("AnyDown"); away:SetScript("OnClick", function() away:Hide() end)
    m = CreateFrame("Frame", "NautilusMenu", away)
    m:SetFrameStrata("FULLSCREEN_DIALOG"); m:SetClampedToScreen(true); m:EnableMouse(true); plate(m)
    m.rows, m.rules, m.away = {}, {}, away
    menu = m
  end
  local y, n, k, wide = 6, 0, 0, 0
  for _, it in ipairs(items) do
    if it then
      n = n + 1
      local r = m.rows[n]
      if not r then
        r = CreateFrame("Button", nil, m)
        r:SetHeight(20)
        r.hl = r:CreateTexture(nil, "BACKGROUND"); r.hl:SetAllPoints(); r.hl:SetColorTexture(1, 0.9, 0.7, 0.1); r.hl:Hide()
        r.left = label(r, 14); r.left:SetPoint("LEFT", 12, 0)
        r.right = label(r, 14, "RIGHT"); r.right:SetPoint("RIGHT", -12, 0); colour(r.right, DIM)
        r:SetScript("OnEnter", function(self) self.hl:Show() end)
        r:SetScript("OnLeave", function(self) self.hl:Hide() end)
        r:SetScript("OnClick", function(self) self.hl:Hide(); m.away:Hide(); self.act() end)
        m.rows[n] = r
      end
      r.left:SetText(it[1]); r.right:SetText(it[2] or ""); r.act = it[3]
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("TOPRIGHT", 0, -y); r:Show()
      wide = math.max(wide, r.left:GetStringWidth() + r.right:GetStringWidth())
      y = y + 20
    else
      k = k + 1
      local t = m.rules[k]
      if not t then t = m:CreateTexture(nil, "ARTWORK"); t:SetHeight(1); t:SetColorTexture(0.29, 0.23, 0.17, 1); m.rules[k] = t end
      t:ClearAllPoints(); t:SetPoint("TOPLEFT", 12, -(y + 4)); t:SetPoint("TOPRIGHT", -12, -(y + 4)); t:Show()
      y = y + 9
    end
  end
  for i = n + 1, #m.rows do m.rows[i]:Hide() end
  for i = k + 1, #m.rules do m.rules[i]:Hide() end
  m:SetSize(math.max(150, wide + 48), y + 6)
  local s = UIParent:GetEffectiveScale()
  local x, cy = GetCursorPosition()
  m:ClearAllPoints(); m:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / s, cy / s)
  m.away:Show()
end

------------------------------------------------------------------------
-- the window
------------------------------------------------------------------------
local R = 103                           -- the shell's size: its middle to its newest wall
local TEXT_TOP = -237                   -- where the worth under it starts

function N.Window(E)
  local DB = E.db
  local ui = {}
  local capturing = false
  local function needsKey() return DB.key == "" and not N.Elsewhere() end

  -- "Click to set a key": the next key pressed is the fishing key
  local ears = CreateFrame("Frame", nil, UIParent)
  ears:Hide()
  local HELD = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true, LMETA = true, RMETA = true, UNKNOWN = true }
  local function capture(v)
    if v and InCombatLockdown() then N.Say("not in a fight.") return end
    capturing = v
    ears:SetScript("OnKeyDown", v and function(_, k)
      if HELD[k] then return end
      capture(false)
      if k == "ESCAPE" or InCombatLockdown() then return end
      E.setKey((IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "") .. k)
    end or nil)
    ears:EnableKeyboard(v)
    if v and ears.SetPropagateKeyboardInput then pcall(ears.SetPropagateKeyboardInput, ears, false) end
    ears:SetShown(v)
    ui.draw()
  end

  local function items()
    local function word(v) return v and "on" or "off" end
    local list = {
      { E.session().state == "running" and "Stop" or "Start", nil, E.toggle },
      { "New shell", nil, E.reset }, false,
      { "Shells", nil, function() ui.panel("shells") end },
      { "Cooked", nil, function() ui.panel("cook") end }, false,
    }
    local function add(...) list[#list + 1] = { ... } end
    if not N.Elsewhere() then
      add("Lure", word(DB.lure ~= "off"), function() E.step("lure") end)
      add("Food", word(DB.food ~= "off"), function() E.step("food") end)
      add(E.wearing() and "Put your own gear back" or "Put fishing gear on", nil, E.gear)
      add("Reel sound", word(DB.reel), function() E.setReel(not DB.reel) end)
      add("Splash", word(DB.splash), function() E.setSplash(not DB.splash) end)
      add("Fishing key", DB.key ~= "" and DB.key or "none", function() capture(true) end)
      list[#list + 1] = false
    end
    add(DB.mini and "Full size" or "Mini", nil, function() ui.setMini(not DB.mini) end)
    add("Close", nil, function() DB.shown = false; ui.show(false); N.Say("closed. /nautilus brings it back.") end)
    return list
  end

  -- a frame you drag by any part of it, with its place kept, and the menu on a right-click
  local function movable(f, field, x, y)
    f:SetFrameStrata("MEDIUM"); f:SetClampedToScreen(true); f:SetMovable(true)
    f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function() tip(); f.dragged = true; f:StartMoving() end)
    f:SetScript("OnDragStop", function()
      f:StopMovingOrSizing()
      local point, _, rel, px, py = f:GetPoint(1)
      DB[field] = { point, rel, px, py }
    end)
    f:SetScript("OnMouseDown", function() f.dragged = false end)
    f:SetScript("OnMouseUp", function(_, button)
      if button == "RightButton" then openMenu(items())
      elseif not f.dragged and needsKey() then capture(true) end
    end)
    local pos = DB[field]
    if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER", UIParent, "CENTER", x, y) end
  end

  ------------------------------------------------------------------------
  -- what the tips say
  ------------------------------------------------------------------------
  local NEXT = { bobber = "Waiting...", lure = "Put a lure on", food = "Eat", wait = "Eating", cast = "Cast" }
  local function nextTip()
    local mode = E.next()
    local lines = {}
    if needsKey() then lines[1] = { "Click, then press the key to fish with" }
    else lines[1] = { mode and NEXT[mode] or (E.hasPole() and "Nothing to do" or "No fishing pole on"), mode and DB.key ~= "" and DB.key or nil, GOLD } end
    local sec, left, eating = E.lure(), E.food()
    lines[#lines + 1] = { "Lure", DB.lure == "off" and "off" or (sec and ms(sec) or "none on") }
    lines[#lines + 1] = { "Food", DB.food == "off" and "off" or (left and ms(left) or (eating and "eating" or "none on")) }
    local rank, b, lm = E.skill()
    if rank then
      lines[#lines + 1] = { "Fishing", tostring(rank + b.gear + b.lure + b.buffs) }
      lines[#lines + 1] = { "", ("level %d, gear +%d, lure +%d, food +%d"):format(rank, b.gear, b.lure, b.buffs) }
      if lm.known and lm.rank > 0 then
        local s = E.session()
        lines[#lines + 1] = { ("Luremaster %d/%d"):format(lm.rank, lm.max), (lm.chance and ("%g%% extra"):format(lm.chance * 100) or "")
          .. ((s.lureCatches or 0) > 0 and (", seen %d%%"):format(math.floor((s.lureExtra or 0) / s.lureCatches * 100 + 0.5)) or "") }
      end
    end
    return lines
  end
  local function chamberTip(shell, i)
    local id, n = N.Read(shell.what(i))
    local ago = i == 1 and "The last one" or ((i - 1) .. " back")
    if not id then return { { "Got away", nil, GOLD }, { ago, nil, DIM } } end
    return { { E.itemName(id) .. (n > 1 and " x" .. n or ""), nil, GOLD }, { N.Gold(E.price(id) * n) }, { ago, nil, DIM } }
  end
  local function catchTip()
    local s = E.session()
    local _, _, closed, _, each = E.value()
    local list = {}
    for name, f in pairs(s.fish) do
      local e = each[name]
      list[#list + 1] = { name = name, n = f.n, worth = (e and e.each or 0) * f.n, from = e and e.from }
    end
    table.sort(list, function(a, b) if a.worth ~= b.worth then return a.worth > b.worth end return a.name < b.name end)
    local lines = { { (s.total or 0) .. " in " .. (s.catches or 0) .. " catches, " .. s.away .. " got away", nil, GOLD } }
    for i, r in ipairs(list) do
      if i > 14 then lines[#lines + 1] = { ("and %d more kinds"):format(#list - 14), nil, DIM } break end
      lines[#lines + 1] = { r.name .. " x" .. r.n, r.from == "open" and "to open" or r.from == "locked" and "locked"
        or (N.Gold(r.worth) .. (r.from == "vendor" and " vendor" or "")), INK }
    end
    if s.elapsed > 60 then lines[#lines + 1] = { "Catches an hour", tostring(math.floor((s.catches or 0) / s.elapsed * 3600 + 0.5)) } end
    if closed > 0 then lines[#lines + 1] = { closed .. " still to open", nil, DIM } end
    return lines
  end

  ------------------------------------------------------------------------
  -- what is drawn on a shell
  ------------------------------------------------------------------------
  -- In its open mouth: the bobber while the line is out, otherwise what the key does next.
  local function inMouth(shell)
    local f, m = shell.frame, {}
    local at = N.Art.mouth - 0.82
    local x, y = shell.x + math.cos(at) * shell.radius * 0.82, shell.y + math.sin(at) * shell.radius * 0.82
    local size = shell.radius * 0.29
    local icon = f:CreateTexture(nil, "OVERLAY", nil, 1)
    icon:SetSize(size, size); icon:SetPoint("CENTER", f, "TOPLEFT", x, y)
    if f.CreateMaskTexture and icon.AddMaskTexture then
      local round = f:CreateMaskTexture()
      round:SetTexture(TEX .. "disc", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE"); round:SetAllPoints(icon); icon:AddMaskTexture(round)
    end
    local rings = {}
    for i = 1, 2 do
      rings[i] = f:CreateTexture(nil, "OVERLAY", nil, 2); rings[i]:SetTexture(TEX .. "ripple"); rings[i]:SetVertexColor(0.24, 0.43, 0.47)
    end
    -- the bobber shows down to the water and no further
    local air = CreateFrame("Frame", nil, f)
    air:SetSize(size * 1.5, size * 1.2); air:SetPoint("BOTTOM", f, "TOPLEFT", x, y - size * 0.18)
    if air.SetClipsChildren then air:SetClipsChildren(true) end
    local bob = air:CreateTexture(nil, "OVERLAY")
    bob:SetTexture(TEX .. "bobber"); bob:SetSize(size * 0.62, size * 0.62)
    function m.draw()
      local mode, item = E.next()
      local own = (mode == "lure" or mode == "food" or mode == "wait") and E.itemIcon(item) or nil
      icon:SetTexture(own or "Interface\\Icons\\Trade_Fishing")
      if icon.SetDesaturated then icon:SetDesaturated(not mode or mode == "wait") end
      icon:SetAlpha(mode and 1 or 0.5)
    end
    function m.move(t)
      local out = E.out()
      icon:SetShown(not out); air:SetShown(out)
      for i, r in ipairs(rings) do
        r:SetShown(out)
        if out then
          local q = (t * 0.35 + (i - 1) * 0.5) % 1
          local s = size * (0.5 + q * 1.1)
          r:SetSize(s, s); r:SetAlpha((1 - q) * 0.7)
          r:ClearAllPoints(); r:SetPoint("CENTER", f, "TOPLEFT", x, y - size * 0.18)
        end
      end
      if out then bob:ClearAllPoints(); bob:SetPoint("CENTER", air, "BOTTOM", 0, size * 0.08 + math.sin(t * 2) * size * 0.06) end
    end
    return m
  end

  -- The lure: a thread round the shell that shortens as it wears off, red in its last minute.
  local THREADS, ROUND = 56, math.pi * 1.45
  local function thread(shell)
    local dashes = {}
    for i = 1, THREADS do
      local back = 0.12 + (i - 0.5) / THREADS * ROUND
      local r, a = shell.radius * math.exp(-N.Art.grow * back) + 6, N.Art.mouth + back
      local d = shell.frame:CreateTexture(nil, "BACKGROUND", nil, 2)
      d:SetTexture(TEX .. "thread")
      local size = r * ROUND / THREADS * 1.5
      d:SetSize(size, size)
      d:SetPoint("CENTER", shell.frame, "TOPLEFT", shell.x + math.cos(a) * r, shell.y + math.sin(a) * r)
      d:SetRotation(a + math.pi / 2 + math.atan(N.Art.grow))
      dashes[i] = d
    end
    return function()
      local sec = DB.lure ~= "off" and E.lure() or nil
      local n = sec and math.ceil(math.min(1, sec / 600) * THREADS) or 0
      for i, d in ipairs(dashes) do
        d:SetShown(i <= n)
        if sec and sec < 60 then d:SetVertexColor(1, 0.54, 0.44) else d:SetVertexColor(0.62, 0.88, 0.75) end
      end
    end
  end

  local win = CreateFrame("Frame", "NautilusWindow", UIParent)
  win:SetSize(260, 288); win:Hide()
  movable(win, "pos", 320, 0)
  local shell = N.Shell(win, R, E.chambers)
  shell.frame:SetPoint("TOPLEFT")
  local mouth, lure = inMouth(shell), thread(shell)
  local worth, under = label(win, 25, "CENTER", true), label(win, 15, "CENTER")
  worth:SetPoint("TOP", win, "TOP", -8, TEXT_TOP); under:SetPoint("TOP", win, "TOP", -8, TEXT_TOP - 29)
  win.worth, win.under, win.shell = worth, under, shell

  local mini = CreateFrame("Frame", "NautilusMini", UIParent)
  local small = N.Shell(mini, 34, 60)
  mini:SetSize(34 * 2.52, 34 * 2.29); mini:Hide()
  movable(mini, "miniPos", 0, -160)
  small.frame:SetPoint("TOPLEFT")
  local smallMouth = inMouth(small)

  -- the clock, the gold an hour and the lure's thread, once a second
  function ui.times()
    if not win:IsShown() then return end
    lure()
    local s = E.session()
    if capturing then under:SetText("Press a key")
    elseif needsKey() then under:SetText("Click to set a key")
    else under:SetText((s.elapsed > 60 and N.Gold(E.value() / s.elapsed * 3600) .. " an hour, " or "") .. N.Clock(s.elapsed)) end
  end
  function ui.draw()
    if mini:IsShown() then small.set(E.session().seq); smallMouth.draw() end
    if not win:IsShown() then return end
    local s = E.session()
    shell.set(s.seq)
    mouth.draw()
    worth:SetText(N.Gold((E.value())))
    worth:SetAlpha(s.state == "stopped" and 0.6 or 1)
    ui.times()
    ui.fillPanel()
  end
  function ui.grew()
    local which = mini:IsShown() and small or win:IsShown() and shell
    if which then which.set(E.session().seq); which.bloom() end
  end

  -- pointing at it: a chamber, the worth, or the mouth
  local function pointer(f, sh, over)
    if not over then sh.light(nil); tip() return end
    local left, top = f:GetLeft(), f:GetTop()
    if not left then return end
    local k = f:GetEffectiveScale()
    local x, y = GetCursorPosition()
    x, y = x / k - left, y / k - top
    if f == win and y < TEXT_TOP then sh.light(nil); tip(nil, catchTip()) return end
    local i = sh.find(x, y)
    sh.light(i or nil)
    if i then tip(nil, chamberTip(sh, i)) else tip(nil, nextTip()) end
  end
  local time_ = 0
  local function alive(f, sh, m)
    local over, since = false, 0
    f:SetScript("OnEnter", function() over = true; since = 1 end)
    f:SetScript("OnLeave", function() over = false; pointer(f, sh, false) end)
    f:SetScript("OnHide", function()
      if over then over = false; pointer(f, sh, false) end
      if capturing then capture(false) end
    end)
    f:SetScript("OnUpdate", function(_, dt)
      time_ = time_ + dt
      sh.move(dt)
      m.move(time_)
      since = since + dt
      if over and since > 0.08 and not (menu and menu.away:IsShown()) then since = 0; pointer(f, sh, true) end
    end)
  end
  alive(win, shell, mouth); alive(mini, small, smallMouth)

  -- the shell, the small one when that is chosen, or neither
  function ui.show(v)
    win:Hide(); mini:Hide()
    if v then (DB.mini and mini or win):Show(); ui.draw() end
  end
  function ui.setMini(v)
    DB.mini = v and true or false
    DB.shown = true
    ui.show(true)
  end

  ------------------------------------------------------------------------
  -- beside it: past days' shells, or the catch cooked
  ------------------------------------------------------------------------
  local side, showing
  local back = 0                        -- days back from today the shelf starts
  local ACROSS = 5
  local function makeSide()
    side = CreateFrame("Frame", "NautilusSide", win)
    side:EnableMouse(true); side:SetClampedToScreen(true); plate(side)
    side.title = label(side, 17, "LEFT", true); side.title:SetPoint("TOPLEFT", 14, -9)
    side.note = label(side, 15, "RIGHT"); side.note:SetPoint("TOPRIGHT", -36, -10)
    local function word(text, size, click)
      local b = CreateFrame("Button", nil, side)
      b.text = label(b, size, "CENTER"); b.text:SetPoint("CENTER"); b.text:SetText(text); colour(b.text, DIM)
      b:SetScript("OnEnter", function(self) colour(self.text, INK) end)
      b:SetScript("OnLeave", function(self) colour(self.text, DIM) end)
      b:SetScript("OnClick", click)
      return b
    end
    local x = word("x", 17, function() ui.panel(showing) end)
    x:SetSize(22, 22); x:SetPoint("TOPRIGHT", -8, -7)
    side.older = word("Older", 14, function() back = back + ACROSS; ui.fillPanel() end)
    side.older:SetSize(50, 18); side.older:SetPoint("BOTTOMRIGHT", -8, 7)
    side.newer = word("Newer", 14, function() back = back - ACROSS; ui.fillPanel() end)
    side.newer:SetSize(50, 18); side.newer:SetPoint("BOTTOMLEFT", 8, 7)
    side:EnableMouseWheel(true)
    side:SetScript("OnMouseWheel", function(_, d)
      if showing == "shells" then back = back + (d < 0 and 1 or -1); ui.fillPanel() end
    end)
    side.empty = label(side, 15); side.empty:SetPoint("TOPLEFT", 14, -38); colour(side.empty, DIM)
    side.shelf = side:CreateTexture(nil, "ARTWORK"); side.shelf:SetColorTexture(0.35, 0.25, 0.16, 1); side.shelf:SetHeight(5)
    side.shelf:SetPoint("TOPLEFT", 12, -122); side.shelf:SetPoint("TOPRIGHT", -12, -122)
    side.days, side.rows = {}, {}
  end

  local function dayFrame(i)
    local d = side.days[i]
    if d then return d end
    d = CreateFrame("Frame", nil, side)
    d:SetSize(82, 136); d:SetPoint("TOPLEFT", 12 + (i - 1) * 84, -36)
    d.date = label(d, 14, "CENTER"); d.date:SetPoint("TOP", 0, -96)
    d.worth = label(d, 14, "CENTER"); d.worth:SetPoint("TOP", 0, -113); colour(d.worth, GOLD)
    d.shells = {}
    d:EnableMouse(true)
    d:SetScript("OnEnter", function(self)
      local l = self.day
      if not l then return end
      local place = l.sub ~= "" and l.sub ~= l.zone and (l.zone .. ": " .. l.sub) or l.zone
      tip(self, { { place, nil, GOLD }, { "Casts", tostring(l.casts) },
                  { "Got away", l.away .. (l.casts > 0 and (" (%d%%)"):format(math.floor(l.away / l.casts * 100 + 0.5)) or "") },
                  { "Worth", N.Gold(l.value) } })
    end)
    d:SetScript("OnLeave", function() tip() end)
    side.days[i] = d
    return d
  end
  local MONTH = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
  local function shelves()
    local days = DB.days
    back = math.max(0, math.min(back, #days - ACROSS))
    side.title:SetText("Your shells"); side.note:SetText("")
    side.empty:SetShown(#days == 0); side.empty:SetText("Each day you fish leaves a shell here.")
    side.shelf:SetShown(#days > 0)
    side.older:SetShown(back + ACROSS < #days); side.newer:SetShown(back > 0)
    for _, r in ipairs(side.rows) do r:Hide() end
    for i = 1, ACROSS do
      local d, l = side.days[i], days[#days - back - i + 1]
      if l then
        d = dayFrame(i)
        d.day = l
        -- a day's shell is as big as the day was long, in three sizes
        local size = l.casts >= 200 and 33 or l.casts >= 80 and 28 or 23
        for _, s in pairs(d.shells) do s.frame:Hide() end
        local s = d.shells[size]
        if not s then
          s = N.Shell(d, size, 60)
          s.frame:SetPoint("BOTTOM", d, "TOP", 0, -86)
          d.shells[size] = s
        end
        s.frame:Show(); s.set(l.seq)
        local _, month, day = l.d:match("^(%d+)-(%d+)-(%d+)$")
        d.date:SetText(l.d == date("%Y-%m-%d") and "Today" or (tonumber(day) .. " " .. MONTH[tonumber(month)]))
        d.worth:SetText(N.Gold(l.value))
        d:Show()
      elseif d then d:Hide() end
    end
    side:SetSize(444, #days == 0 and 68 or (#days > ACROSS and 196 or 178))
  end

  local function kitchen()
    local rows, _, total, sec = E.cooked()
    side.title:SetText("Cooked")
    side.shelf:Hide(); side.older:Hide(); side.newer:Hide()
    for _, d in pairs(side.days) do d:Hide() end
    side.note:SetText(#rows > 0 and ("~" .. N.Gold(total) .. (sec > 0 and "  " .. N.Clock(sec) or "")) or "")
    side.empty:SetShown(#rows == 0)
    side.empty:SetText(DB.cookbook and "Nothing caught yet that you can cook." or "Open your Cooking window once to read your recipes.")
    for i, d in ipairs(rows) do
      local r = side.rows[i]
      if not r then
        r = CreateFrame("Frame", nil, side)
        r:SetSize(252, 22); r:SetPoint("TOPLEFT", 14, -36 - (i - 1) * 23)
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(18, 18); r.icon:SetPoint("LEFT"); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.name = label(r, 15); r.name:SetPoint("LEFT", 26, 0); r.name:SetWidth(136)
        r.made = label(r, 15, "RIGHT"); r.made:SetPoint("RIGHT", -58, 0); colour(r.made, DIM)
        r.worth = label(r, 15, "RIGHT"); r.worth:SetPoint("RIGHT")
        r:EnableMouse(true)
        r:SetScript("OnEnter", function(self)
          local c = self.data
          local lines = { { c.name .. " x" .. c.n, nil, GOLD }, { "Cooked", N.Gold(c.cooked) }, { "Sold raw", N.Gold(c.raw) } }
          if not c.pays then lines[#lines + 1] = { "Sells for more raw" } end
          if c.unpriced then lines[#lines + 1] = { "The dish has no auction price", nil, DIM } end
          tip(self, lines)
        end)
        r:SetScript("OnLeave", function() tip() end)
        side.rows[i] = r
      end
      r.data = d
      r.icon:SetTexture(d.icon or 134400); r.name:SetText(d.into); r.made:SetText("x" .. math.floor(d.made + 0.5)); r.worth:SetText(N.Gold(d.cooked))
      r:SetAlpha(d.pays and 1 or 0.5); r:Show()
    end
    for i = #rows + 1, #side.rows do side.rows[i]:Hide() end
    side:SetSize(#rows == 0 and 340 or 280, #rows == 0 and 68 or (44 + #rows * 23))
  end

  function ui.fillPanel()
    if not (side and showing and side:IsShown()) then return end
    if showing == "shells" then shelves() else kitchen() end
  end
  -- "shells" or "cook"; asked for the one already open, it closes
  function ui.panel(which)
    if DB.mini then ui.setMini(false) end
    if not side then makeSide() end
    showing = showing ~= which and which or nil
    back = 0
    side:ClearAllPoints()
    if (win:GetLeft() or 0) + 130 > UIParent:GetWidth() / 2 then side:SetPoint("TOPRIGHT", win, "TOPLEFT", -6, -10)
    else side:SetPoint("TOPLEFT", win, "TOPRIGHT", 6, -10) end
    side:SetShown(showing ~= nil)
    ui.fillPanel()
  end
  return ui
end

------------------------------------------------------------------------
-- at login
------------------------------------------------------------------------
local start = CreateFrame("Frame")
start:RegisterEvent("PLAYER_LOGIN")
start:SetScript("OnEvent", function(self)
  -- the key's buttons can't be made in a fight: a login in one waits for its end
  if InCombatLockdown() then self:RegisterEvent("PLAYER_REGEN_ENABLED") return end
  self:UnregisterAllEvents()
  local E = N.Engine()
  E.attach(N.Window(E))
  SLASH_NAUTILUS1, SLASH_NAUTILUS2 = "/nautilus", "/naut"
  SlashCmdList.NAUTILUS = E.command
end)
