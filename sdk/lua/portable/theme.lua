-- Portable Handheld Semantic Theme Engine (LuaJIT 5.1 / LÖVE 11.5)
-- 5 WCAG-verified handheld color palettes with instant hot-swap & persistence.

local Theme = {}

local function hexToRgba(hex)
  local clean = tostring(hex or "#000000"):gsub("#", "")
  local r = tonumber(string.sub(clean, 1, 2), 16) or 0
  local g = tonumber(string.sub(clean, 3, 4), 16) or 0
  local b = tonumber(string.sub(clean, 5, 6), 16) or 0
  return { r / 255, g / 255, b / 255, 1 }
end

local DEFINITIONS = {
  {
    id = "midnight_neon",
    slug = "midnight-neon",
    name = "Midnight Neon",
    hex = {
      bg      = "#070B12",
      surface = "#101826",
      panel   = "#182236",
      border  = "#6A82AE",
      primary = "#5CFFE6",
      accent  = "#FF4D8D",
      text    = "#F4F7FF",
      muted   = "#A9B7D0",
      ok      = "#3DDC97",
      warn    = "#FFC857",
      danger  = "#FF8A96",
      focus   = "#FFE14A"
    },
    onPrimary = "#070B12"
  },
  {
    id = "dmg_olive",
    slug = "dmg-olive",
    name = "DMG Olive",
    hex = {
      bg      = "#C6D4A4",
      surface = "#B7C98A",
      panel   = "#9BBC0F",
      border  = "#306230",
      primary = "#0F380F",
      accent  = "#245624",
      text    = "#0F380F",
      muted   = "#1A4018",
      ok      = "#143816",
      warn    = "#4A2A00",
      danger  = "#6E1020",
      focus   = "#0F380F"
    },
    onPrimary = "#C6D4A4"
  },
  {
    id = "famicom_classic",
    slug = "famicom-classic",
    name = "Famicom Classic",
    hex = {
      bg      = "#1A120E",
      surface = "#2A1B14",
      panel   = "#3A261C",
      border  = "#C4A484",
      primary = "#C8102E",
      accent  = "#E6B325",
      text    = "#FFF4E5",
      muted   = "#D7B89A",
      ok      = "#C5E6A0",
      warn    = "#FFC857",
      danger  = "#FFB0A4",
      focus   = "#FFD56A"
    },
    onPrimary = "#FFF4E5"
  },
  {
    id = "amoled_black",
    slug = "amoled-black",
    name = "AMOLED Black",
    hex = {
      bg      = "#000000",
      surface = "#000000",
      panel   = "#101010",
      border  = "#6A6A6A",
      primary = "#7CFFB2",
      accent  = "#FFD56A",
      text    = "#F2F2F2",
      muted   = "#A1A1A1",
      ok      = "#3DDC97",
      warn    = "#FFB020",
      danger  = "#FF8A96",
      focus   = "#FFFFFF"
    },
    onPrimary = "#000000"
  },
  {
    id = "paper_light",
    slug = "paper-light",
    name = "Paper Light",
    hex = {
      bg      = "#F7F4EC",
      surface = "#E7E1D4",
      panel   = "#FFFCF7",
      border  = "#1C1915",
      primary = "#0E3A78",
      accent  = "#9A3412",
      text    = "#14120E",
      muted   = "#3A342C",
      ok      = "#0E6B3C",
      warn    = "#8A4B00",
      danger  = "#9F1239",
      focus   = "#0B1F4D"
    },
    onPrimary = "#F7F4EC"
  }
}

local BY_ID = {}
for idx, def in ipairs(DEFINITIONS) do
  local colors = {}
  for k, hex in pairs(def.hex) do
    colors[k] = hexToRgba(hex)
  end
  colors.onPrimary = hexToRgba(def.onPrimary)
  def.colors = colors
  def.index = idx
  BY_ID[def.id] = def
  BY_ID[def.slug] = def
end

local state = {
  currentIdx = 1,
  revision = 1,
  listeners = {}
}

function Theme.list()
  return DEFINITIONS
end

function Theme.current()
  return DEFINITIONS[state.currentIdx]
end

function Theme.revision()
  return state.revision
end

function Theme.color(tokenName, alpha)
  local c = Theme.current().colors[tokenName] or Theme.current().colors.text
  if alpha ~= nil then
    return c[1], c[2], c[3], alpha
  end
  return c[1], c[2], c[3], c[4] or 1
end

function Theme.setColor(tokenName, alpha)
  love.graphics.setColor(Theme.color(tokenName, alpha))
end

function Theme.set(idOrIndex, persist)
  local target = nil
  if type(idOrIndex) == "number" then
    local i = ((idOrIndex - 1) % #DEFINITIONS) + 1
    target = DEFINITIONS[i]
  elseif type(idOrIndex) == "string" then
    local norm = string.lower(idOrIndex)
    target = BY_ID[norm]
  end
  if not target then
    return false, "unknown theme: " .. tostring(idOrIndex)
  end
  state.currentIdx = target.index
  state.revision = state.revision + 1
  for _, fn in ipairs(state.listeners) do
    fn(target, state.revision)
  end
  if persist ~= false and love and love.filesystem then
    pcall(function()
      love.filesystem.write("portable_theme.json", string.format('{"v":1,"theme":"%s"}\n', target.id))
    end)
  end
  return true, target
end

function Theme.next()
  return Theme.set((state.currentIdx % #DEFINITIONS) + 1)
end

function Theme.prev()
  return Theme.set(((state.currentIdx - 2) % #DEFINITIONS) + 1)
end

function Theme.loadSaved()
  if love and love.filesystem and love.filesystem.getInfo("portable_theme.json") then
    local raw = love.filesystem.read("portable_theme.json")
    if raw then
      local id = string.match(raw, '"theme"%s*:%s*"([^"]+)"')
      if id and BY_ID[id] then
        Theme.set(id, false)
        return id
      end
    end
  end
  return Theme.current().id
end

function Theme.subscribe(fn)
  state.listeners[#state.listeners + 1] = fn
  return function()
    for i = #state.listeners, 1, -1 do
      if state.listeners[i] == fn then
        table.remove(state.listeners, i)
      end
    end
  end
end

return Theme
