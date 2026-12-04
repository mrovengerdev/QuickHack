local Stream = {}
local Dbg = require("qhdebug")

local LINES = 16
local LINE_H = 20
local LEFT = 36
local TOP = 150
local WIDTH = 720
local CHARS_PER_SEC = 1500
local MIN_CPS = 80
local MAX_CPS = 5000
local SCROLL_PX_PER_SEC = 80
local MIN_SCROLL = 4
local MAX_SCROLL = 500
local BAR_SCALE = 1.0
local MIN_SCALE = 0.70
local MAX_SCALE = 1.50
local CFG = "bin/x64/plugins/cyber_engine_tweaks/mods/QuickHack/stream.cfg"
local CFG_VER = 14
local FONT = "base\\gameplay\\gui\\fonts\\industry\\industry.inkfontfamily"

local color = { r = 1.5, g = 0.0, b = 0.0 }
local streamOn = true
local barOn = true
local opacity = 0.82

-- Sticky targeting + hover outline settings (build 104).
local hover = {
  stickyDeg = 2.5,    -- 0 = sticky targeting off
  method = 0,         -- 0 = direct vision-system outline, 1 = vision event (builds 104-110)
  stickyOn = false,   -- "Enable sticky targeting" (off = build 103 hover only)
  on = true,          -- Hover Outlining toggle
  scheme = 0,         -- 0 = blue/red by hackable, 1 = per object type
  slotBlue = 6,       -- palette slot used as "hackable" blue
  slotRed = 2,        -- palette slot used as "not hackable" red
  slotHuman = 6,
  slotObject = 5,
  slotCar = 4,
  fillOn = true,      -- Highlighting: fill on quickhack execute
  fillColor = 6,      -- Highlight color slot, independent of the outline
  debug = false,      -- "Enable Debug Logs" (v14; off by default)
}
local STICKY_MAX = 30.0

local canvas = nil
local parent = nil
local rows = {}
local jobs = {}
local active = nil

local function clamp(value, low, high)
  if value < low then
    return low
  end
  if value > high then
    return high
  end
  return value
end

local function tint()
  return HDRColor.new({
    Red = color.r,
    Green = color.g,
    Blue = color.b,
    Alpha = opacity,
  })
end

-- Bar row positions in HUD units, offset from the bar's usual spot; nil = default.
local rowPos = {}
local ROW_GAP = 100
local ROW_X_MIN = -1920
local ROW_X_MAX = 1920
local ROW_Y_MIN = -2040
local ROW_Y_MAX = 2040

local function rowToken(index)
  local pos = rowPos[index]
  if pos == nil then
    return ""
  end
  return string.format(" r%d=%.1f,%.1f", index, pos.x, pos.y)
end

local function hoverToken()
  return string.format(" sticky=%.1f sticon=%d hlmethod=%d hl=%d hlscheme=%d hlblue=%d hlred=%d hlhuman=%d hlobject=%d hlcar=%d hfill=%d hfcol=%d dbg=%d", hover.stickyDeg, hover.stickyOn and 1 or 0, hover.method, hover.on and 1 or 0, hover.scheme, hover.slotBlue, hover.slotRed, hover.slotHuman, hover.slotObject, hover.slotCar, hover.fillOn and 1 or 0, hover.fillColor, hover.debug and 1 or 0)
end

local function saveCfg()
  local file = io.open(CFG, "w")
  if file == nil then
    return
  end
  file:write(string.format("v%d %.4f %.4f %.4f %.4f %.1f scroll=%.1f scale=%.3f stream=%d bar=%d", CFG_VER, color.r, color.g, color.b, opacity, CHARS_PER_SEC, SCROLL_PX_PER_SEC, BAR_SCALE, streamOn and 1 or 0, barOn and 1 or 0))
  file:write(rowToken(1) .. rowToken(2) .. hoverToken() .. "\n")
  file:close()
end

