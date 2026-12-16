--[[ Draws a shell from a list of catches. N.Shell(parent, radius, most) makes one; shell.set(seq) gives it its chambers.

     The chambers of a nautilus are one shape, each turned and a little smaller than the last, so each is the same two
     pictures (Textures/chamber: tinted by the catch, Textures/walls: over it) turned, sized and put in its place.
     tools/art.py draws them and writes Art.lua, where they sit. ]]

local ADDON, N = ...
local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Textures\\"
local A = N.Art

-- A catch's colour by item id. The known ones are told apart where they are fished together; the rest share these.
local C = {
  coral = { 0.71, 0.35, 0.24 }, mauve = { 0.47, 0.44, 0.56 }, teal = { 0.25, 0.51, 0.53 }, peach = { 0.83, 0.56, 0.42 },
  sky = { 0.56, 0.82, 0.93 }, amber = { 0.85, 0.68, 0.33 }, sage = { 0.55, 0.64, 0.44 }, rose = { 0.77, 0.44, 0.49 },
  navy = { 0.25, 0.37, 0.55 }, sand = { 0.80, 0.71, 0.54 }, plum = { 0.54, 0.31, 0.45 }, moss = { 0.37, 0.48, 0.29 },
  rust = { 0.55, 0.29, 0.18 }, slate = { 0.38, 0.47, 0.54 }, gold = { 0.89, 0.72, 0.16 }, black = { 0.24, 0.17, 0.42 }, white = { 0.80, 0.85, 0.87 }, pink = { 0.86, 0.75, 0.76 },
}
local KNOWN = {
  [13888] = "coral", [13755] = "mauve", [13893] = "teal", [13754] = "slate", [13760] = "peach", [13889] = "sand",
  [13759] = "navy", [13758] = "rose", [13756] = "sage", [13422] = "moss", [13757] = "amber", [7080] = "sky", [7079] = "sky",
  [6358] = "navy", [6359] = "rust", [6361] = "peach", [6362] = "sage", [4603] = "amber", [6522] = "plum", [6308] = "sand",
  [6289] = "moss", [6291] = "slate", [8365] = "teal", [6317] = "rose",
  [5523] = "plum", [5524] = "plum", [7973] = "plum", [15874] = "plum", [13874] = "rust", [21113] = "rust", [21150] = "rust", [21228] = "rust",
  [5503] = "plum", [5504] = "plum", [7974] = "plum", [4655] = "plum",
  [13926] = "gold", [7971] = "black", [5498] = "white", [5500] = "pink", [4611] = "sky",                -- pearls
}
-- the big ones ("15 Pound Mud Snapper") by kind
for name, ids in pairs({ sand = { 6292, 6294, 6295 }, slate = { 6309, 6310, 6311, 6363, 6364 }, amber = { 13876, 13877, 13878, 13879, 13880 },
                         rose = { 13882, 13883, 13884, 13885, 13886, 13887 }, peach = { 13901, 13902, 13903, 13904, 13905, 13906 },
                         coral = { 13907, 13908, 13909, 13910, 13911, 13912, 13913 }, teal = { 13914, 13915, 13916, 13917 } }) do
  for _, id in ipairs(ids) do KNOWN[id] = name end
