@addMethod(ScriptedPuppet)
public final func QuickHack_FillCommands() -> array<ref<QuickhackData>> {
  let actionRecords: array<wref<ObjectAction_Record>>;
  let commands: array<ref<QuickhackData>>;
  let context: GetActionsContext;
  let puppetActions: array<ref<PuppetAction>>;
  context = this.GetPS().GenerateContext(gamedeviceRequestType.Remote, Device.GetInteractionClearance(), GameInstance.GetPlayerSystem(this.GetGame()).GetLocalPlayerControlledGameObject(), this.GetEntityID());
  this.GetRecord().ObjectActions(actionRecords);
  this.GetPS().GetAllChoices(actionRecords, context, puppetActions);
  this.TranslateChoicesIntoQuickSlotCommands(puppetActions, commands);
  return commands;
}

@addMethod(Device)
public final func QuickHack_FillCommands() -> array<ref<QuickhackData>> {
  let actions: array<ref<DeviceAction>>;
  let commands: array<ref<QuickhackData>>;
  let context: GetActionsContext;
  context = this.GetDevicePS().GenerateContext(gamedeviceRequestType.Remote, Device.GetInteractionClearance(), GameInstance.GetPlayerSystem(this.GetGame()).GetLocalPlayerControlledGameObject(), this.GetEntityID());
  this.GetDevicePS().GetRemoteActions(actions, context);
  if this.m_isQhackUploadInProgerss && !this.IsActionQueueEnabled() || this.IsActionQueueFull() {
    ScriptableDeviceComponentPS.SetActionsInactiveAll(actions, "LocKey#7020");
  };
  QuickHackableHelper.TranslateActionsIntoQuickSlotCommands(actions, commands, this, this.GetDevicePS());
  return commands;
}

@addMethod(VehicleObject)
public final func QuickHack_FillCommands() -> array<ref<QuickhackData>> {
  let actions: array<ref<DeviceAction>>;
  let commands: array<ref<QuickhackData>>;
  let context: GetActionsContext;
  context = this.GetVehiclePS().GenerateContext(gamedeviceRequestType.Remote, Device.GetInteractionClearance(), GameInstance.GetPlayerSystem(this.GetGame()).GetLocalPlayerControlledGameObject(), this.GetEntityID());
  this.GetVehiclePS().GetRemoteActions(actions, context);
  if this.m_isQhackUploadInProgress && !this.IsActionQueueEnabled() || this.IsActionQueueFull() {
    ScriptableDeviceComponentPS.SetActionsInactiveAll(actions, "LocKey#7020");
  };
  if this.IsActionQueueEnabled() {
    QuickHackableQueueHelper.CheckAndSetInactivityReasonForVehicleActions(actions, this.m_currentlyUploadingAction);
  };
  QuickHackableHelper.TranslateActionsIntoQuickSlotCommands(actions, commands, this, this.GetVehiclePS());
  return commands;
}

public class QuickHackCrosshair extends IScriptable {
  public final static func Closest(player: ref<GameObject>) -> ref<GameObject> {
    let angleDistance: EulerAngles;
    let component: wref<TargetingComponent>;
    let searchQuery: TargetSearchQuery;
    if !IsDefined(player) {
      return null;
    };
    TargetSearchQuery.SetComponentFilter(searchQuery, TargetComponentFilterType.QuickHack);
    searchQuery.searchFilter = TSF_Quickhackable();
    searchQuery.maxDistance = SNameplateRangesData.GetMaxDisplayRange();
    component = GameInstance.GetTargetingSystem(player.GetGame()).GetComponentClosestToCrosshair(player, angleDistance, searchQuery) as TargetingComponent;
    if !IsDefined(component) {
      return null;
    };
    return component.GetEntity() as GameObject;
  }

  public final static func ClosestAngle(player: ref<GameObject>) -> Float {
    let angleDistance: EulerAngles;
    let component: wref<TargetingComponent>;
    let searchQuery: TargetSearchQuery;
    if !IsDefined(player) {
      return 999.00;
    };
    TargetSearchQuery.SetComponentFilter(searchQuery, TargetComponentFilterType.QuickHack);
    searchQuery.searchFilter = TSF_Quickhackable();
    searchQuery.maxDistance = SNameplateRangesData.GetMaxDisplayRange();
    component = GameInstance.GetTargetingSystem(player.GetGame()).GetComponentClosestToCrosshair(player, angleDistance, searchQuery) as TargetingComponent;
    if !IsDefined(component) {
      return 999.00;
    };
    return MaxF(AbsF(angleDistance.Yaw), AbsF(angleDistance.Pitch));
  }
}