local function loadCfg()
  local file = io.open(CFG, "r")
  if file == nil then
    return
  end
  local text = file:read("*a")
  file:close()
  if string.match(text or "", "stream=0") then
    streamOn = false
  end
  if string.match(text or "", "bar=0") then
    barOn = false
  end
  local ver, r, g, b, a, s = string.match(text or "", "v(%d+)%s+([%d%.]+)%s+([%d%.]+)%s+([%d%.]+)%s+([%d%.]+)%s*([%d%.]*)")
  if ver == nil then
    saveCfg()
    return
  end
  color.r = clamp(tonumber(r) or color.r, 0, 1.5)
  color.g = clamp(tonumber(g) or color.g, 0, 1.5)
  color.b = clamp(tonumber(b) or color.b, 0, 1.5)
  opacity = clamp(tonumber(a) or opacity, 0.15, 1)
  if s ~= nil and s ~= "" then
    CHARS_PER_SEC = clamp(tonumber(s) or CHARS_PER_SEC, MIN_CPS, MAX_CPS)
  end
  local scroll = string.match(text or "", "scroll=([%d%.]+)")
  -- v4 raised the default scroll to 80; older saves pick up the new default once.
  if scroll ~= nil and tonumber(ver) >= 4 then
    SCROLL_PX_PER_SEC = clamp(tonumber(scroll) or SCROLL_PX_PER_SEC, MIN_SCROLL, MAX_SCROLL)
  end
  local scale = string.match(text or "", "scale=([%d%.]+)")
  if scale ~= nil then
    BAR_SCALE = clamp(tonumber(scale) or BAR_SCALE, MIN_SCALE, MAX_SCALE)
  end
  local function num(key)
    return tonumber(string.match(text or "", "%s" .. key .. "=(%-?[%d%.]+)"))
  end
  local function slotOf(key, fallback)
    local v = num(key)
    if v == nil then
      return fallback
    end
    return math.floor(clamp(v, 1, 7) + 0.5)
  end
  hover.stickyDeg = clamp(num("sticky") or hover.stickyDeg, 0, STICKY_MAX)
  hover.stickyOn = num("sticon") == 1
  hover.method = (num("hlmethod") == 1) and 1 or 0
  -- v14: debug logs, off by default. Older configs have no dbg key.
  hover.debug = tonumber(ver) >= 14 and num("dbg") == 1
  Dbg.on = hover.debug
  if tonumber(ver) < 10 then
    -- v10: sticky targeting is opt-in and off by default; its range resets to 2.5 once.
    hover.stickyOn = false
    hover.stickyDeg = 2.5
  end
  if Dbg.on then
    print(string.format("QuickHack: sticky enabled=%s range=%.1f", tostring(hover.stickyOn), hover.stickyDeg))
  end
  if string.match(text or "", "%shl=0") then
    hover.on = false
  end
  hover.scheme = (num("hlscheme") == 1) and 1 or 0
  hover.slotBlue = slotOf("hlblue", hover.slotBlue)
  hover.slotRed = slotOf("hlred", hover.slotRed)
  hover.slotHuman = slotOf("hlhuman", hover.slotHuman)
  hover.slotObject = slotOf("hlobject", hover.slotObject)
  hover.slotCar = slotOf("hlcar", hover.slotCar)
  if num("hfill") == 0 then
    hover.fillOn = false
  end
  if tonumber(ver) < 11 then
    -- v11: Highlighting defaults on. hfill does not match hl= or hlmethod=.
    hover.fillOn = true
  end
  if tonumber(ver) < 8 then
    -- v8: default sticky range 12/8 -> 2.5. Only configs still on an old default move; custom values are kept.
    local deg = hover.stickyDeg
    if math.abs(deg - 12.0) < 0.01 or math.abs(deg - 8.0) < 0.01 then
      hover.stickyDeg = 2.5
    end
  end
  if tonumber(ver) < 6 then
    -- v6: palette slots verified in game; reset to the new defaults.
    hover.slotBlue, hover.slotRed = 6, 2
    hover.slotHuman, hover.slotObject, hover.slotCar = 6, 5, 4
  end
  hover.fillColor = slotOf("hfcol", hover.fillColor)
  if tonumber(ver) < 12 then
    -- v12: highlight color starts as the hackable outline slot. hfcol does not match hl= / hfill=.
    hover.fillColor = hover.slotBlue
  end
  -- v13: hfdur is not read and not written back. ver < 12 already ran above. hfill / hfcol stay.
  local ri = 1
  while ri <= 2 do
    local rx, ry = string.match(text or "", "%sr" .. ri .. "=(%-?[%d%.]+),(%-?[%d%.]+)")
    if rx ~= nil and tonumber(rx) ~= nil and tonumber(ry) ~= nil then
      rowPos[ri] = { x = tonumber(rx), y = tonumber(ry) }
    end
    ri = ri + 1
  end
  if tonumber(ver) < CFG_VER or scroll == nil or scale == nil then
    saveCfg()
  end