end
local REST = { "coral", "mauve", "teal", "peach", "amber", "sage", "rose", "navy", "sand", "plum", "moss", "rust", "slate" }
function N.Colour(id) return C[KNOWN[id] or REST[id % #REST + 1]] end

-- a chamber as it is kept, "13888:2" or "-": its item and how many; nil for one that got away
function N.Read(what)
  local id, n = tostring(what):match("^(%d+):(%d+)$")
  return tonumber(id), tonumber(n)
end

-- the picture nearest the size it is drawn at: a big one drawn tiny shimmers
local function picture(t, name, size, big)
  local tag = size > 45 * big and "_l" or size > 11 * big and "_m" or "_s"
  if t.tag ~= tag then t.tag = tag; t:SetTexture(TEX .. name .. tag) end
end

function N.Shell(parent, radius, most)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(radius * 2.52, radius * 2.29)
  -- the middle of the spiral, from the frame's top left
  local X, Y = radius * 1.184, -radius * 1.282
  local shell = { frame = f, radius = radius, x = X, y = Y, grow = 0 }
  local cells, seq, hot = {}, {}, nil

  local function put(t, piece, turn, scale)
    local c, s = math.cos(turn), math.sin(turn)
    local x, y = piece.x or 0, piece.y or 0
    local size = piece.size * radius * scale
    t:SetSize(size, size)
    t:ClearAllPoints()
    t:SetPoint("CENTER", f, "TOPLEFT", X + (x * c - y * s) * radius * scale, Y + (x * s + y * c) * radius * scale)
    t:SetRotation(turn)
    return size
  end

  local open = f:CreateTexture(nil, "BACKGROUND", nil, 0)
  picture(open, "mouth", put(open, A.open, 0, 1), 1)
  local plain = f:CreateTexture(nil, "BORDER", nil, 0)
  local glow = f:CreateTexture(nil, "ARTWORK", nil, 5)
  glow:SetTexture(TEX .. "chamber_l"); glow:SetBlendMode("ADD"); glow:SetAlpha(0.28); glow:Hide()

  -- where everything is, `grow` (1 to 0) of the way into the newest chamber's coming
  local function place()
    local n = math.min(#seq, most)
    for i = 0, n - 1 do
      local c = cells[i + 1]
      local e = i - shell.grow
      local turn, scale = e * A.step, math.exp(-A.grow * A.step * e)
      local size = put(c.body, A.chamber, turn, scale)
      if size < 1.5 then
        c.body:Hide(); c.walls:Hide()
      else
        put(c.walls, A.chamber, turn, scale)
        picture(c.body, "chamber", size, 1); picture(c.walls, "walls", size, 1)
        c.body:Show(); c.walls:Show()
      end
    end
    local e = n - shell.grow
    picture(plain, "plain", put(plain, A.plain, e * A.step, math.exp(-A.grow * A.step * e)), 2)
    if n > 0 then
      local c = cells[1]
      c.body:SetAlpha((c.away and 0.8 or 1) * (1 - shell.grow)); c.walls:SetAlpha((c.away and 0.9 or 1) * (1 - shell.grow))
    end
  end

  function shell.set(list)
    seq = list
    local n = math.min(#seq, most)
    for i = 1, n do
      local c = cells[i]
      if not c then
        c = { body = f:CreateTexture(nil, "ARTWORK", nil, 0), walls = f:CreateTexture(nil, "ARTWORK", nil, 2) }
        cells[i] = c
      end
      local id = N.Read(seq[#seq - i + 1])
      c.away = not id
      if id then
        local col = N.Colour(id)
        c.body:SetVertexColor(math.min(1, col[1] * 1.12), math.min(1, col[2] * 1.12), math.min(1, col[3] * 1.12)); c.body:SetAlpha(1)
        c.walls:SetVertexColor(1, 1, 1); c.walls:SetAlpha(1)
      else
        c.body:SetVertexColor(0.05, 0.09, 0.11); c.body:SetAlpha(0.8)
        c.walls:SetVertexColor(0.55, 0.52, 0.47); c.walls:SetAlpha(0.9)
      end
    end
    for i = n + 1, #cells do cells[i].body:Hide(); cells[i].walls:Hide() end
    place()
  end

  -- the newest chamber comes in over half a second; move it each frame (false once nothing moves)
  function shell.bloom() shell.at, shell.grow = 1, 1; place() end
  function shell.move(dt)
    if not shell.at then return false end
    shell.at = math.max(0, shell.at - dt * 2)
    shell.grow = shell.at * shell.at * (3 - 2 * shell.at)
    if shell.at == 0 then shell.at = nil end
    place()
    return true
  end

  -- which chamber a point is in (from the frame's top left, y up): 1 the newest; false in the open mouth; nil outside
  function shell.find(px, py)
    local dx, dy = px - X, py - Y
    local r = math.sqrt(dx * dx + dy * dy) / radius
    local t = math.atan2(dy, dx)
    local past = (t - A.mouth) % (2 * math.pi)       -- how far back round from the newest wall
    for turns = 0, 4 do
      local e = past + turns * 2 * math.pi
      local outer = math.exp(-A.grow * e)
      if r <= outer and r > outer / A.turn then
        local i = math.floor(e / A.step) + 1
        return i <= math.min(#seq, most) and i or nil
      end
    end
    local ahead = (A.mouth - t) % (2 * math.pi)
    if ahead < 1.5 and r <= math.exp(A.grow * ahead) and r > 0.4 then return false end
    return nil
  end
  function shell.light(i)
    if i == hot then return end
    hot = i
    glow:SetShown(i and true or false)
    if i then put(glow, A.chamber, (i - 1) * A.step, math.exp(-A.grow * A.step * (i - 1))) end
  end
  function shell.what(i) return seq[#seq - i + 1] end
  return shell
end