// Sticky targeting + hover outline helpers.
public class QuickHackSticky extends IScriptable {
  // Angle in degrees between the camera's forward ray and the line from the
  // camera to the target (lifted by zOffset). A true circular cone around the
  // crosshair. 999 when it cannot be computed.
  public final static func AngleTo(player: ref<GameObject>, target: ref<GameObject>, zOffset: Float) -> Float {
    let cam: ref<CameraSystem>;
    let xform: Transform;
    let origin: Vector4;
    let toTarget: Vector4;
    let forward: Vector4;
    let dot: Float;
    if !IsDefined(player) || !IsDefined(target) {
      return 999.00;
    };
    cam = GameInstance.GetCameraSystem(player.GetGame());
    if !IsDefined(cam) || !cam.GetActiveCameraWorldTransform(xform) {
      return 999.00;
    };
    origin = Transform.GetPosition(xform);
    toTarget = target.GetWorldPosition() - origin;
    toTarget.Z += zOffset;
    if Vector4.Length(toTarget) < 0.01 {
      return 0.00;
    };
    toTarget = Vector4.Normalize(toTarget);
    forward = Vector4.Normalize(cam.GetActiveCameraForward());
    dot = ClampF(Vector4.Dot(forward, toTarget), -1.00, 1.00);
    // AcosF returns radians (build 104 treated it as degrees, so the cone was ~57x too wide).
    return AcosF(dot) * 57.29578;
  }

  // Offset (axis 0=x,1=y,2=z) from the target's origin to the point on the
  // crosshair ray at the target's distance: where the player is aiming on the
  // object. Used as a second anchor so big objects measure from the aimed spot.
  public final static func AnchorOffset(player: ref<GameObject>, target: ref<GameObject>, axis: Int32) -> Float {
    let cam: ref<CameraSystem>;
    let xform: Transform;
    let origin: Vector4;
    let point: Vector4;
    let off: Vector4;
    let dist: Float;
    if !IsDefined(player) || !IsDefined(target) {
      return 0.00;
    };
    cam = GameInstance.GetCameraSystem(player.GetGame());
    if !IsDefined(cam) || !cam.GetActiveCameraWorldTransform(xform) {
      return 0.00;
    };
    origin = Transform.GetPosition(xform);
    dist = Vector4.Distance(origin, target.GetWorldPosition());
    point = origin + Vector4.Normalize(cam.GetActiveCameraForward()) * dist;
    off = point - target.GetWorldPosition();
    if axis == 0 {
      return off.X;
    };
    if axis == 1 {
      return off.Y;
    };
    return off.Z;
  }

  // Angle in degrees to the point (target origin + offset).
  public final static func AngleToAnchor(player: ref<GameObject>, target: ref<GameObject>, ox: Float, oy: Float, oz: Float) -> Float {
    let cam: ref<CameraSystem>;
    let xform: Transform;
    let toPoint: Vector4;
    let forward: Vector4;
    if !IsDefined(player) || !IsDefined(target) {
      return 999.00;
    };
    cam = GameInstance.GetCameraSystem(player.GetGame());
    if !IsDefined(cam) || !cam.GetActiveCameraWorldTransform(xform) {
      return 999.00;
    };
    toPoint = target.GetWorldPosition() + new Vector4(ox, oy, oz, 0.00) - Transform.GetPosition(xform);
    if Vector4.Length(toPoint) < 0.01 {
      return 0.00;
    };
    forward = Vector4.Normalize(cam.GetActiveCameraForward());
    return AcosF(ClampF(Vector4.Dot(forward, Vector4.Normalize(toPoint)), -1.00, 1.00)) * 57.29578;
  }

  public final static func DistanceTo(player: ref<GameObject>, target: ref<GameObject>) -> Float {
    if !IsDefined(player) || !IsDefined(target) {
      return 9999.00;
    };
    return Vector4.Distance(player.GetWorldPosition(), target.GetWorldPosition());
  }

  public final static func MaxRange() -> Float {
    return SNameplateRangesData.GetMaxDisplayRange();
  }

