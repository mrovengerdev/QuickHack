local Target = {}
local Dbg = require("qhdebug")

local commands = {}
local targetId = nil
local hoveredKey = nil
local hoveredEntity = nil
local generation = 0
local nextFillAt = 0
local hookPrinted = false
local seenFillErrors = {}
local outOfSightAt = nil
local hlEntity = nil
local hlKey = nil
local hlSlot = nil
local hlDirect = false
local hlCheckAt = 0
-- Observer only (build 119): last setHighlight change per entity key, so fill code
-- can tell when an outline cancel/apply may have wiped the shared native slot.
local hlTouch = {}
local hlTouchSeq = 0
local hlHackable = true
local hlErrorPrinted = false
local OUT_OF_SIGHT_GRACE = 1.0
local nextAngleLog = 0
local anchor = nil
local lastGuardTag = nil
local loggedKey = false

local function entityIdKey(entity)
  if entity == nil then
    return nil
  end
  local ok, key = pcall(function()
    local eid = entity:GetEntityID()
    if eid == nil then
      return nil
    end
    if eid.hash ~= nil and eid.hash ~= 0 then
      return tostring(eid.hash)
    end
    return tostring(eid)
  end)
  if not ok then
    return nil
  end
  return key
end

local function clearDisplay()
  local dirty = targetId ~= nil or #commands > 0
  commands = {}
  targetId = nil
  if dirty then
    generation = generation + 1
  end
end

local function clearAll()
  hoveredKey = nil
  hoveredEntity = nil
  clearDisplay()
end

local function isDefined(obj)
  if obj == nil then
    return false
  end
  local ok, defined = pcall(function()
    return IsDefined(obj)
  end)
  if ok then
    return defined
  end
  return true
end

local function sameEntity(a, b)
  if a == nil or b == nil then
    return false
  end
  if a == b then
    return true
  end
  local left = entityIdKey(a)
  local right = entityIdKey(b)
  return left ~= nil and left == right
end

-- Build 120: tick-scoped player handle. Set in Target.tick; falls back to a live
-- Game.GetPlayer() outside it. isPlayer compares entity ids against one cached key.
local tickPlayer = nil
local tickPlayerKey = nil

local function getPlayer()
  if tickPlayer ~= nil then
    return tickPlayer
  end
  return Game.GetPlayer()
end

local function isPlayer(entity, key)
  local player = getPlayer()
  if entity == player then
    return true
  end
  if tickPlayer ~= nil then
    if tickPlayerKey == nil then
      tickPlayerKey = entityIdKey(tickPlayer) or false
    end
    if tickPlayerKey == false then
      return false
    end
    if key == nil then
      key = entityIdKey(entity)
    end
    return key == tickPlayerKey
  end
  return sameEntity(entity, player)
end

local castMod = nil

local function overlayOpen()
  if castMod == nil then
    local ok, mod = pcall(require, "cast")
    if not ok or type(mod) ~= "table" then
      return false
    end
    castMod = mod
  end
  if castMod.isOverlay == nil then
    return false
  end
  return castMod.isOverlay() == true
end

local uiDefs = nil

local function menuOpen()
  local ok, value = pcall(function()
    if uiDefs == nil then
      uiDefs = Game.GetAllBlackboardDefs().UI_System
    end
    return Game.GetBlackboardSystem():Get(uiDefs):GetBool(uiDefs.IsInMenu)
  end)
  if not ok then
    uiDefs = nil
    return false
  end
  return value == true
end

local function readCyberdeck(player)
  local stats = Game.GetStatsSystem()
  local ok, value = pcall(function()
    return stats:GetStatValue(player:GetEntityID(), gamedataStatType.HasCyberdeck)
  end)
  if not ok then
    ok, value = pcall(function()
      return stats:GetStatValue(player:GetEntityID(), "HasCyberdeck")
    end)
  end
  if not ok or value == nil or value <= 0 then
    return false
  end
  return true
end

local function hasCyberdeck(player)
  return readCyberdeck(player)
end

local function hidden()
  local player = getPlayer()
  if not isDefined(player) then
    return true
  end
  local sceneOk, blocked = pcall(function()
    return QuickhackModule.IsQuickhackBlockedByScene(player)
  end)
  if overlayOpen() or menuOpen() or (sceneOk and blocked) or not hasCyberdeck(player) then
    return true
  end
  return false
end