end

local function applyStyle()
  local paint = tint()
  local i = 1
  while i <= LINES do
    local row = rows[i]
    if row ~= nil then
      row:SetTintColor(paint)
      row:SetOpacity(opacity)
    end
    i = i + 1
  end
end

local titlePrinted = false

local function asText(value)
  if value == nil then
    return ""
  end
  if type(value) == "string" then
    return value
  end
  local ok, text = pcall(function()
    return tostring(value)
  end)
  if not ok or type(text) ~= "string" or text == "" or string.sub(text, 1, 8) == "userdata" then
    return ""
  end
  return text
end

local function localize(text)
  if text == nil or text == "" then
    return ""
  end
  local ok, localized = pcall(function()
    return GetLocalizedText(text)
  end)
  if ok then
    local s = asText(localized)
    if s ~= "" then
      return s
    end
  end
  if string.sub(text, 1, 7) == "LocKey#" then
    local okKey, byKey = pcall(function()
      return GetLocalizedTextByKey(CName.new(string.sub(text, 8)))
    end)
    if okKey then
      local s = asText(byKey)
      if s ~= "" then
        return s
      end
    end
    return ""
  end
  return text
end

local function titleOf(command)
  if command == nil then
    return "quickhack"
  end
  local okReds, reds = pcall(function()
    return QuickHackIcons.TitleOf(command)
  end)
  if okReds then
    local s = localize(asText(reds))
    if s ~= "" then
      return s
    end
  end
  local fields = {
    command.m_title,
    command.title,
    command.m_titleAlternative,
    command.titleAlternative,
  }
  local i = 1
  while i <= #fields do
    local s = localize(asText(fields[i]))
    if s ~= "" then
      return s
    end
    i = i + 1
  end
  local okCat, cat = pcall(function()
    local value = command.m_iconCategory
    if value == nil then
      value = command.iconCategory
    end
    if value == nil then
      return ""
    end
    return NameToString(value)
  end)
  if okCat then
    local s = asText(cat)
    if s ~= "" and s ~= "None" then
      return s
    end
  end
  local okPart, part = pcall(function()
    return QuickHackIcons.PartNameOf(command)
  end)
  if okPart then
    local s = asText(part)
    if s ~= "" and s ~= "None" then
      return s
    end
  end
  if Dbg.on and not titlePrinted then
    titlePrinted = true
    print("QuickHack: stream title missing")
  end
  return "quickhack"
end