  public final static func Visible(player: ref<GameObject>, target: ref<GameObject>) -> Bool {
    if !IsDefined(player) || !IsDefined(target) {
      return false;
    };
    return GameInstance.GetTargetingSystem(player.GetGame()).IsVisibleTarget(player, target);
  }
}

public class QuickHackHighlight extends IScriptable {
  // The game's outline colors are palette slots, not RGB. Slot -> the
  // EFocusOutlineType the game maps to that palette slot (GetOutlineColorIndex).
  public final static func OutlineForSlot(slot: Int32) -> EFocusOutlineType {
    switch slot {
      case 1:
        return EFocusOutlineType.FRIENDLY;
      case 2:
        return EFocusOutlineType.HOSTILE;
      case 3:
        return EFocusOutlineType.NEUTRAL;
      case 4:
        return EFocusOutlineType.WEAKSPOT;
      case 5:
        return EFocusOutlineType.QUEST;
      case 6:
        return EFocusOutlineType.ITEM;
      case 7:
        return EFocusOutlineType.DISTRACTION;
    };
    return EFocusOutlineType.INVALID;
  }

  // Direct path: talks to the vision system only. No ForceVisionApperanceEvent,
  // so none of the vision component's stack / HUD refresh / reveal handling
  // runs for the target. Outline-only (fill 0). slot = outline palette index.
  public final static func ApplyDirect(target: ref<GameObject>, slot: Int32, on: Bool) -> Bool {
    let appearance: VisionAppearance;
    let vision: ref<VisionModeSystem>;
    if !IsDefined(target) || slot < 1 || slot > 7 {
      return false;
    };
    vision = GameInstance.GetVisionModeSystem(target.GetGame());
    if !IsDefined(vision) {
      return false;
    };
    if on {
      appearance.fill = 0;
      appearance.outline = slot;
      appearance.showThroughWalls = false;
      vision.ForceVisionAppearance(target, appearance, 0.15);
    } else {
      vision.CancelForceVisionAppearance(target, 0.15);
    };
    return true;
  }

  // Outline-only (no fill) forced outline through the same
  // ForceVisionApperanceEvent path the game uses for focus mode and Ping.
  // Remove with the same slot that applied it.
  public final static func Apply(target: ref<GameObject>, slot: Int32, on: Bool) -> Bool {
    let evt: ref<ForceVisionApperanceEvent>;
    let data: ref<FocusForcedHighlightData>;
    let hud: ref<HighlightInstance>;
    if !IsDefined(target) || slot < 1 || slot > 7 {
      return false;
    };
    hud = new HighlightInstance();
    hud.SetContext(HighlightContext.OUTLINE, false, false, false);
    data = new FocusForcedHighlightData();
    data.sourceID = target.GetEntityID();
    data.sourceName = n"QuickHackHover";
    data.highlightType = EFocusForcedHighlightType.INVALID;
    data.outlineType = QuickHackHighlight.OutlineForSlot(slot);
    data.priority = EPriority.Medium;
    data.InitializeWithHudInstruction(hud);
    data.inTransitionTime = 0.15;
    data.outTransitionTime = 0.15;
    evt = new ForceVisionApperanceEvent();
    evt.forcedHighlight = data;
    evt.apply = on;
    evt.ignoreStackEvaluation = false;
    target.QueueEvent(evt);
    return true;
  }

  // Fill palette is not the outline palette. Maxwell, build 117, button n sent
  // fill index n: Green->Yellow, Red->Gray, Light Blue->White, Orange->Green,
  // Yellow->Light Blue, Blue->Orange, White->Red.
  // Fill index -> color: 1 Yellow, 2 Gray, 3 White, 4 Green, 5 Light Blue,
  // 6 Orange, 7 Red.
  // Button -> fill index: Green 4, Red 7, Light Blue 5, Orange 6, Yellow 1,
  // White 3. Blue: GetFillColorIndex (vanilla 53385-53419) returns 0 for NPC
  // and the INVALID fallthrough, and 1-7 for every other EFocusForcedHighlightType.
  // Nothing returns 8+. Index 0 is not a blue slot, and ApplyFill rejects fill < 1.
  // Blue uses the closest fill, 5 (Light Blue).
  public final static func FillIndexForButton(button: Int32) -> Int32 {
    switch button {
      case 1:
        return 4;
      case 2:
        return 7;
      case 3:
        return 5;
      case 4:
        return 6;
      case 5:
        return 1;
      case 6:
        return 5;
      case 7:
        return 3;
    };
    return 0;
  }