local function copyCommands(src)
  local list = {}
  if src == nil then
    return list
  end
  local function isPlaceholder(entry)
    if not entry then
      return true
    end
    local ok, reds = pcall(function()
      return QuickHackIcons.IsPlaceholder(entry)
    end)
    if ok and reds == true then
      return true
    end
    if entry.m_noQuickhackData or entry.noQuickhackData then
      return true
    end
    local title = ""
    local okTitle, redsTitle = pcall(function()
      return QuickHackIcons.TitleOf(entry)
    end)
    if okTitle and redsTitle ~= nil then
      title = tostring(redsTitle)
    end
    title = string.upper(title)
    if string.find(title, "NO COMPATIBLE", 1, true) ~= nil then
      return true
    end
    if string.find(title, "NO QUICKHACK", 1, true) ~= nil then
      return true
    end
    return false
  end
  local function push(entry)
    if entry and not isPlaceholder(entry) then
      list[#list + 1] = entry
    end
  end
  local okLen, n = pcall(function()
    return #src
  end)
  if not okLen or type(n) ~= "number" then
    n = 0
  end
  if n == 0 then
    local okZero, head = pcall(function()
      return src[0]
    end)
    if okZero and head ~= nil then
      local i = 0
      while i < 64 do
        local okItem, entry = pcall(function()
          return src[i]
        end)
        if not okItem or entry == nil then
          break
        end
        push(entry)
        i = i + 1
      end
      return list
    end
    local okOne, first = pcall(function()
      return src[1]
    end)
    if okOne and first ~= nil then
      local i = 1
      while i <= 64 do
        local okItem, entry = pcall(function()
          return src[i]
        end)
        if not okItem or entry == nil then
          break
        end
        push(entry)
        i = i + 1
      end
    end
    return list
  end
  local i = 1
  while i <= n do
    local okItem, entry = pcall(function()
      return src[i]
    end)
    if okItem then
      push(entry)
    end
    i = i + 1
  end
  return list
end

local function ownerOf(entity)
  local ok, owner = pcall(function()
    return entity:GetVehicle()
  end)
  if ok and isDefined(owner) then
    return owner
  end
  ok, owner = pcall(function()
    return entity:GetOwner()
  end)
  if ok and isDefined(owner) then
    return owner
  end
  return nil
end

-- Kind is stable once the probes succeed. A failed probe is not stored, so a
-- not-ready entity is classified again next frame instead of stuck as "other".
local kindVal = {}
local kindCount = 0

local function rememberKind(key, kind)
  if key == nil then
    return kind
  end
  if kindCount >= 64 then
    kindVal = {}
    kindCount = 0
  end
  kindVal[key] = kind
  kindCount = kindCount + 1
  return kind
end

local function kindOf(entity)
  if not isDefined(entity) then
    return nil
  end
  local key = entityIdKey(entity)
  if isPlayer(entity, key) then
    return nil
  end
  if key ~= nil and kindVal[key] ~= nil then
    return kindVal[key]
  end
  local okDev, isDev = pcall(function()
    return entity:IsDevice()
  end)
  if okDev and isDev == true then
    return rememberKind(key, "device")
  end
  local okVeh, isVeh = pcall(function()
    return entity:IsVehicle()
  end)
  if okVeh and isVeh == true then
    return rememberKind(key, "vehicle")
  end
  local okPup, isPup = pcall(function()
    return entity:IsPuppet()
  end)
  if okPup and isPup == true then
    return rememberKind(key, "puppet")
  end
  if not okDev or not okVeh or not okPup then
    return "other"
  end
  return rememberKind(key, "other")
end

local function resolveHackable(entity)
  local kind = kindOf(entity)
  if kind == "device" or kind == "vehicle" or kind == "puppet" then
    return entity
  end
  local owner = ownerOf(entity)
  if kindOf(owner) == "device" or kindOf(owner) == "vehicle" then
    return owner
  end
  return entity
end
-- Optional support for Quickhack Batch Uploader (Nexus 34690). When that mod
-- is installed, ask it to build its batch rows for this NPC, exactly as it
-- does for the scanner wheel, and add them after the normal hacks. Without
-- the mod this does nothing.
local batchErrors = {}
local function appendBatches(entity, filled, list)
  local okCls, scanner = pcall(function()
    return QHBM_BatchScanner
  end)
  if not okCls or scanner == nil then
    return
  end
  local ok, err = pcall(function()
    local defs = Game.GetPlayer().QHBM_Definitions
    if defs == nil then
      return
    end
    for i = 1, #defs do
      local def = defs[i]
      if def ~= nil and def.enabled then
        local row = QHBM_BatchScanner.BuildRow(filled, entity, def)
        if row ~= nil then
          list[#list + 1] = row
        end
      end
    end
  end)
  if not ok then
    local msg = tostring(err)
    if not batchErrors[msg] then
      batchErrors[msg] = true
      print("QuickHack: batch rows failed: " .. msg)
    end
  end
end

local function fillList(entity)
  local ok, filled = pcall(function()
    return entity:QuickHack_FillCommands()
  end)
  if not ok then
    local msg = tostring(filled)
    if not seenFillErrors[msg] then
      seenFillErrors[msg] = true
      print("QuickHack: QuickHack_FillCommands failed: " .. msg)
    end
    return nil, msg
  end
  local list = copyCommands(filled)
  if #list == 0 then
    return nil, "empty"
  end
  if kindOf(entity) == "puppet" then
    appendBatches(entity, filled, list)
  end
  return list, nil
end

local function fillNow(entity)
  local list = fillList(entity)
  nextFillAt = os.clock() + 0.25
  if list == nil then
    commands = {}
    generation = generation + 1
    return
  end
  commands = list
  targetId = entityIdKey(entity)
  generation = generation + 1
end

local function accept(entity)
  local ok, can = pcall(function()
    return entity:CanRevealRemoteActionsWheel()
  end)
  if ok and can == true then
    return true
  end
  local kind = kindOf(entity)
  return kind == "device" or kind == "vehicle"
end

local HOVER_DEG = 2.0

-- Not cached. A component's owner can show up a frame later; holding the last
-- resolve would keep the wrong target.
local function fromLook(entity)
  if not isDefined(entity) then
    return nil
  end
  return resolveHackable(entity)
end

-- lookAtObject returns the game's look-at and a path tag (look-visible, then
-- look-any, then look-wrap). strict skips the looser queries.
-- The build 114 rule lives in hoveredNow, not here. look-wrap only runs when a
-- Lua query failed: it repeats the same two GetLookAtObject calls.
local function lookAtObject(strict)
  local player = getPlayer()
  if not isDefined(player) then
    return nil
  end
  local okSys, targeting = pcall(function()
    return Game.GetTargetingSystem()
  end)
  if okSys and targeting ~= nil then
    local okVis, visible = pcall(function()
      return targeting:GetLookAtObject(player, true, true)
    end)
    local found = fromLook(okVis and visible or nil)
    if found ~= nil then
      return found, "look-visible"
    end
    if strict then
      return nil
    end
    local okAny, any = pcall(function()
      return targeting:GetLookAtObject(player, true, false)
    end)
    found = fromLook(okAny and any or nil)
    if found ~= nil then
      return found, "look-any"
    end
    if okVis and okAny then
      return nil, "look-wrap"
    end
  end
  if strict then
    return nil
  end
  local okWrap, wrapped = pcall(function()
    return QuickHackAim.LookAt(player)
  end)
  return fromLook(okWrap and wrapped or nil), "look-wrap"
end

local function closestObject()
  local player = Game.GetPlayer()
  if not isDefined(player) then
    return nil, 999
  end
  local okEntity, entity = pcall(function()
    return QuickHackCrosshair.Closest(player)
  end)
  local okAngle, angle = pcall(function()
    return QuickHackCrosshair.ClosestAngle(player)
  end)
  if not okAngle or type(angle) ~= "number" then
    angle = 999
  end
  if not okEntity or not isDefined(entity) then
    return nil, angle
  end
  return resolveHackable(entity), angle
end

-- Build 120: Stream.hover() returns one constant table; resolve it once.
local cfgRef = nil

local function hoverCfg()
  if cfgRef ~= nil then
    return cfgRef
  end
  local ok, Stream = pcall(require, "stream")
  if not ok or type(Stream) ~= "table" or type(Stream.hover) ~= "function" then
    return nil
  end
  cfgRef = Stream.hover()
  return cfgRef
end

local function liftOf(entity)
  local kind = kindOf(entity)
  if kind == "puppet" then
    return 1.0
  elseif kind == "vehicle" then
    return 0.7
  end
  return 0.5
end

local function bodyAngle(entity)
  if not isDefined(entity) then
    return 999
  end
  local lift = liftOf(entity)
  local player = getPlayer()
  local ok, angle = pcall(function()
    return QuickHackSticky.AngleTo(player, entity, lift)
  end)
  if ok and type(angle) == "number" then
    return angle
  end
  return 999
end

-- A loose hit on an entity whose outline is still up (hlEntity) is a miss.
local function dropLoose(entity, path, outlineOn)
  local fading = isDefined(hlEntity) and sameEntity(entity, hlEntity)
  if not outlineOn and not fading then
    return false
  end
  if fading and Dbg.on then
    local key = entityIdKey(entity) or ""
    local tag = tostring(path) .. "|" .. key
    if tag ~= lastGuardTag then
      lastGuardTag = tag
      print(string.format("QuickHack: guard dropped %s on outlined target body=%.1f", tostring(path), bodyAngle(entity)))
    end
  end
  return true
end

-- Outlining off: build 103/112 loose path (look-visible, look-any, look-wrap,
-- then the 2-degree near fallback), except a loose hit on an entity whose
-- outline is still up (hlEntity) is a miss. Outlining on: only look-visible
-- acquires, every entity, every frame. The rule follows the setting, not
-- whether an outline is currently applied, so a stationary crosshair cannot
-- flicker the target on and off. Build 120: with Outlining on the loose
-- queries are skipped (every loose hit was dropped anyway).
local function hoveredNow()
  local cfg = hoverCfg()
  local outlineOn = cfg ~= nil and cfg.on == true
  local looked, path = lookAtObject(outlineOn)
  if isDefined(looked) then
    if path == "look-visible" or not dropLoose(looked, path or "look", outlineOn) then
      return looked, path or "look"
    end
  end
  if outlineOn then
    return nil, nil
  end
  local cross, angle = closestObject()
  if isDefined(cross) and type(angle) == "number" and angle <= HOVER_DEG then
    if dropLoose(cross, "near", outlineOn) then
      return nil, nil
    end
    return cross, "near"
  end
  return nil, nil
end


-- Sticky targeting: the last hovered target stays the active hackable target
-- after the cursor leaves it, while it is inside a cone of stickyDeg degrees
-- around the camera's forward ray (angle camera->target vs crosshair), still in
-- quickhack range, alive, and not hidden for more than a short grace period.
-- Dead, range, and lift are read every frame so a kill or a range exit drops
-- on that frame.
local function stickyKeep(now)
  local cfg = hoverCfg()
  if cfg == nil or cfg.stickyOn ~= true or type(cfg.stickyDeg) ~= "number" or cfg.stickyDeg <= 0 then
    return false
  end
  local entity = hoveredEntity
  if not isDefined(entity) or #commands == 0 then
    return false
  end
  local okDead, dead = pcall(function()
    return entity:IsDead()
  end)
  if okDead and dead == true then
    return false
  end
  local player = getPlayer()
  local okDist, dist = pcall(function()
    return QuickHackSticky.DistanceTo(player, entity)
  end)
  local okMax, maxRange = pcall(function()
    return QuickHackSticky.MaxRange()
  end)
  if okDist and okMax and type(dist) == "number" and type(maxRange) == "number" and dist > maxRange then
    return false
  end
  local lift = liftOf(entity)
  local okAng, angle = pcall(function()
    return QuickHackSticky.AngleTo(player, entity, lift)
  end)
  if not okAng or type(angle) ~= "number" then
    return false
  end
  if anchor ~= nil then
    local okAnc, anchorAngle = pcall(function()
      return QuickHackSticky.AngleToAnchor(player, entity, anchor.x, anchor.y, anchor.z)
    end)
    if okAnc and type(anchorAngle) == "number" and anchorAngle < angle then
      angle = anchorAngle
    end
  end
  if Dbg.on and now >= nextAngleLog then
    nextAngleLog = now + 0.5
    print(string.format("QuickHack: sticky angle=%.2f limit=%.2f", angle, cfg.stickyDeg))
  end
  if angle > cfg.stickyDeg then
    return false
  end
  local okVis, visible = pcall(function()
    return QuickHackSticky.Visible(player, entity)
  end)
  if okVis and visible == false then
    outOfSightAt = outOfSightAt or now
    if now - outOfSightAt > OUT_OF_SIGHT_GRACE then
      return false
    end
  else
    outOfSightAt = nil
  end
  return true
end

local function highlightSlot(entity, cfg)
  if cfg.scheme == 1 then
    local kind = kindOf(entity)
    if kind == "puppet" then
      return cfg.slotHuman
    elseif kind == "vehicle" then
      return cfg.slotCar
    end
    return cfg.slotObject
  end
  -- Same logic as the hotbar: red when no hack can be used right now
  -- (locked / cooldown / not enough RAM), blue when at least one can.
  return hlHackable and cfg.slotBlue or cfg.slotRed
end

local function refreshHackable(now)
  if now < hlCheckAt then
    return
  end
  hlCheckAt = now + 0.25
  local okHud, Hud = pcall(require, "hud")
  if not okHud or type(Hud) ~= "table" or type(Hud.lockState) ~= "function" then
    hlHackable = true
    return
  end
  local usable = false
  for i = 1, #commands do
    local command = commands[i]
    local okLock, locked = pcall(Hud.lockState, command)
    local okPay, canPay = pcall(Hud.canAfford, command)
    if okLock and not locked and (not okPay or canPay ~= false) then
      usable = true
      break
    end
  end
  hlHackable = usable
end

local function setHighlight(entity, slot)
  local cfg = hoverCfg()
  local direct = cfg ~= nil and cfg.method ~= 1
  -- Build 120: same entity, direct path, slot change only (the hackable flip):
  -- apply the new slot over the old one. A cancel first would clear the shared
  -- native slot and fade the outline out and back in. The apply below still
  -- records the touch, so the 119 fill refill logic sees the change.
  local swap = entity ~= nil and slot ~= nil and direct and hlDirect and hlSlot ~= nil
    and hlKey ~= nil and hlKey == hoveredKey and entity == hoveredEntity and isDefined(hlEntity)
  local old = hlEntity
  local oldSlot = hlSlot
  if not swap and isDefined(hlEntity) and hlSlot ~= nil then
    local wasDirect = hlDirect
    pcall(function()
      if wasDirect then
        QuickHackHighlight.ApplyDirect(old, oldSlot, false)
      else
        QuickHackHighlight.Apply(old, oldSlot, false)
      end
    end)
    if Dbg.on then
      print(string.format("QuickHack: outline cancel %s", wasDirect and "direct" or "event"))
    end
    if hlKey ~= nil then
      hlTouchSeq = hlTouchSeq + 1
      hlTouch[hlKey] = hlTouchSeq
    end
  end
  hlEntity = nil
  hlKey = nil
  hlSlot = nil
  if entity ~= nil and slot ~= nil then
    local ok, applied = pcall(function()
      if direct then
        return QuickHackHighlight.ApplyDirect(entity, slot, true)
      end
      return QuickHackHighlight.Apply(entity, slot, true)
    end)
    if ok and applied == true then
      hlEntity = entity
      hlKey = entityIdKey(entity)
      hlSlot = slot
      hlDirect = direct
      if hlKey ~= nil then
        hlTouchSeq = hlTouchSeq + 1
        hlTouch[hlKey] = hlTouchSeq
      end
    else
      if swap then
        pcall(function()
          QuickHackHighlight.ApplyDirect(old, oldSlot, false)
        end)
      end
      if not hlErrorPrinted then
        hlErrorPrinted = true
        print("QuickHack: outline failed: " .. tostring(applied))
      end
    end
  end
end

-- Outlines the active target (hovered or sticky); removed when the target
-- changes, drops, or the outlining toggle is off.
local function updateHighlight(now, active)
  local cfg = hoverCfg()
  if cfg == nil or cfg.on ~= true or not active or not isDefined(hoveredEntity) then
    if hlEntity ~= nil then
      setHighlight(nil, nil)
    end
    return
  end
  refreshHackable(now)
  local slot = highlightSlot(hoveredEntity, cfg)
  if hlEntity ~= nil and hlKey == hoveredKey and hlSlot == slot then
    return
  end
  setHighlight(hoveredEntity, slot)
end

local function showEntity(entity, fallbackKey)
  local list = fillList(entity)
  if list == nil then
    return false
  end
  hoveredKey = entityIdKey(entity) or fallbackKey
  hoveredEntity = entity
  targetId = hoveredKey
  commands = list
  generation = generation + 1
  nextFillAt = os.clock() + 0.25
  return true
end

local nextAnchorAt = 0
local function updateAnchor(entity, force)
  local nowT = os.clock()
  if not force and nowT < nextAnchorAt then
    return
  end
  nextAnchorAt = nowT + 0.1
  -- Build 120: the anchor is only read by sticky targeting; no camera queries
  -- with sticky off. The table is reused.
  local cfg = hoverCfg()
  if cfg == nil or cfg.stickyOn ~= true then
    anchor = nil
    return
  end
  local player = getPlayer()
  local ok, x, y, z = pcall(function()
    return QuickHackSticky.AnchorOffset(player, entity, 0), QuickHackSticky.AnchorOffset(player, entity, 1), QuickHackSticky.AnchorOffset(player, entity, 2)
  end)
  if ok and type(x) == "number" and type(y) == "number" and type(z) == "number" then
    if anchor == nil then
      anchor = { x = x, y = y, z = z }
    else
      anchor.x, anchor.y, anchor.z = x, y, z
    end
  else
    anchor = nil
  end
end

-- Debug logs only (Settings: Enable Debug Logs).
local function noteTarget(entity, path)
  if not Dbg.on then
    return
  end
  local key = nil
  if isDefined(entity) then
    key = entityIdKey(entity) or ""
  end
  if loggedKey == false then
    loggedKey = key
    if key == nil then
      return
    end
  elseif key == loggedKey then
    return
  else
    loggedKey = key
  end
  local cfg = hoverCfg()
  local kind = "none"
  local body = 999
  local hlmatch = false
  if isDefined(entity) then
    kind = kindOf(entity) or "other"
    body = bodyAngle(entity)
    hlmatch = isDefined(hlEntity) and sameEntity(entity, hlEntity)
  end
  local hl = (cfg ~= nil and cfg.on == true) and 1 or 0
  local method = (cfg ~= nil and cfg.method == 1) and "event" or "direct"
  local sticky = (cfg ~= nil and cfg.stickyOn == true) and "on" or "off"
  print(string.format("QuickHack: target %s path=%s body=%.1f outline=%d outmatch=%s method=%s sticky=%s", kind, path or "none", body, hl, tostring(hlmatch), method, sticky))
end

local function acquire(entity, source)
  local key = nil
  local defined = isDefined(entity)
  if defined then
    key = entityIdKey(entity)
  end
  if not defined or isPlayer(entity, key) or not accept(entity) then
    -- Not hovering a hackable target: keep the previous one while it is in
    -- sticky range, otherwise drop it.
    if hoveredKey ~= nil and stickyKeep(os.clock()) then
      return true
    end
    if hoveredKey ~= nil or #commands > 0 then
      clearAll()
      anchor = nil
      noteTarget(nil, "none")
    end
    outOfSightAt = nil
    return false
  end
  outOfSightAt = nil
  if key == hoveredKey and isDefined(hoveredEntity) and #commands > 0 then
    if source == "look-visible" then
      updateAnchor(entity)
    end
    return true
  end
  -- A held sticky target is only replaced by a target the crosshair is really
  -- on, never by a merely nearby one from the 2-degree fallback.
  if (source == nil or source == "near") and hoveredKey ~= nil and key ~= hoveredKey and stickyKeep(os.clock()) then
    return true
  end
  if showEntity(entity, key) then
    updateAnchor(entity, true)
    noteTarget(entity, source)
    return true
  end
  clearAll()
  noteTarget(nil, "none")
  return false
end

-- Build 120: the nameplate hook re-ran the whole acquire path on every
-- nameplate event; Target.tick already acquires every frame, so both are no-ops.
function Target.onHoverId(value)
end

function Target.install()
end

-- Fill (Highlighting) is a separate appearance from the outline. It must not
-- write hlEntity: the 114 guard reads that. Build 119: one entry per entity
-- (fills[key]), each with its own expiry on the dt clock. Moving off removes
-- only the outline; the fill stays until its upload + effect ends.
-- os.clock() is process CPU time and can run faster than wall time. Targeting,
-- sticky, and anchor keep using it. The fill timer uses onUpdate dt only.
local fills = {}
local pendingRestore = {}
local fillClock = 0
local tickCount = 0
local FILL_FLOOR = 0.3
local blueFillLogged = false

local function applyFill(entity, fill, outline, on)
  return QuickHackHighlight.ApplyFill(entity, fill, outline, on)
end

local function finiteNumber(value)
  return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function parseSpan(text)
  if type(text) ~= "string" then
    return nil, nil
  end
  local normalized = string.gsub(text, ",", ".")
  local upload, effect = string.match(normalized, "([%+%-]?%d+%.?%d*)%s+([%+%-]?%d+%.?%d*)")
  return tonumber(upload), tonumber(effect)
end

-- QuickhackData.m_uploadTime / m_duration. Accessor first: Lua reads of some
-- fields on this class come back empty. Direct field read is the fallback.
local function commandSpan(command)
  local upload, effect
  if command == nil then
    return nil, nil
  end
  local ok, text = pcall(function()
    return QuickHackCast.CommandTimes(command)
  end)
  if ok then
    upload, effect = parseSpan(text)
  end
  if not finiteNumber(upload) then
    pcall(function()
      upload = tonumber(command.m_uploadTime)
    end)
  end
  if not finiteNumber(effect) then
    pcall(function()
      effect = tonumber(command.m_duration)
    end)
  end
  return upload, effect
end

local function fillLength(command)
  local upload, effect = commandSpan(command)
  local uploadOk = finiteNumber(upload) and upload >= 0
  local effectOk = finiteNumber(effect) and effect > 0
  local uploadS = uploadOk and upload or 0
  local effectS = effectOk and effect or 0
  local caseName = effectOk and "upload+effect" or "upload-only"
  if not uploadOk and not effectOk then
    caseName = "floor"
  end
  local total = uploadS + effectS
  if total < FILL_FLOOR then
    total = FILL_FLOOR
    if caseName ~= "floor" then
      caseName = caseName .. "+floor"
    end
  end
  return uploadS, effectS, total, caseName
end

-- Outline slot the outline code is showing on this entity right now (read
-- only: hlKey/hlSlot are written by setHighlight alone), else 0.
local function shownOutline(key, cfg)
  if cfg ~= nil and cfg.on == true and hlKey == key and isDefined(hlEntity) and hlSlot ~= nil then
    return hlSlot
  end
  return 0
end

-- Ends one entry. expired + still the outlined target: the fill is cancelled
-- and the outline is re-applied two ticks later (the cancel is a queued event
-- that clears the native slot, so a same-tick direct outline would be wiped).
local function clearFill(key, reason)
  local entry = fills[key]
  if entry == nil then
    return
  end
  fills[key] = nil
  local cfg = hoverCfg()
  local restore = reason == "expired" and cfg ~= nil and cfg.on == true and hoveredKey == key and hlKey == key and isDefined(hlEntity) and hlSlot ~= nil
  if isDefined(entry.entity) then
    pcall(function()
      applyFill(entry.entity, entry.fill, entry.outline, false)
    end)
  end
  if restore then
    pendingRestore[#pendingRestore + 1] = { key = key, at = tickCount + 2 }
    if Dbg.on then
      print("QuickHack: highlight clear restore=outline reason=" .. reason)
    end
    return
  end
  if Dbg.on then
    print("QuickHack: highlight clear restore=none reason=" .. reason)
  end
end

local function processRestores()
  local keep = {}
  for i = 1, #pendingRestore do
    local item = pendingRestore[i]
    if tickCount < item.at then
      keep[#keep + 1] = item
    elseif fills[item.key] == nil then
      local cfg = hoverCfg()
      if cfg ~= nil and cfg.on == true and hlKey == item.key and isDefined(hlEntity) and hlSlot ~= nil then
        local entity = hlEntity
        local slot = hlSlot
        local direct = hlDirect
        pcall(function()
          if direct then
            return QuickHackHighlight.ApplyDirect(entity, slot, true)
          end
          return QuickHackHighlight.Apply(entity, slot, true)
        end)
      end
    end
  end
  pendingRestore = keep
end

-- Stack-only cancel + add on the entity (no reveal toggle). Re-adding the same
-- entry would not re-apply (vanilla 103630-103637), so cancel first.
local function refill(entry, outline, reason)
  if not isDefined(entry.entity) then
    return
  end
  pcall(function()
    QuickHackHighlight.ApplyFillStack(entry.entity, entry.fill, entry.outline, false)
    QuickHackHighlight.ApplyFillStack(entry.entity, entry.fill, outline, true)
  end)
  entry.outline = outline
  entry.seen = hlTouch[entry.key] or 0
  if Dbg.on then
    print(string.format("QuickHack: highlight reassert reason=%s outline=%d", reason, outline))
  end
end

local function maintainFill(now, forceClear)
  if forceClear then
    for key in pairs(fills) do
      clearFill(key, "menu")
    end
    return
  end
  if next(fills) == nil and #pendingRestore == 0 then
    return
  end
  processRestores()
  local cfg = hoverCfg()
  for key, entry in pairs(fills) do
    if not isDefined(entry.entity) then
      clearFill(key, "invalid")
    elseif now >= entry.untilAt then
      clearFill(key, "expired")
    else
      local want = shownOutline(key, cfg)
      if want ~= entry.outline then
        refill(entry, want, "outline-change")
      elseif (hlTouch[key] or 0) > entry.seen then
        refill(entry, want, "outline-wipe")
      end
    end
  end
end

function Target.onHackExecuted(command)
  local cfg = hoverCfg()
  if cfg == nil or cfg.fillOn ~= true then
    return
  end
  local entity = hoveredEntity
  if not isDefined(entity) then
    return
  end
  local key = entityIdKey(entity)
  if key == nil then
    return
  end
  local color = cfg.fillColor or 6
  if color < 1 or color > 7 then
    color = 6
  end
  local okIndex, indexed = pcall(function()
    return QuickHackHighlight.FillIndexForButton(color)
  end)
  if not okIndex or type(indexed) ~= "number" or indexed < 1 or indexed > 7 then
    print("QuickHack: highlight fill index failed for color=" .. tostring(color))
    return
  end
  local fill = indexed
  local outline = shownOutline(key, cfg)
  local uploadS, effectS, total, caseName = fillLength(command)
  local old = fills[key]
  if old ~= nil and isDefined(old.entity) then
    pcall(function()
      QuickHackHighlight.ApplyFillStack(old.entity, old.fill, old.outline, false)
    end)
  end
  local ok, applied = pcall(function()
    return applyFill(entity, fill, outline, true)
  end)
  if not ok or applied ~= true then
    return
  end
  fills[key] = {
    entity = entity,
    key = key,
    fill = fill,
    outline = outline,
    untilAt = fillClock + total,
    seen = hlTouch[key] or 0,
  }
  if Dbg.on and color == 6 and not blueFillLogged then
    blueFillLogged = true
    print("QuickHack: highlight blue has no fill slot; closest fill=5 Light Blue")
  end
  if Dbg.on then
    local name = "?"
    pcall(function()
      local title = QuickHackIcons.TitleOf(command)
      if type(title) == "string" and title ~= "" then
        name = title
      end
    end)
    print(string.format("QuickHack: highlight apply %s hack=%s color=%d fill=%d outline=%d upload=%.2f effect=%.2f total=%.2f path=ping-reveal case=%s%s", kindOf(entity) or "other", name, color, fill, outline, uploadS, effectS, total, caseName, old ~= nil and " restart=1" or ""))
  end
end

local function acquireNow()
  return acquire(hoveredNow())
end

local function tickInner(dt)
  local now = os.clock()
  local step = dt
  if type(step) ~= "number" or step ~= step or step < 0 then
    step = 0
  end
  fillClock = fillClock + step
  tickCount = tickCount + 1
  if hidden() then
    nextFillAt = 0
    clearDisplay()
    updateHighlight(now, false)
    maintainFill(fillClock, true)
    return
  end

  local ok, armed = pcall(acquireNow)
  if not ok then
    local msg = tostring(armed)
    if not seenFillErrors[msg] then
      seenFillErrors[msg] = true
      print("QuickHack: acquire failed: " .. msg)
    end
    maintainFill(fillClock, false)
    return
  end
  pcall(updateHighlight, now, armed == true)
  maintainFill(fillClock, false)
  if not armed then
    return
  end
  if now >= nextFillAt then
    fillNow(hoveredEntity)
  end
end

-- xpcall keeps the original traceback; tickRun reads dt from an upvalue so no
-- closure is allocated per frame.
local traceback = (debug ~= nil and debug.traceback) or tostring
local tickDt = 0
local function tickRun()
  tickInner(tickDt)
end

function Target.tick(dt)
  tickPlayer = Game.GetPlayer()
  tickPlayerKey = nil
  tickDt = dt
  local ok, err = xpcall(tickRun, traceback)
  tickPlayer = nil
  tickPlayerKey = nil
  if not ok then
    error(err, 0)
  end
end

function Target.getCommands()
  return commands
end

function Target.getGeneration()
  return generation
end

return Target