local writeScript
local writeFailScript
local writeBlockedScript
local isKnownTitle
local writeRedactedScript
do
  local function asWriter(ok, result)
    if not ok then
      return nil
    end
    if type(result) == "function" then
      return result
    end
    if type(result) == "table" and type(result.write) == "function" then
      if type(result.writeFail) == "function" then
        writeFailScript = result.writeFail
      end
      if type(result.writeBlocked) == "function" then
        writeBlockedScript = result.writeBlocked
      end
      if type(result.isKnown) == "function" then
        isKnownTitle = result.isKnown
      end
      if type(result.writeRedacted) == "function" then
        writeRedactedScript = result.writeRedacted
      end
      return result.write
    end
    return nil
  end

  local errors = {}
  local ok, result = pcall(require, "stream_scripts")
  writeScript = asWriter(ok, result)
  if writeScript == nil then
    errors[#errors + 1] = "require: " .. tostring(ok) .. " " .. type(result) .. " " .. tostring(result)
    local paths = {
      "stream_scripts.lua",
      "bin/x64/plugins/cyber_engine_tweaks/mods/QuickHack/stream_scripts.lua",
    }
    local i = 1
    while i <= #paths and writeScript == nil do
      local path = paths[i]
      local loader, loadErr = loadfile(path)
      if loader ~= nil then
        local ran, value = pcall(loader)
        writeScript = asWriter(ran, value)
        if writeScript == nil then
          errors[#errors + 1] = path .. ": " .. tostring(ran) .. " " .. type(value) .. " " .. tostring(value)
        end
      else
        errors[#errors + 1] = path .. " missing: " .. tostring(loadErr)
      end
      i = i + 1
    end
  end

  if writeScript == nil then
    local detail = table.concat(errors, " | ")
    print("QuickHack: stream scripts failed: " .. detail)
    writeScript = function(title)
      return {
        "  :: QUICKHACK / STREAM",
        "  catalog failed: " .. detail,
        "  " .. tostring(title or ""),
      }
    end
  end
end

local REDACTED = "[REDACTED]"

-- Optional support for Quickhack Batch Uploader: its scanner rows carry a
-- QHBM_ComboID. Reading the field fails harmlessly when that mod is absent.
local function isBatch(command)
  local ok, id = pcall(function()
    return command.QHBM_ComboID
  end)
  return ok and asText(id) ~= ""
end

-- Hacks we can't identify (other mods, batches, unreadable titles) print as
-- [REDACTED] in every stream: success, RAM fail and blocked.
local function streamTitle(command)
  if command == nil or isBatch(command) then
    return REDACTED
  end
  local title = titleOf(command)
  if title == "quickhack" then
    return REDACTED
  end
  if isKnownTitle ~= nil then
    local ok, known = pcall(isKnownTitle, title)
    if ok and known == false then
      return REDACTED
    end
  end
  return title
end

-- Batches and unidentified hacks print the single [REDACTED] stream.
local function scriptsFor(command)
  local title = streamTitle(command)
  if title == REDACTED and writeRedactedScript ~= nil then
    return { writeRedactedScript() }
  end
  return { writeScript(title) }
end

local function ensure()
  if canvas ~= nil then
    local alive = pcall(function()
      canvas:GetName()
    end)
    if alive then
      return true
    end
    canvas = nil
    rows = {}
  end
  local layer = Game.GetInkSystem():GetLayer(CName.new("inkHUDLayer"))
  if layer == nil then
    return false
  end
  local window = layer:GetVirtualWindow()
  if window == nil then
    return false
  end
  canvas = inkCanvas.new()
  canvas:SetName(CName.new("quickhack_stream"))
  canvas:SetAnchor(inkEAnchor.TopLeft)
  canvas:SetAnchorPoint(Vector2.new({ X = 0.0, Y = 0.0 }))
  canvas:SetMargin(inkMargin.new({ left = LEFT, top = TOP, right = 0.0, bottom = 0.0 }))
  canvas:SetSize(Vector2.new({ X = WIDTH, Y = LINES * LINE_H }))
  canvas:SetVisible(true)
  canvas:Reparent(window, -1)
  parent = window
  rows = {}
  local i = 1
  while i <= LINES do
    local label = inkText.new()
    label:SetAnchor(inkEAnchor.TopLeft)
    pcall(function()
      label:SetFontFamily(FONT, CName.new("Regular"))
    end)
    pcall(function()
      label:SetFontStyle(CName.new("Regular"))
      label:SetHorizontalAlignment(textHorizontalAlignment.Left)
    end)
    label:SetFontSize(15)
    label:SetTintColor(tint())
    label:SetOpacity(opacity)
    label:SetVisible(false)
    label:SetText("")
    label:Reparent(canvas, -1)
    rows[i] = label
    i = i + 1
  end
  return true
end

local queue = {}

local scriptErrorPrinted = false

local function blockedReason(command)
  local ok, text = pcall(function()
    local raw = command.m_inactiveReason
    if raw == nil then
      return ""
    end
    raw = tostring(raw)
    if raw ~= "" and type(GetLocalizedText) == "function" then
      local okLoc, loc = pcall(GetLocalizedText, raw)
      if okLoc and type(loc) == "string" and loc ~= "" then
        return loc
      end
    end
    return raw
  end)
  if ok and type(text) == "string" then
    return text
  end
  return ""
end

function Stream.pushBlocked(command, override)
  if not streamOn or command == nil or writeBlockedScript == nil then
    return
  end
  local ok, lines = pcall(function()
    local why = blockedReason(command)
    if type(override) == "string" and override ~= "" and (why == "" or why == "nil") then
      why = override
    end
    return writeBlockedScript(streamTitle(command), why)
  end)
  if not ok or type(lines) ~= "table" or #lines < 1 then
    return
  end
  if active == nil then
    active = { lines = lines, index = 1 }
    return
  end
  queue[#queue + 1] = lines
end

function Stream.pushFail(command, available, cost)
  if not streamOn or command == nil or writeFailScript == nil then
    return
  end
  local ok, lines = pcall(function()
    return writeFailScript(streamTitle(command), available, cost)
  end)
  if not ok or type(lines) ~= "table" or #lines < 1 then
    return
  end
  if active == nil then
    active = { lines = lines, index = 1 }
    return
  end
  queue[#queue + 1] = lines
end

function Stream.push(command)
  if not streamOn or command == nil then
    return
  end
  local ok, scripts = pcall(scriptsFor, command)
  if not ok or type(scripts) ~= "table" or #scripts < 1 then
    if not scriptErrorPrinted then
      scriptErrorPrinted = true
      print("QuickHack: stream script failed: " .. tostring(scripts))
    end
    return
  end
  for i = 1, #scripts do
    local lines = scripts[i]
    if type(lines) == "table" and #lines > 0 then
      if active == nil then
        active = { lines = lines, index = 1 }
      else
        queue[#queue + 1] = lines
      end
    end
  end
end

local function placeRows()
  local i = 1
  while i <= LINES do
    local row = rows[i]
    local job = jobs[i]
    if row ~= nil then
      if job == nil then
        row:SetVisible(false)
      else
        local shown = string.sub(job.text, 1, job.shown)
        row:SetText(shown)
        row:SetMargin(inkMargin.new({ left = 0.0, top = job.y, right = 0.0, bottom = 0.0 }))
        row:SetSize(Vector2.new({ X = WIDTH, Y = LINE_H }))
        row:SetOpacity(opacity)
        row:SetVisible(job.y > -LINE_H and job.y < LINES * LINE_H)
      end
    end
    i = i + 1
  end
end

local function pushLine(text)
  local i = 1
  while i <= #jobs do
    jobs[i].y = jobs[i].y - LINE_H
    i = i + 1
  end
  jobs[#jobs + 1] = {
    text = text,
    shown = 0,
    y = (LINES - 1) * LINE_H,
  }
  while #jobs > LINES do
    table.remove(jobs, 1)
  end
end

function Stream.tick(dt)
  if not streamOn or not ensure() then
    return
  end
  if dt == nil or dt <= 0 then
    dt = 0.016
  end
  if dt > 0.05 then
    dt = 0.05
  end
  local step = math.floor(CHARS_PER_SEC * dt)
  if step < 1 then
    step = 1
  end
  local budget = step
  local guard = 0
  while budget > 0 and guard < 64 do
    guard = guard + 1
    if active == nil then
      if #queue == 0 then
        break
      end
      active = { lines = table.remove(queue, 1), index = 1 }
    end
    local line = active.lines[active.index]
    if type(line) ~= "string" then
      active = nil
      break
    end
    -- Start a new row once per script line, so identical lines in a row
    -- (masked hex rows, repeated meters) each get their own row.
    if active.pushed ~= active.index then
      pushLine(line)
      active.pushed = active.index
    end
    local current = jobs[#jobs]
    local need = #line - current.shown
    if need < 1 then
      need = 1
    end
    if budget >= need then
      current.shown = #line
      budget = budget - need
      active.index = active.index + 1
      if active.index > #active.lines then
        active = nil
        break
      end
    else
      current.shown = current.shown + budget
      budget = 0
    end
  end
  local i = 1
  while i <= #jobs do
    if active == nil or jobs[i] ~= jobs[#jobs] or jobs[i].shown >= #jobs[i].text then
      jobs[i].y = jobs[i].y - SCROLL_PX_PER_SEC * dt
    end
    i = i + 1
  end
  while #jobs > 0 and jobs[1].y < -LINE_H do
    table.remove(jobs, 1)
  end
  placeRows()
end

-- Color-coordinated button: tinted per color; the selected one is brighter and
-- larger. Pushes are counted and popped one by one so no style leaks (text
-- color is never changed).
local function tintedButton(label, rgb, selected)
  local k = selected and 1.0 or 0.55
  local pushed = 0
  pcall(function()
    ImGui.PushStyleColor(ImGuiCol.Button, rgb[1] * k, rgb[2] * k, rgb[3] * k, 1.0)
    pushed = pushed + 1
    ImGui.PushStyleColor(ImGuiCol.ButtonHovered, rgb[1] * 0.85, rgb[2] * 0.85, rgb[3] * 0.85, 1.0)
    pushed = pushed + 1
    ImGui.PushStyleColor(ImGuiCol.ButtonActive, rgb[1], rgb[2], rgb[3], 1.0)
    pushed = pushed + 1
  end)
  local hit
  if selected then
    hit = ImGui.Button(label, 104, 32)
  else
    hit = ImGui.Button(label, 84, 24)
  end
  while pushed > 0 do
    pcall(function()
      ImGui.PopStyleColor()
    end)
    pushed = pushed - 1
  end
  return hit
end

function Stream.drawSettings()
  local Cast = require("cast")
  if ImGui == nil or Cast.isOverlay() ~= true then
    return
  end
  local function slider(label, value, low, high, fmt)
    local nextValue, used = ImGui.SliderFloat(label, value, low, high, fmt or "%.3f")
    if type(nextValue) ~= "number" and type(used) == "number" then
      nextValue, used = used, nextValue
    end
    if type(nextValue) ~= "number" then
      return value, false
    end
    if used == true or nextValue ~= value then
      return nextValue, true
    end
    return value, false
  end
  local function section(title)
    ImGui.Spacing()
    ImGui.Text(title)
    ImGui.Separator()
  end
  local function label(text)
    ImGui.Spacing()
    ImGui.Text(text)
  end
  ImGui.SetNextWindowSize(380, 200, ImGuiCond.FirstUseEver)
  local visible = ImGui.Begin("QuickHack stream", ImGuiWindowFlags.AlwaysAutoResize)
  if visible ~= false then
    local changed = false

    section("QUICKHACK BAR")
    local barNext, barHit = ImGui.Checkbox("Show quickhack bar", barOn)
    if type(barNext) == "boolean" and (barHit == true or barNext ~= barOn) and barNext ~= barOn then
      Stream.setBarOn(barNext)
    end
    if barOn then
    label("Size")
    local nscale, scaleOk = slider("Bar size##scale", BAR_SCALE, MIN_SCALE, MAX_SCALE, "%.2f")
    if scaleOk then
      BAR_SCALE = clamp(nscale, MIN_SCALE, MAX_SCALE)
      changed = true
      pcall(function()
        local Hud = require("hud")
        if type(Hud) == "table" and type(Hud.setScale) == "function" then
          Hud.setScale(BAR_SCALE)
        end
      end)
    end
    ImGui.Text(string.format("%.0f%% of default", BAR_SCALE * 100))
    label("Position")
    ImGui.Text("Both rows show as empty frames while this overlay is open.")
    local ri = 1
    while ri <= 2 do
      local px, py = Stream.rowXY(ri)
      local nx, xOk = slider("Row " .. ri .. " X##rowx" .. ri, px, ROW_X_MIN, ROW_X_MAX, "%.0f")
      local ny, yOk = slider("Row " .. ri .. " Y##rowy" .. ri, py, ROW_Y_MIN, ROW_Y_MAX, "%.0f")
      if xOk or yOk then
        Stream.setRowPos(ri, math.floor(clamp(nx, ROW_X_MIN, ROW_X_MAX) + 0.5), math.floor(clamp(ny, ROW_Y_MIN, ROW_Y_MAX) + 0.5), true)
      end
      ri = ri + 1
    end
    if ImGui.Button("Reset row positions") then
      Stream.resetRows()
    end

    end

    ImGui.Spacing()
    section("STICKY TARGETING")
    local stickyNext = ImGui.Checkbox("Enable sticky targeting", hover.stickyOn)
    if type(stickyNext) == "boolean" and stickyNext ~= hover.stickyOn then
      hover.stickyOn = stickyNext
      changed = true
    end
    if hover.stickyOn then
      label("Sticky range (degrees around crosshair)")
      local nsticky, stickyOk = slider("Sticky range##sticky", hover.stickyDeg, 0.5, STICKY_MAX, "%.1f")
      if stickyOk then
        hover.stickyDeg = clamp(math.floor(nsticky * 2 + 0.5) / 2, 0.5, STICKY_MAX)
        changed = true
      end
      ImGui.Text("A hovered target stays hackable while it is within this angle of your crosshair.")
      local gray = pcall(function()
        ImGui.PushStyleColor(ImGuiCol.Text, 0.75, 0.75, 0.75, 1.0)
      end)
      ImGui.Text("Sticky targeting feels best with Hover Outlining enabled.")
      if gray then
        pcall(function()
          ImGui.PopStyleColor()
        end)
      end
    end

    ImGui.Spacing()
    section("HOVER OUTLINING")
    local hlNext, hlHit = ImGui.Checkbox("Hover Outlining", hover.on)
    if type(hlNext) == "boolean" and hlNext ~= hover.on then
      hover.on = hlNext
      changed = true
    end
    local SLOT_NAMES = { "Green", "Red", "Light Blue", "Orange", "Yellow", "Blue", "White" }
    local SLOT_RGB = {
      { 0.10, 0.70, 0.20 }, { 0.80, 0.10, 0.10 }, { 0.55, 0.65, 0.72 }, { 0.90, 0.50, 0.10 },
      { 0.85, 0.80, 0.10 }, { 0.15, 0.30, 0.90 }, { 0.90, 0.90, 0.90 },
    }
    -- Row of color buttons (like the stream color presets); the selected one
    -- is brighter and larger.
    local function colorButtons(title, value, id)
      ImGui.Text(title)
      local picked = value
      for i = 1, 7 do
        if tintedButton(SLOT_NAMES[i] .. "##" .. id .. i, SLOT_RGB[i], i == value) then
          picked = i
        end
        if i < 7 then
          ImGui.SameLine()
        end
      end
      return picked
    end
    if hover.on then
    local schemeBlue = ImGui.RadioButton("Blue when hackable / red when not", hover.scheme == 0)
    if schemeBlue == true and hover.scheme ~= 0 then
      hover.scheme = 0
      changed = true
    end
    local schemeType = ImGui.RadioButton("Color per object type", hover.scheme == 1)
    if schemeType == true and hover.scheme ~= 1 then
      hover.scheme = 1
      changed = true
    end
    local function pick(title, key, id)
      local v = colorButtons(title, hover[key], id)
      if v ~= hover[key] then
        hover[key] = v
        changed = true
      end
    end
    if hover.scheme == 0 then
      pick("Hackable", "slotBlue", "hlblue")
      pick("Not hackable", "slotRed", "hlred")
    else
      pick("Human", "slotHuman", "hlhuman")
      pick("Object", "slotObject", "hlobject")
      pick("Car", "slotCar", "hlcar")
    end
    local mDirect = ImGui.RadioButton("Outline method: direct (default)", hover.method == 0)
    if mDirect == true and hover.method ~= 0 then
      hover.method = 0
      changed = true
    end
    local mEvent = ImGui.RadioButton("Outline method: vision event (old)", hover.method == 1)
    if mEvent == true and hover.method ~= 1 then
      hover.method = 1
      changed = true
    end
    end

    ImGui.Spacing()
    section("HIGHLIGHTING")
    local fillNext, fillHit = ImGui.Checkbox("Highlighting (fill on quickhack execute)", hover.fillOn)
    if type(fillNext) == "boolean" and fillNext ~= hover.fillOn then
      hover.fillOn = fillNext
      changed = true
    end
    if hover.fillOn then
      local picked = colorButtons("Highlight color", hover.fillColor, "hfcol")
      if picked ~= hover.fillColor then
        hover.fillColor = picked
        changed = true
      end
    end

    ImGui.Spacing()
    section("QUICKHACK CONSOLE")
    local streamNext, streamHit = ImGui.Checkbox("Show console output", streamOn)
    if type(streamNext) == "boolean" and (streamHit == true or streamNext ~= streamOn) and streamNext ~= streamOn then
      Stream.setStreamOn(streamNext)
    end

    if streamOn then
    label("Color presets")
    local function near(a, b)
      return math.abs(color.r - a) < 0.02 and math.abs(color.g - b[1]) < 0.02 and math.abs(color.b - b[2]) < 0.02
    end
    local presets = {
      { "RED", 1.5, 0.0, 0.0, { 1.0, 0.1, 0.1 } },
      { "TEAL", 0.0, 1.5, 1.15, { 0.0, 0.85, 0.7 } },
      { "GREEN", 0.0, 1.5, 0.0, { 0.1, 0.85, 0.1 } },
      { "YELLOW", 1.5, 1.5, 0.0, { 0.95, 0.9, 0.1 } },
    }
    for pi, preset in ipairs(presets) do
      local sel = near(preset[2], { preset[3], preset[4] })
      if tintedButton(preset[1], preset[5], sel) then
        color.r, color.g, color.b = preset[2], preset[3], preset[4]
        changed = true
      end
      if pi < #presets then
        ImGui.SameLine()
      end
    end

    label("Custom color")
    local tinted = pcall(function()
      ImGui.PushStyleColor(ImGuiCol.SliderGrab, 1.0, 0.2, 0.2, 1.0)
      ImGui.PushStyleColor(ImGuiCol.SliderGrabActive, 1.0, 0.2, 0.2, 1.0)
    end)
    local nr, rOk = slider("Red##chan", color.r, 0.0, 1.5)
    if tinted then
      pcall(function()
        ImGui.PopStyleColor(2)
      end)
    end
    if rOk then
      color.r = nr
      changed = true
    end
    local tinted = pcall(function()
      ImGui.PushStyleColor(ImGuiCol.SliderGrab, 0.2, 0.9, 0.2, 1.0)
      ImGui.PushStyleColor(ImGuiCol.SliderGrabActive, 0.2, 0.9, 0.2, 1.0)
    end)
    local ng, gOk = slider("Green##chan", color.g, 0.0, 1.5)
    if tinted then
      pcall(function()
        ImGui.PopStyleColor(2)
      end)
    end
    if gOk then
      color.g = ng
      changed = true
    end
    local tinted = pcall(function()
      ImGui.PushStyleColor(ImGuiCol.SliderGrab, 0.3, 0.5, 1.0, 1.0)
      ImGui.PushStyleColor(ImGuiCol.SliderGrabActive, 0.3, 0.5, 1.0, 1.0)
    end)
    local nb, bOk = slider("Blue##chan", color.b, 0.0, 1.5)
    if tinted then
      pcall(function()
        ImGui.PopStyleColor(2)
      end)
    end
    if bOk then
      color.b = nb
      changed = true
    end
    local na, aOk = slider("Opacity##chan", opacity, 0.15, 1.0)
    if aOk then
      opacity = na
      changed = true
    end

    label("Speed")
    local ns, sOk = slider("Write (chars/sec)##rate", CHARS_PER_SEC, MIN_CPS, MAX_CPS, "%.0f")
    if sOk then
      CHARS_PER_SEC = clamp(ns, MIN_CPS, MAX_CPS)
      changed = true
    end
    local nscroll, scrollOk = slider("Scroll (pixels/sec)##rate", SCROLL_PX_PER_SEC, MIN_SCROLL, MAX_SCROLL, "%.0f")
    if scrollOk then
      SCROLL_PX_PER_SEC = clamp(nscroll, MIN_SCROLL, MAX_SCROLL)
      changed = true
    end
    end

    ImGui.Spacing()
    local dbgNext = ImGui.Checkbox("Enable Debug Logs", hover.debug)
    if type(dbgNext) == "boolean" and dbgNext ~= hover.debug then
      hover.debug = dbgNext
      Dbg.on = dbgNext
      changed = true
    end

    if changed then
      applyStyle()
      saveCfg()
    end
  end
  ImGui.End()
end

function Stream.rowPos(index)
  return rowPos[index]
end

-- Row position shown in the overlay: saved value or the default stack
-- (row 1 in the bar's usual spot, row 2 100 units below it).
function Stream.rowXY(index)
  local pos = rowPos[index]
  if pos ~= nil then
    return pos.x, pos.y
  end
  if index == 2 then
    return 0, ROW_GAP * BAR_SCALE
  end
  return 0, 0
end

function Stream.setRowPos(index, x, y, save)
  if index ~= 1 and index ~= 2 or type(x) ~= "number" or type(y) ~= "number" then
    return
  end
  rowPos[index] = { x = clamp(x, ROW_X_MIN, ROW_X_MAX), y = clamp(y, ROW_Y_MIN, ROW_Y_MAX) }
  if save then
    saveCfg()
  end
end

function Stream.saveRows()
  saveCfg()
end

function Stream.resetRows()
  rowPos[1] = nil
  rowPos[2] = nil
  saveCfg()
end

function Stream.hover()
  return hover
end

function Stream.invalidate()
  canvas = nil
  parent = nil
  rows = {}
end

function Stream.destroy()
  if canvas ~= nil and parent ~= nil then
    pcall(function()
      parent:RemoveChild(canvas)
    end)
  end
  Stream.invalidate()
  jobs = {}
  queue = {}
  active = nil
end

function Stream.isStreamOn()
  return streamOn
end

function Stream.isBarOn()
  return barOn
end

function Stream.barScale()
  return BAR_SCALE
end

function Stream.setStreamOn(on)
  streamOn = on == true
  if not streamOn then
    Stream.destroy()
  end
  saveCfg()
end

function Stream.setBarOn(on)
  barOn = on == true
  saveCfg()
end

pcall(loadCfg)

return Stream