  // highlightType whose GetFillColorIndex equals the fill index (not the button).
  // The event path cannot write VisionAppearance.fill directly.
  public final static func FillTypeForSlot(slot: Int32) -> EFocusForcedHighlightType {
    switch slot {
      case 1:
        return EFocusForcedHighlightType.QUEST;
      case 2:
        return EFocusForcedHighlightType.NEUTRAL;
      case 3:
        return EFocusForcedHighlightType.DISTRACTION;
      case 4:
        return EFocusForcedHighlightType.CLUE;
      case 5:
        return EFocusForcedHighlightType.IMPORTANT_INTERACTION;
      case 6:
        return EFocusForcedHighlightType.WEAKSPOT;
      case 7:
        return EFocusForcedHighlightType.AOE;
    };
    return EFocusForcedHighlightType.INVALID;
  }

  // One native slot: fill and outline together. on=false cancels the slot.
  public final static func ApplyDirectStyled(target: ref<GameObject>, fill: Int32, outline: Int32, on: Bool) -> Bool {
    let appearance: VisionAppearance;
    let vision: ref<VisionModeSystem>;
    if !IsDefined(target) {
      return false;
    };
    vision = GameInstance.GetVisionModeSystem(target.GetGame());
    if !IsDefined(vision) {
      return false;
    };
    if on {
      appearance.fill = fill;
      appearance.outline = outline;
      appearance.showThroughWalls = false;
      vision.ForceVisionAppearance(target, appearance, 0.00);
    } else {
      vision.CancelForceVisionAppearance(target, 0.00);
    };
    return true;
  }

  // Ping's filled look in normal view is a forced-highlight event plus a
  // reveal (ScriptedPuppet Ping removal undoes both). Direct
  // ForceVisionAppearance only draws the border outside scanner mode.
  // Cancel must pass the same fill and outline slots that applied it.
  // sourceName is not the outline's QuickHackHover.
  public final static func ApplyFillStack(target: ref<GameObject>, fill: Int32, outline: Int32, on: Bool) -> Bool {
    let evt: ref<ForceVisionApperanceEvent>;
    let data: ref<FocusForcedHighlightData>;
    let hud: ref<HighlightInstance>;
    if !IsDefined(target) || fill < 1 || fill > 7 {
      return false;
    };
    hud = new HighlightInstance();
    if outline >= 1 && outline <= 7 {
      hud.SetContext(HighlightContext.FULL, false, true, true);
    } else {
      hud.SetContext(HighlightContext.FILL, false, true, true);
    };
    data = new FocusForcedHighlightData();
    data.sourceID = target.GetEntityID();
    data.sourceName = n"QuickHackFill";
    data.highlightType = QuickHackHighlight.FillTypeForSlot(fill);
    if outline >= 1 && outline <= 7 {
      data.outlineType = QuickHackHighlight.OutlineForSlot(outline);
    } else {
      data.outlineType = EFocusOutlineType.INVALID;
    };
    data.priority = EPriority.High;
    data.patternType = VisionModePatternType.Netrunner;
    data.InitializeWithHudInstruction(hud);
    data.isRevealed = true;
    data.inTransitionTime = 0.00;
    data.outTransitionTime = 0.00;
    evt = new ForceVisionApperanceEvent();
    evt.forcedHighlight = data;
    evt.apply = on;
    evt.ignoreStackEvaluation = false;
    target.QueueEvent(evt);
    return true;
  }

  // Fill event plus the reveal. Build 119: the HighlightInstance is instant
  // (zero transitions) and the Lua side re-sends the stack entry when the
  // outline code clears the shared native slot.
  public final static func ApplyFill(target: ref<GameObject>, fill: Int32, outline: Int32, on: Bool) -> Bool {
    if !QuickHackHighlight.ApplyFillStack(target, fill, outline, on) {
      return false;
    };
    GameObject.SendForceRevealObjectEvent(target, on, n"QuickHackFill");
    return true;
  }
}

