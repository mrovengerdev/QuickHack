# QuickHack — install and in-game test

Mod for Cyberpunk 2077 2.5 and Cyber Engine Tweaks 1.38.1. Looking at a hackable target shows its quickhack icons at bottom center, using the game's own hack icons. The keys you bind in CET start that slot's upload on the press. Upload duration stays the vanilla time. The bar does not require scan mode. Holding scan does not slow time. This mod does not write scan duration.

## Requirements

Install with Vortex before this mod. Each native plugin must be a 2.5 build.

1. RED4ext 1.31.0 or later. Required by redscript and Codeware. This mod ships no native plugin.
2. redscript. Compiles `QuickHack.reds` so Lua can call private `TranslateChoicesIntoQuickSlotCommands` through `QuickHack_FillCommands`.
3. Cyber Engine Tweaks 1.38.1. Lua host, ink bar, and the bindings menu.
4. [Codeware](https://www.nexusmods.com/cyberpunk2077/mods/7780) 1.21 or later, for game patch 2.5. Required for `ResRef.ToString`, which the icon lookup uses to read each hack's icon atlas path. This zip does not include Codeware; install it separately, then this mod.

Launch the game once so redscript finishes its first compile, then quit.

## Vortex

On the PC where the game is installed:

1. Zip `bin`, `r6`, and `archive` so all three are at the root of the zip, not nested in an extra folder. Command: `zip -r QuickHack.zip bin r6 archive`
2. Vortex, Mods, Install From File, select `QuickHack.zip`, Enable, Deploy Mods.
3. Confirm files landed at `<game>\bin\x64\plugins\cyber_engine_tweaks\mods\QuickHack\init.lua`, `<game>\r6\scripts\QuickHack\QuickHack.reds`, and `<game>\archive\pc\mod\quickhack.archive`. `<game>` is the folder that contains `bin` and `r6`. Steam example: `C:\Program Files (x86)\Steam\steamapps\common\Cyberpunk 2077`.
4. If either file is missing, copy those two trees by hand into `<game>` and Deploy again.

## Manual install

Copy `bin`, `r6`, and `archive` from this repo onto `<game>`, merging folders. The three confirm paths above must exist.

## Bindings

This mod does not hard-bind 1-9. Bindings are CET Inputs, not Hotkeys. Inputs still fire while you hold W. Hotkeys do not.

1. Restart the game after installing this zip. Reload Mods is not enough for a new input list.
2. Open the CET overlay. Bindings. Open the Inputs group, not Hotkeys.
3. Assign `Quickhack 1` through `Quickhack 9`. They have no default key.
4. If a key is already used by the game, clear that conflict or pick a free key. Unbound slots do nothing.
5. The digit on the bar is the slot (`Quickhack 1`), not the keyboard key you chose.

## First launch

1. CET console must contain `QuickHack ready`.
2. It must not contain `nameplate hook failed` or `QuickHack_FillCommands failed`.
3. If redscript failed, confirm [Codeware](https://www.nexusmods.com/cyberpunk2077/mods/7780) 1.21 or later is installed and enabled, then open `<game>\r6\logs\` and read the newest `redscript_rCURRENT.log`. Fix the compile error before testing gameplay. Reload mods from the CET overlay after Lua edits. Restart the game after `.reds` edits.

## Gameplay checks

Load a save with a cyberdeck, on foot, not in a menu. Bind at least `Quickhack 1`.

1. Look at a hostile netrunner or a hackable device. Within one look, the game's quickhack icons (same art as the vanilla hack list, not colored squares) appear at bottom center. The scanner does not need to be held.
2. Look at the floor. The bar disappears as soon as the cursor is no longer over the object.
3. Look at a target with few hacks, then one with many. The 1 icon does not slide. Empty slots to the right stay empty and do not pull 1 toward center.
4. Press the key bound to `Quickhack 1` while holding W. The vanilla upload starts on that press. Upload progress appears immediately and lasts the normal time for that hack, not zero. No scan windup before the upload starts. Holding the key does not start a second upload.
5. A grey icon is locked (cooldown, ICE, no RAM). Its number still sits in that slot. Pressing its slot does nothing.
6. A camera or vehicle uses the same slot row. There is no separate vehicle key row.
7. Hold the normal scan key. Time stays full speed. The vanilla quickhack list still appears. Scan duration stays the game's per-target time. Our bar still follows the nameplate target.
8. Open the CET overlay and press the bound key. Nothing casts. Close the overlay and the key works again.
9. CET console stays quiet during 30 seconds of looking through a crowd. No repeating error line, and no per-second status line.

## Uninstall

Disable or delete the Vortex mod, or delete the two paths in the confirm step. Restart the game.

## Build 104: sticky targeting + hover highlight
- Overlay (CET) > STICKY TARGETING: range slider 0-30 deg (default 12, 0 = off). Hover a target, move the crosshair off it: hotbar stays while within range; hovering another target replaces it; dead / out of range / hidden >1s drops it.
- Overlay > HOVER HIGHLIGHTING: toggle, scheme (blue/red by hackable, or per type human/object/car), color buttons (Green, Red, Light Blue, Orange, Yellow, Blue, White; fixed game colors, not RGB). Build 105: sticky angle fixed (was radians), log "QuickHack: sticky angle=X limit=Y" in CET console.
- Build 106: sticky default 8 deg (old 12 default migrates), color buttons tinted with selected one brighter/larger (also console color presets), held sticky target only replaced by a crosshair look-at target, sticky also measured to the aimed point on big objects; CET log lines: 'sticky angle=', 'target acquired ... via look|near'.
- Build 107: with sticky range > 0, new targets need the game's visible look-at only (no near/looser fallbacks); range 0 = build 103 rules. Log: 'target acquired <kind> via look-visible|look-any|look-wrap|near'.
- Build 108: acquisition is exactly the build 103 rule again at every sticky range (look-at visible, look-at any, aim wrapper, 2-degree near). New opt-in 'Strict hover' checkbox = visible look-at only.
- Build 109: default sticky range 2.5 deg (old defaults 12 and 8 migrate; custom values are kept). Overlay note: "Sticky targeting feels best with Hover Highlighting enabled."
- Build 110: 'Highlight guard' (default on): the outlined target is not re-acquired through the loose look-at queries; anchor only refreshes on the visible look-at. Log: 'loose hover <path> highlighted=true|false' tells whether the highlight feeds back into hover.
- Build 111: Strict hover == sticky range 0 (no hold; 103 acquisition). Collapsing settings: bar off hides size/position, console off hides colors/speed, highlighting off hides scheme/colors/method, strict hover hides sticky range. Highlight guard removed. New default highlight method 'direct' (VisionModeSystem.ForceVisionAppearance, no vision-component event); old event method selectable.
- Build 112: 'Enable sticky targeting' checkbox replaces Strict hover; default OFF (build 103 hover only); range slider (default 2.5) shown only when enabled; configs older than v10 reset to disabled/2.5. CET prints 'QuickHack: sticky enabled=.. range=..' at load.
- Build 113: while Hover Highlighting is on and a target is outlined, acquire only via look-visible (look-any, look-wrap, and the 2-degree near fallback do not acquire, including other entities). A loose hit on the outlined target is always a miss. Highlight off keeps the build 112/103 loose path. CET log once per target change: 'QuickHack: target <kind|none> path=<look-visible|look-any|look-wrap|near|none> body=<deg> hl=<0|1> hlmatch=<true|false> method=<direct|event> sticky=<on|off>'. Guard reject, once per path change: 'QuickHack: guard dropped <path> on highlighted target body=<deg>'. Cancel: 'QuickHack: highlight cancel <direct|event>'.
- Build 114: outlining follows the setting, not whether an outline is currently applied. Outlining on: only look-visible acquires, every entity, every frame (no look-any, look-wrap, or 2-degree near). Outlining off: build 112/103 loose path, except a loose hit on an entity whose outline is still fading is a miss. Fixes the sticky-off flicker where a loose hit outlined a target one frame and the guard cleared it the next. The hover feature is named Outlining (border only); Highlighting is reserved for a future fill. Saved cfg keys unchanged (hl=, hlmethod=). CET logs: 'QuickHack: target <kind|none> path=<look-visible|look-any|look-wrap|near|none> body=<deg> outline=<0|1> outmatch=<true|false> method=<direct|event> sticky=<on|off>'; 'QuickHack: guard dropped <path> on outlined target body=<deg>' (once per path change); 'QuickHack: outline cancel <direct|event>'.
- Build 116: HIGHLIGHTING (default on) paints a fill in the outline color slot when a quickhack executes, for the duration slider (0.1-3.0s, default 0.5, step 0.1). Then outline-only if that target is still selected and Outlining is on, otherwise the appearance is cancelled. Works with Outlining off (fill, then nothing). A new execute on another target clears the previous fill immediately. Config v11 keys hfill and hfdur; older configs reset to on / 0.5. CET: 'QuickHack: highlight apply <kind> slot=<n> dur=<s> method=<direct|event>' and 'QuickHack: highlight clear restore=<outline|none>'. Targeting unchanged.
- Build 117: Highlighting fill uses Ping's path (forced-highlight event, Netrunner pattern, reveal) so the interior shows in normal view, not only a border. Highlight color is its own palette row, separate from the outline color. Config v12 key hfcol; older configs copy the hackable outline slot once. CET: 'QuickHack: highlight apply <kind> color=<n> dur=<s> method=event path=ping-reveal' and 'QuickHack: highlight clear restore=<outline|none>'. Targeting unchanged.
- Build 118: Highlight fill color is remapped onto the fill palette (button Green/Red/Light Blue/Orange/Yellow/White -> fill 4/7/5/6/1/3). Blue has no fill slot (GetFillColorIndex is 0 or 1-7 only) and uses fill 5, Light Blue. Fill length is the executed command's upload + effect (m_uploadTime + m_duration), not a slider; instant or zero effect covers upload only, with a 0.3s floor. The fill clock is onUpdate dt, not os.clock. Duration slider and hfdur are gone. Config v13 keeps hfill and hfcol and does not write hfdur. CET: 'QuickHack: highlight apply <kind> color=<b> fill=<f> upload=<s> effect=<s> total=<s> path=ping-reveal case=<upload+effect|upload-only|floor>' and 'QuickHack: highlight clear restore=<outline|none> reason=<expired|moved|menu|retarget>'. A short upload or effect that is raised to 0.3s appends +floor. Targeting unchanged.
- Build 119: Highlighting fill is per entity and independent of the outline. It is instant (zero transitions), and it is re-sent (log: highlight reassert reason=outline-change|outline-wipe) when the outline code cancels or changes the outline on that entity, since both share one native slot. Moving the crosshair off removes only the outline; the fill stays until upload + effect ends (log: highlight clear restore=none reason=expired), or restore=outline if that target is still outlined and Outlining is on. A second execute on another target keeps the first fill. Re-execute on the same target restarts it (restart=1). Menu/overlay still clears all fills (reason=menu). Apply log now has hack=<name> and outline=<slot>. Test: Contagion should log total= upload+effect. Targeting code unchanged.
- Build 120: logs and performance. All diagnostic logs (sticky angle, target, outline cancel, guard, fill apply/clear/reassert, status, drag, bar-on-window, tryCast skipped, sticky enabled, title missing) now print only with Settings > Enable Debug Logs (bottom checkbox, off by default, config v14 key dbg). Real errors and the load banner always print. Perf: one look-at query per frame with Outlining on, nameplate re-acquire removed, tick-scoped player, kind cached only after a successful probe, no anchor queries with sticky off, hackable flip swaps the outline in place (no cancel), HUD: hide-once when no target, ink skipped when cost/lock/icon are unchanged (inputs read every frame), 2 Hz bind label, no per-frame closures in onUpdate. Accept, look-at resolve, sticky dead/range, deck stat, and canvas liveness stay per frame so a miss, a death, a deck change, or a dead widget is not held.
- Build 121: the outline is always the vision event path (QuickHackHover, Medium, instant: zero transitions). Direct native outline code and the Outline method radios are gone; config v15 ignores an old hlmethod key. Because nothing writes the native slot by hand, Ping and other highlights stay on the game stack and return when the hover entry is removed. Hackable flip: new entry added first, then the old one removed (no fade, no gap). Fill refill (outline-change) also adds the new entry before removing the old. Dropped: the outline-wipe refill and the two-tick processRestores (both only compensated for direct native writes; at fill expiry the game falls back to the still-stacked outline). Menu/hidden and onShutdown event-cancel the outline and every fill (Target.clearHighlights). Test: Ping returns after unhover; fill-on override; move-off keeps fill; flip no fade; Contagion timing; shutdown/reload mid-hover leaves nothing; menu clear; targeting unchanged; old config migrates.