public class QuickHackAim extends IScriptable {
  public final static func LookAt(player: ref<GameObject>) -> ref<GameObject> {
    let looked: ref<GameObject>;
    if !IsDefined(player) {
      return null;
    };
    looked = GameInstance.GetTargetingSystem(player.GetGame()).GetLookAtObject(player, true, true);
    if IsDefined(looked) {
      return looked;
    };
    return GameInstance.GetTargetingSystem(player.GetGame()).GetLookAtObject(player, true, false);
  }
}

public class QuickHackIconLoad extends IScriptable {
  public let image: wref<inkImage>;
  public let part: CName;

  public func OnIconLoaded() -> Void {
    if IsDefined(this.image) {
      this.image.SetVisible(true);
      this.image.SetOpacity(1.00);
      this.image.SetTexturePart(this.part);
    };
  }
}

public class QuickHackIcons extends IScriptable {
  public final static func RequestIcon(image: wref<inkImage>, iconID: TweakDBID, owner: wref<IScriptable>) -> Void {
    let iconRef: ref<UIIconReference>;
    let load: ref<QuickHackIconLoad>;
    let record: wref<UIIcon_Record>;
    let controller: wref<inkGameController>;
    if !IsDefined(image) || !TDBID.IsValid(iconID) {
      return;
    };
    iconRef = new UIIconReference();
    iconRef.iconID = iconID;
    load = new QuickHackIconLoad();
    load.image = image;
    record = TweakDBInterface.GetUIIconRecord(iconID);
    if IsDefined(record) {
      load.part = record.AtlasPartName();
    };
    if IsDefined(owner) {
      controller = owner as inkGameController;
      if IsDefined(controller) {
        InkImageUtils.RequestSetImage(controller, image, iconID);
      };
    };
    image.RequestSetImage(iconRef, load, n"OnIconLoaded");
  }

  public final static func DebugOf(command: ref<QuickhackData>) -> String {
    let path: String;
    let part: String;
    if !IsDefined(command) {
      return "no-command";
    };
    if !TDBID.IsValid(command.m_icon) {
      return "icon-id-invalid";
    };
    path = QuickHackIcons.AtlasPath(command.m_icon);
    part = QuickHackIcons.PartName(command.m_icon);
    if StrLen(path) == 0 {
      return "no-uiicon-record";
    };
    return path + " part=" + part;
  }

  public final static func AtlasPath(iconID: TweakDBID) -> String {
    let record: wref<UIIcon_Record> = TweakDBInterface.GetUIIconRecord(iconID);
    if !TDBID.IsValid(iconID) || !IsDefined(record) {
      return "";
    };
    return ResRef.ToString(record.AtlasResourcePath());
  }

  public final static func PartName(iconID: TweakDBID) -> String {
    let record: wref<UIIcon_Record> = TweakDBInterface.GetUIIconRecord(iconID);
    if !TDBID.IsValid(iconID) || !IsDefined(record) {
      return "";
    };
    return NameToString(record.AtlasPartName());
  }

  public final static func PartNameOf(command: ref<QuickhackData>) -> String {
    if !IsDefined(command) {
      return "";
    };
    return QuickHackIcons.PartName(command.m_icon);
  }

  public final static func CostOf(command: ref<QuickhackData>) -> Int32 {
    if !IsDefined(command) {
      return -1;
    };
    if command.m_cost > 0 {
      return command.m_cost;
    };
    if IsDefined(command.m_action) {
      let actionCost: Int32 = command.m_action.GetCost();
      if actionCost > 0 {
        return actionCost;
      };
    };
    if command.m_costRaw > 0 {
      return command.m_costRaw;
    };
    return command.m_cost;
  }

  public final static func TitleOf(command: ref<QuickhackData>) -> String {
    let title: String;
    let localized: String;
    let part: String;
    if !IsDefined(command) {
      return "";
    };
    title = command.m_title;
    if StrLen(title) == 0 {
      title = command.m_titleAlternative;
    };
    if StrLen(title) > 0 {
      localized = GetLocalizedText(title);
      if StrLen(localized) > 0 {
        return localized;
      };
      return title;
    };
    if NotEquals(command.m_iconCategory, n"") && NotEquals(command.m_iconCategory, n"None") {
      return NameToString(command.m_iconCategory);
    };
    part = QuickHackIcons.PartNameOf(command);
    if StrLen(part) > 0 && NotEquals(part, "None") {
      return part;
    };
    return "";
  }

  public final static func IsPlaceholder(command: ref<QuickhackData>) -> Bool {
    let title: String;
    if !IsDefined(command) {
      return true;
    };
    if command.m_noQuickhackData {
      return true;
    };
    title = QuickHackIcons.TitleOf(command);
    if StrFindFirst(title, "NO COMPATIBLE") >= 0 || StrFindFirst(title, "No Compatible") >= 0 || StrFindFirst(title, "no compatible") >= 0 {
      return true;
    };
    if StrFindFirst(command.m_title, "NO COMPATIBLE") >= 0 || StrFindFirst(command.m_titleAlternative, "NO COMPATIBLE") >= 0 {
      return true;
    };
    return false;
  }

  public final static func MakeBarOn(root: wref<inkCompoundWidget>, width: Float, height: Float, bottom: Float) -> wref<inkCanvas> {
    let existing: wref<inkWidget>;
    let bar: ref<inkCanvas>;
    let margin: inkMargin;
    if !IsDefined(root) {
      return null;
    };
    existing = root.GetWidget(n"quickhack_bar");
    if IsDefined(existing) {
      root.RemoveChild(existing);
    };
    bar = new inkCanvas();
    bar.SetName(n"quickhack_bar");
    bar.SetAnchor(inkEAnchor.BottomCenter);
    bar.SetAnchorPoint(new Vector2(0.50, 1.00));
    bar.SetSize(new Vector2(width, height));
    margin.left = 0.00;
    margin.top = 0.00;
    margin.right = 0.00;
    margin.bottom = bottom;
    bar.SetMargin(margin);
    bar.SetVisible(false);
    bar.Reparent(root, -1);
    return bar;
  }

  public final static func MakeBar(controller: wref<inkGameController>, width: Float, height: Float, bottom: Float) -> wref<inkCanvas> {
    if !IsDefined(controller) {
      return null;
    };
    return QuickHackIcons.MakeBarOn(controller.GetRootCompoundWidget(), width, height, bottom);
  }

  public final static func TintIcon(widget: wref<inkWidget>, red: Bool) -> Bool {
    let image: wref<inkImage>;
    let path: CName;
    if !IsDefined(widget) {
      return false;
    };
    path = n"MainColors.Blue";
    if red {
      path = n"MainColors.Red";
    };
    image = QuickHackIcons.FindImage(widget);
    if !IsDefined(image) {
      return false;
    };
    image.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    image.BindProperty(n"tintColor", path);
    return true;
  }

  public final static func FindImage(widget: wref<inkWidget>) -> wref<inkImage> {
    let image: wref<inkImage>;
    let compound: wref<inkCompoundWidget>;
    let i: Int32;
    let found: wref<inkImage>;
    if !IsDefined(widget) {
      return null;
    };
    image = widget as inkImage;
    if IsDefined(image) {
      return image;
    };
    compound = widget as inkCompoundWidget;
    if IsDefined(compound) {
      i = 0;
      while i < compound.GetNumChildren() {
        found = QuickHackIcons.FindImage(compound.GetWidgetByIndex(i));
        if IsDefined(found) {
          return found;
        };
        i += 1;
      };
    };
    return null;
  }

  public final static func TrySpawnOwned(controller: wref<inkGameController>, parent: wref<inkCompoundWidget>, path: ResRef, item: CName, command: ref<QuickhackData>, slot: Int32, x: Float, y: Float, size: Float) -> Bool {
    let spawned: wref<inkWidget>;
    let image: wref<inkImage>;
    let margin: inkMargin;
    let imageName: CName;
    let old: wref<inkWidget>;
    if !IsDefined(controller) || !IsDefined(parent) || !IsDefined(command) {
      return false;
    };
    imageName = StringToName("qhicon" + IntToString(slot));
    old = parent.GetWidget(StringToName("qhspawn" + IntToString(slot)));
    if IsDefined(old) {
      parent.RemoveChild(old);
    };
    old = parent.GetWidget(imageName);
    if IsDefined(old) {
      parent.RemoveChild(old);
    };
    spawned = controller.SpawnFromExternal(parent, path, item);
    if !IsDefined(spawned) {
      return false;
    };
    image = QuickHackIcons.FindImage(spawned);
    if !IsDefined(image) {
      parent.RemoveChild(spawned);
      return false;
    };
    spawned.SetName(imageName);
    spawned.SetAnchor(inkEAnchor.TopLeft);
    spawned.SetAnchorPoint(new Vector2(0.00, 0.00));
    spawned.SetSize(new Vector2(size, size));
    spawned.SetFitToContent(false);
    spawned.SetVisible(true);
    spawned.SetOpacity(1.00);
    margin.left = x;
    margin.top = y;
    margin.right = 0.00;
    margin.bottom = 0.00;
    spawned.SetMargin(margin);
    image.SetAnchor(inkEAnchor.Fill);
    image.SetAnchorPoint(new Vector2(0.50, 0.50));
    image.SetSize(new Vector2(size, size));
    image.SetFitToContent(false);
    image.SetVisible(true);
    image.SetOpacity(1.00);
    image.SetActiveTextureType(inkTextureType.StaticTexture);
    image.SetStyle(r"base\\gameplay\\gui\\common\\main_colors.inkstyle");
    QuickHackIcons.RequestIcon(image, command.m_icon, controller);
    return true;
  }

  public final static func LibraryReason(controller: wref<inkGameController>, parent: wref<inkCompoundWidget>, command: ref<QuickhackData>, slot: Int32, x: Float, y: Float, size: Float) -> String {
    if !IsDefined(controller) {
      return "no-controller";
    };
    if !IsDefined(parent) {
      return "no-parent";
    };
    if !IsDefined(command) || !TDBID.IsValid(command.m_icon) {
      return "no-icon-id";
    };
    if QuickHackIcons.TrySpawnOwned(controller, parent, r"quickhack\\hud\\slot.inkwidget", n"Slot", command, slot, x, y, size) {
      return "ok";
    };
    return "spawn-nil";
  }
}

public class QuickHackCast extends IScriptable {
  // Same checks the game's own scanner list uses to lock a hack, done here in
  // redscript because Lua reads of m_cooldownTweak/m_inactiveReason come back
  // empty. "" means usable; anything else is the localized reason.
  public final static func LockReason(command: ref<QuickhackData>) -> String {
    let player: ref<GameObject>;
    let sAction: ref<ScriptableDeviceAction>;
    let reason: String;
    if !IsDefined(command) || command.m_noQuickhackData {
      return "";
    };
    if command.m_isLocked {
      reason = command.m_inactiveReason;
      if StrLen(reason) == 0 {
        return "LOCKED";
      };
      return GetLocalizedText(reason);
    };
    player = GetPlayer(GetGameInstance());
    if IsDefined(player) && TDBID.IsValid(command.m_cooldownTweak) && StatusEffectSystem.ObjectHasStatusEffect(player, command.m_cooldownTweak) {
      return "COOLDOWN";
    };
    if !IsDefined(command.m_action) {
      return "BLOCKED";
    };
    if command.m_action.IsInactive() {
      sAction = command.m_action as ScriptableDeviceAction;
      if IsDefined(sAction) && StrLen(sAction.GetInactiveReason()) > 0 {
        return GetLocalizedText(sAction.GetInactiveReason());
      };
      return "BLOCKED";
    };
    return "";
  }

  public final static func DebugStatus(command: ref<QuickhackData>) -> String {
    if !IsDefined(command) {
      return "nil";
    };
    return "locked=" + BoolToString(command.m_isLocked) + " reason=" + command.m_inactiveReason + " cd=" + FloatToString(command.m_cooldown) + " tweak=" + TDBID.ToStringDEBUG(command.m_cooldownTweak) + " action=" + BoolToString(IsDefined(command.m_action));
  }

  // Lua reads of some QuickhackData fields come back empty (see LockReason).
  // "upload duration" of the executed command. Puppets, devices, and vehicles
  // all store those on QuickhackData.
  public final static func CommandTimes(command: ref<QuickhackData>) -> String {
    if !IsDefined(command) {
      return "";
    };
    return FloatToString(command.m_uploadTime) + " " + FloatToString(command.m_duration);
  }

  public final static func Execute(player: ref<GameObject>, command: ref<QuickhackData>) -> Bool {
    let cmd: ref<QuickSlotCommandUsed>;
    if !IsDefined(player) || !IsDefined(command) || command.m_noQuickhackData || command.m_isLocked || !IsDefined(command.m_action) {
      return false;
    };
    cmd = new QuickSlotCommandUsed();
    cmd.action = command.m_action;
    player.QueueEventForEntityID(command.m_actionOwner, cmd);
    return true;
  }
}
