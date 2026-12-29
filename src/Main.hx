package mods.weapon_evaluator;

import account.AvatarInfo;
import account.ItemInfo;
import brain.stateMachine.State;
import brain.stateMachine.StateMachine;
import brain.uI.UIObject;
import facade.GameMasterLocale;
import gameMasterDictionary.GMHero;
import gameMasterDictionary.GMLegendaryModifier;
import gameMasterDictionary.GMModifier;
import gameMasterDictionary.GMWeaponItem;
import mods.api.Context;
import mods.api.Dictionaries;
import mods.api.MenuButton;
import mods.api.Mod;
import mods.api.dungeon.Hero;
import mods.api.settings.Choice;
import mods.api.settings.Flag;
import mods.api.settings.KeyAction;
import mods.weapon_evaluator.Evaluator;
import mods.weapon_evaluator.LoadoutPlanner;
import mods.weapon_evaluator.ShopCalendar;
import mods.weapon_evaluator.ui.BuildsWindow;
import mods.weapon_evaluator.ui.CalendarWindow;
import mods.weapon_evaluator.ui.EvalPanel;
import mods.weapon_evaluator.ui.IconLoader;
import mods.weapon_evaluator.ui.PlannerWindow;
import mods.weapon_evaluator.ui.TrainingWindow;
import openfl.Vector;
import openfl.display.DisplayObject;
import openfl.display.DisplayObjectContainer;
import openfl.display.Graphics;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.events.MouseEvent;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;
import town.InventoryTownSubState;
import town.ShopTownSubState;
import town.SkillsTownSubState;
import town.TrainTownSubState;
import uI.inventory.UIInventoryItem;
import uI.inventory.UIWeaponTooltip;
import uI.modifiers.UIModifier;
import uI.shop.UIShopOffer;
import uI.shop.UIShopWeaponOffer;

class EquippedWeapon {
	public var slot:Int;
	public var name:String;
	public var id:Int;
	public var power:Int;
	public var eval:EvalResult;
	public var modSignature:String;
	public var legendaryConstant:String;
	public var legendaryName:String;

	public function new(slot:Int, name:String, id:Int, power:Int, eval:EvalResult, modSignature:String, legendaryConstant:String,
			legendaryName:String) {
		this.slot = slot;
		this.name = name;
		this.id = id;
		this.power = power;
		this.eval = eval;
		this.modSignature = modSignature;
		this.legendaryConstant = legendaryConstant;
		this.legendaryName = legendaryName;
	}
}

class Main extends Mod {
	static inline final SCAN_UI_INTERVAL = 5;
	static inline final SCAN_IDLE_INTERVAL = 12;
	static inline final SCAN_DUNGEON_INTERVAL = 10;
	static inline final MARKS_INTERVAL = 10;
	static inline final EQUIPPED_CACHE_FRAMES = 45;
	static inline final BEST_CACHE_FRAMES = 90;
	static inline final MAX_SCAN_DEPTH = 22;
	static inline final KEY_F6 = 117;
	static inline final KEY_F7 = 118;
	static inline final KEY_F9 = 120;

	var ctx:Context;
	var db:RatingsDb;
	var evaluator:Evaluator;
	var shopCalendar:ShopCalendar;
	var calendarWin:CalendarWindow;
	var buildsWin:BuildsWindow;
	var plannerWin:PlannerWindow;
	var trainingWin:TrainingWindow;
	var invBuildsBtn:Sprite;
	var invBuildsLabel:TextField;
	var trainStatsBtn:Sprite;
	var trainStatsLabel:TextField;
	var menuBtn:MenuButton;

	var marksLayer:Sprite;
	var marksDirty:Bool = false;
	var panels:Array<EvalPanel> = [];
	var frameCount:Int = 0;

	var shopState:State = null;
	var inventoryState:State = null;
	var trainingState:State = null;

	// Pending one-click stat build application (free spend or 20-Gem Retrain -> auto-apply)
	var pendingStatApply:{
		avatarId:Int,
		heroName:String,
		profileLabel:String,
		target:Array<Int>,
		phase:String, // "buying_retrain" | "zeroing" | "applying"
		zeroFallbackTried:Bool,
		startedAt:Float
	} = null;
	var trainToast:Sprite = null;
	var trainToastUntil:Float = 0.0;

	// Persistent per-hero Auto-Train on level up (works in dungeons & town)
	var autoTrainByHero:Map<String, String> = new Map();
	var autoTrainCount:Int = 0;
	var liveDungeonHero:Hero = null;
	var autoTickAt:Float = 0.0;
	var autoWaitUntil:Float = 0.0;
	var autoLastKey:String = "";
	var autoRetryAt:Float = 0.0;
	var autoLastHeroId:Int = 0;
	var autoLastLevel:Int = -1;
	var autoRefreshAt:Float = 0.0;
	var autoPendingHeroId:Int = 0;
	var autoPendingWanted:String = "";
	var autoPendingMsg:String = "";
	var autoPendingSince:Float = 0.0;

	// Settings
	var profileChoice:Choice;
	var compareFlag:Flag;
	var marksFlag:Flag;
	var breakdownFlag:Flag;
	var bisFlag:Flag;
	var debugFlag:Flag;
	var langChoice:Choice;
	var toggleKey:KeyAction;
	var langKey:KeyAction;
	var profileKey:KeyAction;

	var activeProfile:String = Evaluator.PROFILE_ULT_DPS;
	var showCompare:Bool = true;
	var showMarks:Bool = true;
	var showBreakdown:Bool = true;
	var showBis:Bool = true;
	var debugIds:Bool = false;
	var notableTodayCount:Int = 0;

	// Weapon lookup tables built once on ready()
	var weaponIdByLook:Map<String, Int> = null;
	var lookNames:Array<String> = [];
	var labelCache:Map<String, Int> = new Map();
	var familyByWeaponId:Map<Int, String> = new Map();
	var masterTypeByWeaponId:Map<Int, String> = new Map();
	var heroNameByAvatarId:Map<Int, String> = new Map();

	// Caches
	var equippedCache:Map<Int, Array<EquippedWeapon>> = new Map();
	var equippedCacheFrame:Map<Int, Int> = new Map();
	var bestByFamily:Map<String, ItemInfo> = new Map();
	var bestCacheFrame:Int = -1;
	var loggedDebug:Map<String, Bool> = new Map();
	var loggedErrorOnce:Map<String, Bool> = new Map();

	override public function init(context:Context):Void {
		ctx = context;
		db = new RatingsDb();
		db.loadFromResources(ctx.resources, function(msg:String) ctx.log(msg));
		evaluator = new Evaluator(db);
		shopCalendar = new ShopCalendar();

		setupSettings();
		loadAutoTrainPrefs();

		marksLayer = new Sprite();
		marksLayer.mouseEnabled = false;
		marksLayer.mouseChildren = false;
		ctx.overlay.addChild(marksLayer);

		calendarWin = new CalendarWindow(function() updateFloatingButtons(), function() refreshCalendarWindow(), function() cycleActiveProfile(),
			function() cycleCalendarWeapon(), function() openBuildsWindow());
		ctx.overlay.addChild(calendarWin);

		buildsWin = new BuildsWindow(function() updateFloatingButtons(), function() cycleBuildsHero(), function() cycleActiveProfile(),
			function() openPlannerWindow(buildsWin.selectedHero));
		ctx.overlay.addChild(buildsWin);

		plannerWin = new PlannerWindow(function() updateFloatingButtons(), function() openBuildsWindow(plannerWin.selectedHero),
			function() cyclePlannerHero(), function() cycleActiveProfile(), function() refreshPlannerWindow());
		ctx.overlay.addChild(plannerWin);

		trainingWin = new TrainingWindow(function() updateFloatingButtons(), function() cycleTrainingHero(), function() cycleActiveProfile(),
			function() refreshTrainingWindow(), function(hero:String, prof:String, target:Array<Int>, needsRetrain:Bool) {
				startApplyStatBuild(hero, prof, target, needsRetrain);
			}, function(hero:String, prof:String) {
				setAutoTrainProfile(hero, prof);
			});
		ctx.overlay.addChild(trainingWin);

		trainToast = new Sprite();
		trainToast.visible = false;
		ctx.overlay.addChild(trainToast);

		invBuildsBtn = createInvBuildsButton();
		invBuildsBtn.visible = false;
		ctx.overlay.addChild(invBuildsBtn);

		trainStatsBtn = createTrainStatsButton();
		trainStatsBtn.visible = false;
		ctx.overlay.addChild(trainStatsBtn);

		menuBtn = ctx.menuButton(function(s:Sprite) drawCalendarButtonIcon(s, notableTodayCount > 0), [MenuButton.TOWN]);
		menuBtn.onPress(function() toggleCalendarWindow());

		ctx.onKeyDown(function(code:UInt):Bool {
			if (code == 27) {
				if (trainingWin != null && trainingWin.visible) {
					if (trainingWin.confirmOpen) {
						trainingWin.closeConfirm();
						return true;
					}
					trainingWin.visible = false;
					updateFloatingButtons();
					return true;
				}
				if (plannerWin != null && plannerWin.visible) {
					plannerWin.visible = false;
					updateFloatingButtons();
					return true;
				}
				if (buildsWin != null && buildsWin.visible) {
					buildsWin.visible = false;
					updateFloatingButtons();
					return true;
				}
				if (calendarWin != null && calendarWin.visible) {
					calendarWin.visible = false;
					updateFloatingButtons();
					return true;
				}
			}
			return false;
		});

		ctx.onTownEnter(function() {
			liveDungeonHero = null;
			refreshTodayAlert();
		});
		ctx.onTownExit(function() {
			if (pendingStatApply != null && pendingStatApply.phase == "buying_retrain")
				pendingStatApply = null;
			hideTrainToast();
			if (trainingWin != null)
				trainingWin.visible = false;
			if (plannerWin != null)
				plannerWin.visible = false;
			if (buildsWin != null)
				buildsWin.visible = false;
			if (calendarWin != null)
				calendarWin.visible = false;
			if (invBuildsBtn != null)
				invBuildsBtn.visible = false;
			if (trainStatsBtn != null)
				trainStatsBtn.visible = false;
		});
		ctx.onHeroSpawned(function(h:Hero) {
			if (h != null && h.local)
				liveDungeonHero = h;
		});
		ctx.onHeroDespawned(function(h:Hero) {
			if (h == liveDungeonHero)
				liveDungeonHero = null;
		});
		ctx.onFloorExit(function(_) {
			liveDungeonHero = null;
		});

		ctx.core.onStateEnter(function(_:StateMachine, state:State) {
			if (Std.isOfType(state, ShopTownSubState))
				shopState = state;
			if (Std.isOfType(state, InventoryTownSubState)) {
				inventoryState = state;
				updateFloatingButtons();
			}
			if (Std.isOfType(state, SkillsTownSubState) || Std.isOfType(state, TrainTownSubState)) {
				trainingState = state;
				updateFloatingButtons();
			}
		});
		ctx.core.onStateExit(function(_:StateMachine, state:State) {
			if (state == shopState) {
				shopState = null;
				clearMarksIfNeeded();
			}
			if (state == inventoryState) {
				inventoryState = null;
				if (plannerWin != null)
					plannerWin.visible = false;
				if (buildsWin != null)
					buildsWin.visible = false;
				if (invBuildsBtn != null)
					invBuildsBtn.visible = false;
				clearMarksIfNeeded();
			}
			if (state == trainingState) {
				trainingState = null;
				if (pendingStatApply != null && pendingStatApply.phase == "buying_retrain") {
					pendingStatApply = null;
					hideTrainToast();
				}
				if (trainingWin != null)
					trainingWin.visible = false;
				if (trainStatsBtn != null)
					trainStatsBtn.visible = false;
			}
		});

		ctx.overlay.addEventListener(Event.ENTER_FRAME, onEnterFrame);
		ctx.log("initialized (" + db.loadedCount + " weapons rated)");
	}

	override public function ready(context:Context):Void {
		IconLoader.initFromGameMaster(ctx.core.facade);
		buildWeaponIndex();
		shopCalendar.buildFromGameMaster(ctx.core.facade, familyByWeaponId, function(msg:String) ctx.log(msg));
		refreshTodayAlert();
	}

	override public function dispose():Void {
		if (ctx != null && ctx.overlay != null)
			ctx.overlay.removeEventListener(Event.ENTER_FRAME, onEnterFrame);
	}

	function setupSettings():Void {
		profileChoice = ctx.settings.choice("profile", "Evaluation profile", "Scoring focus: Ultimate DPS, Ultimate Tank/CC, or Leveling/Story.", [
			{value: Evaluator.PROFILE_ULT_DPS, label: "Ultimate DPS"},
			{value: Evaluator.PROFILE_ULT_TANK, label: "Ultimate Tank / CC"},
			{value: Evaluator.PROFILE_LEVELING, label: "Leveling / Historia"}
		], Evaluator.PROFILE_ULT_DPS);
		compareFlag = ctx.settings.flag("compare", "Show comparison", "Compare hovered weapons with equipped gear.", true);
		marksFlag = ctx.settings.flag("marks", "Show slot marks", "Draw upgrade arrows, best-in-line crowns, and sell coins.", true);
		bisFlag = ctx.settings.flag("show_bis", "Show BiS target", "Show the #1 recommended combo to look for when off-BiS.", true);
		breakdownFlag = ctx.settings.flag("breakdown", "Show score breakdown", "Show Roll / Base / Legendary point breakdown.", true);
		langChoice = ctx.settings.choice("language", "Panel language", "Language of the Build & Gear Advisor panels.",
			[{value: "es", label: "Espa\u00f1ol"}, {value: "en", label: "English"}], "es");
		debugFlag = ctx.settings.flag("debug_ids", "Debug IDs in log",
			"Log weapon IDs and legendary constants to console when hovering items.", false);

		toggleKey = ctx.keys.action("toggle_compare", "Toggle comparison & marks", "Show or hide comparisons and slot marks.", KEY_F6);
		langKey = ctx.keys.action("toggle_language", "Switch panel language", "Switch between Spanish and English.", KEY_F7);
		profileKey = ctx.keys.action("cycle_profile", "Cycle evaluation profile", "Switch between Ultimate DPS, Ultimate Tank, and Leveling.", KEY_F9);

		activeProfile = profileChoice.value;
		showCompare = compareFlag.value;
		showMarks = marksFlag.value;
		showBis = bisFlag.value;
		showBreakdown = breakdownFlag.value;
		debugIds = debugFlag.value;
		LocaleText.spanish = langChoice.value == "es";

		profileChoice.onChange(function(v:String) {
			activeProfile = v;
			equippedCacheFrame = new Map();
			bestCacheFrame = -1;
			refreshTodayAlert();
			if (calendarWin != null && calendarWin.visible)
				refreshCalendarWindow();
			if (buildsWin != null && buildsWin.visible)
				refreshBuildsWindow();
			if (plannerWin != null && plannerWin.visible)
				refreshPlannerWindow();
			if (trainingWin != null && trainingWin.visible)
				refreshTrainingWindow();
		});
		compareFlag.onChange(function(v:Bool) showCompare = v);
		marksFlag.onChange(function(v:Bool) {
			showMarks = v;
			if (!v)
				clearMarksIfNeeded();
		});
		bisFlag.onChange(function(v:Bool) showBis = v);
		breakdownFlag.onChange(function(v:Bool) showBreakdown = v);
		debugFlag.onChange(function(v:Bool) debugIds = v);
		langChoice.onChange(function(v:String) {
			LocaleText.spanish = v == "es";
			updateFloatingButtons();
			if (calendarWin != null && calendarWin.visible)
				refreshCalendarWindow();
			if (buildsWin != null && buildsWin.visible)
				refreshBuildsWindow();
			if (plannerWin != null && plannerWin.visible)
				refreshPlannerWindow();
			if (trainingWin != null && trainingWin.visible)
				refreshTrainingWindow();
		});

		toggleKey.onPress(function() {
			var next = !(showCompare && showMarks);
			compareFlag.value = next;
			marksFlag.value = next;
		});
		langKey.onPress(function() {
			langChoice.value = LocaleText.spanish ? "en" : "es";
		});
		profileKey.onPress(function() {
			cycleActiveProfile();
		});
	}

	function cycleActiveProfile():Void {
		profileChoice.value = switch (activeProfile) {
			case Evaluator.PROFILE_ULT_DPS: Evaluator.PROFILE_ULT_TANK;
			case Evaluator.PROFILE_ULT_TANK: Evaluator.PROFILE_LEVELING;
			default: Evaluator.PROFILE_ULT_DPS;
		};
	}

	function refreshTodayAlert():Void {
		if (shopCalendar == null || weaponIdByLook == null)
			return;
		var heroInfo = activeHeroAllowedWeapons();
		var eqMaps = buildEquippedScoreMaps(heroInfo.avatarId);
		var prev = notableTodayCount;
		notableTodayCount = shopCalendar.countNotableToday(evaluator, activeProfile, heroInfo.allowed, eqMaps.scores);
		if (menuBtn != null && (prev > 0) != (notableTodayCount > 0)) {
			var hasAlert = notableTodayCount > 0;
			menuBtn.icon = function(s:Sprite) drawCalendarButtonIcon(s, hasAlert);
		}
	}

	function toggleCalendarWindow():Void {
		if (calendarWin == null)
			return;
		if (buildsWin != null)
			buildsWin.visible = false;
		if (plannerWin != null)
			plannerWin.visible = false;
		if (trainingWin != null)
			trainingWin.visible = false;
		calendarWin.visible = !calendarWin.visible;
		if (calendarWin.visible) {
			refreshTodayAlert();
			refreshCalendarWindow();
		}
		updateFloatingButtons();
	}

	function createInvBuildsButton():Sprite {
		var btn = new Sprite();
		btn.buttonMode = true;
		btn.mouseChildren = false;
		btn.graphics.lineStyle(1.5, 0x4FC3F7, 0.9);
		btn.graphics.beginFill(0x141B29, 0.95);
		btn.graphics.drawRoundRect(0, 0, 180, 26, 6, 6);
		btn.graphics.endFill();

		invBuildsLabel = new TextField();
		invBuildsLabel.selectable = false;
		invBuildsLabel.mouseEnabled = false;
		invBuildsLabel.autoSize = TextFieldAutoSize.LEFT;
		invBuildsLabel.defaultTextFormat = new TextFormat("_sans", 11, 0x4FC3F7, true);
		invBuildsLabel.text = LocaleText.t("Builds Guide", "Ver Builds");
		invBuildsLabel.x = Math.round((180 - invBuildsLabel.width) / 2);
		invBuildsLabel.y = Math.round((26 - invBuildsLabel.height) / 2);
		btn.addChild(invBuildsLabel);

		btn.addEventListener(MouseEvent.CLICK, function(_:MouseEvent) {
			openBuildsWindow();
		});
		return btn;
	}

	function createTrainStatsButton():Sprite {
		var btn = new Sprite();
		btn.buttonMode = true;
		btn.mouseChildren = false;
		btn.graphics.lineStyle(1.5, 0xFFB74D, 0.92);
		btn.graphics.beginFill(0x1E1A12, 0.95);
		btn.graphics.drawRoundRect(0, 0, 210, 28, 6, 6);
		btn.graphics.endFill();

		trainStatsLabel = new TextField();
		trainStatsLabel.selectable = false;
		trainStatsLabel.mouseEnabled = false;
		trainStatsLabel.autoSize = TextFieldAutoSize.LEFT;
		trainStatsLabel.defaultTextFormat = new TextFormat("_sans", 12, 0xFFB74D, true);
		trainStatsLabel.text = LocaleText.t("Stats Guide", "Guia de Stats");
		trainStatsLabel.x = Math.round((210 - trainStatsLabel.width) / 2);
		trainStatsLabel.y = Math.round((28 - trainStatsLabel.height) / 2);
		btn.addChild(trainStatsLabel);

		btn.addEventListener(MouseEvent.CLICK, function(_:MouseEvent) {
			openTrainingWindow();
		});
		return btn;
	}

	function updateFloatingButtons():Void {
		var anyModal = (buildsWin != null && buildsWin.visible) || (calendarWin != null && calendarWin.visible)
			|| (plannerWin != null && plannerWin.visible) || (trainingWin != null && trainingWin.visible);
		var blocked = anyModal || isPopupOpen();
		var vw = ctx.viewWidth > 0 ? ctx.viewWidth : 1920.0;
		var vh = ctx.viewHeight > 0 ? ctx.viewHeight : 1080.0;

		if (invBuildsBtn != null) {
			var showInv = inventoryState != null && !blocked;
			invBuildsBtn.visible = showInv;
			if (showInv) {
				var heroInfo = activeHeroAllowedWeapons();
				var lbl = "Builds: " + (heroInfo.name != "All" ? heroInfo.name : "Meta");
				if (invBuildsLabel != null && invBuildsLabel.text != lbl) {
					invBuildsLabel.text = lbl;
					invBuildsLabel.x = Math.round((180 - invBuildsLabel.width) / 2);
				}
				invBuildsBtn.x = Math.round((vw - 180) / 2);
				invBuildsBtn.y = Math.round(vh - 36);
			}
		}

		if (trainStatsBtn != null) {
			var showTrain = trainingState != null && !blocked;
			trainStatsBtn.visible = showTrain;
			if (showTrain) {
				var trHero = getTrainingSelectedHeroName();
				var lbl = LocaleText.t("Stats: ", "Guia Stats: ") + (trHero != "" ? trHero : "Meta");
				if (trainStatsLabel != null && trainStatsLabel.text != lbl) {
					trainStatsLabel.text = lbl;
					trainStatsLabel.x = Math.round((210 - trainStatsLabel.width) / 2);
				}
				// Place cleanly above the left hero portrait card (below the TRAINING banner)
				trainStatsBtn.x = Math.round(vw * 0.165);
				trainStatsBtn.y = 96;
			}
		}
	}

	function getTrainingUI():Dynamic {
		if (trainingState == null)
			return null;
		return Reflect.field(trainingState, "mUIHeroTraining");
	}

	function getTrainingSelectedAvatar():AvatarInfo {
		var t = getTrainingUI();
		if (t != null) {
			var info:Dynamic = Reflect.field(t, "mHeroInfo");
			var fake:Dynamic = Reflect.field(t, "mFakeHeroInfo");
			if (info != null && info != fake && Std.isOfType(info, AvatarInfo))
				return cast info;
		}
		var facade = ctx.core.facade;
		if (facade != null && facade.dbAccountInfo != null)
			return facade.dbAccountInfo.activeAvatarInfo;
		return null;
	}

	function getTrainingSelectedHeroName():String {
		var av = getTrainingSelectedAvatar();
		var facade = ctx.core.facade;
		if (av != null && facade != null && facade.gameMaster != null) {
			var gmH:GMHero = Dictionaries.get(facade.gameMaster.heroById, av.avatarType);
			if (gmH != null && gmH.Name != null)
				return gmH.Name;
		}
		var heroInfo = activeHeroAllowedWeapons();
		return heroInfo.name != "All" ? heroInfo.name : "";
	}

	function openTrainingWindow(preferredHero:String = ""):Void {
		if (trainingWin == null)
			return;
		if (calendarWin != null)
			calendarWin.visible = false;
		if (buildsWin != null)
			buildsWin.visible = false;
		if (plannerWin != null)
			plannerWin.visible = false;
		// Flush any hand-clicked Training stat points before reading live stats
		var t = getTrainingUI();
		if (t != null) {
			try {
				if (Reflect.field(t, "mPendingDBWrite") == true)
					Reflect.callMethod(t, Reflect.field(t, "writeStatsToDatabase"), []);
			} catch (e:Dynamic) {
				logOnce("train_flush", "cannot flush pending training stats: " + e);
			}
		}
		if (preferredHero != "") {
			trainingWin.selectedHero = preferredHero;
		} else {
			var trHero = getTrainingSelectedHeroName();
			if (trHero != "")
				trainingWin.selectedHero = trHero;
			else if (trainingWin.selectedHero == "" && db.heroNames.length > 0)
				trainingWin.selectedHero = db.heroNames[0];
		}
		trainingWin.milestoneIdx = 0;
		trainingWin.visible = true;
		updateFloatingButtons();
		refreshTrainingWindow();
	}

	function cycleTrainingHero():Void {
		if (trainingWin == null || db.heroNames.length == 0)
			return;
		var idx = -1;
		for (i in 0...db.heroNames.length) {
			if (RatingsDb.normalizeKey(db.heroNames[i]) == RatingsDb.normalizeKey(trainingWin.selectedHero)) {
				idx = i;
				break;
			}
		}
		trainingWin.selectedHero = db.heroNames[(idx + 1) % db.heroNames.length];
		trainingWin.milestoneIdx = 0;
		refreshTrainingWindow();
	}

	function refreshTrainingWindow():Void {
		if (trainingWin == null)
			return;
		var hero = trainingWin.selectedHero != "" ? trainingWin.selectedHero : (db.heroNames.length > 0 ? db.heroNames[0] : "Pyromancer");
		var guide = db.getStatGuide(hero);
		var live = readHeroLiveStats(hero);
		var selName = getTrainingSelectedHeroName();
		var isSel = trainingState != null && selName != "" && RatingsDb.normalizeKey(selName) == RatingsDb.normalizeKey(hero);
		var gems:Int = (ctx.state != null && ctx.state.account != null) ? cast ctx.state.account.gems : 0;
		var busyMsg = pendingStatApply != null ? LocaleText.t("Applying build to " + pendingStatApply.heroName + "...",
			"Aplicando build a " + pendingStatApply.heroName + "...") : "";
		var autoProf = getAutoTrainProfile(hero);
		trainingWin.refresh(ctx, hero, activeProfile, guide, live.level, live.ascension, live.stats, live.earned, isSel, gems, busyMsg, autoProf);
		fitAndCenterWindow(trainingWin, TrainingWindow.WIN_W, TrainingWindow.WIN_H);
	}

	function loadAutoTrainPrefs():Void {
		autoTrainByHero = new Map();
		autoTrainCount = 0;
		var raw:Dynamic = ctx.load("auto_train");
		if (raw == null)
			return;
		var heroesObj:Dynamic = Reflect.field(raw, "heroes");
		if (heroesObj == null)
			return;
		for (k in Reflect.fields(heroesObj)) {
			var v:Dynamic = Reflect.field(heroesObj, k);
			if (v == null)
				continue;
			var prof = Std.string(v);
			if (prof == Evaluator.PROFILE_LEVELING || prof == Evaluator.PROFILE_ULT_DPS || prof == Evaluator.PROFILE_ULT_TANK) {
				var nk = RatingsDb.normalizeKey(k);
				if (nk != "") {
					autoTrainByHero.set(nk, prof);
					autoTrainCount++;
				}
			}
		}
		if (autoTrainCount > 0)
			ctx.log("loaded auto-train plans for " + autoTrainCount + " hero(es)");
	}

	function saveAutoTrainPrefs():Void {
		var heroesObj:Dynamic = {};
		for (k in autoTrainByHero.keys()) {
			var prof = autoTrainByHero.get(k);
			if (prof != null && prof != "")
				Reflect.setField(heroesObj, k, prof);
		}
		ctx.save("auto_train", {schema: 1, heroes: heroesObj});
	}

	function getAutoTrainProfile(heroName:String):String {
		var nk = RatingsDb.normalizeKey(heroName);
		return autoTrainByHero.exists(nk) ? autoTrainByHero.get(nk) : "";
	}

	function setAutoTrainProfile(heroName:String, profile:String):Void {
		var nk = RatingsDb.normalizeKey(heroName);
		if (nk == "")
			return;
		if (profile == null || profile == "") {
			autoTrainByHero.remove(nk);
		} else {
			autoTrainByHero.set(nk, profile);
		}
		autoTrainCount = 0;
		for (_ in autoTrainByHero.keys())
			autoTrainCount++;
		saveAutoTrainPrefs();
		if (profile == null || profile == "") {
			showTrainToast(LocaleText.t("Auto-Train disabled for " + heroName + ".", "Auto-Subir desactivado para " + heroName + "."), 0x90A4AE,
				3.0, false);
		} else {
			showTrainToast(LocaleText.t("Auto-Train enabled for " + heroName + " (" + LocaleText.profileName(profile) + ")!",
				"Auto-Subir activado para " + heroName + " (" + LocaleText.profileName(profile) + ")!"), 0x4DB6AC, 3.5, false);
		}
		if (trainingWin != null && trainingWin.visible)
			refreshTrainingWindow();
	}

	function tickAutoTrain():Void {
		if (autoTrainCount == 0 && autoPendingHeroId == 0)
			return;
		var now = haxe.Timer.stamp();
		if (now < autoTickAt)
			return;
		autoTickAt = now + 0.5;

		// Confirm any in-flight auto-train RPC first
		if (autoPendingHeroId > 0) {
			var pav = findAvatarById(autoPendingHeroId);
			if (pav != null) {
				var curStr = Std.int(pav.statUpgrade1) + "," + Std.int(pav.statUpgrade2) + "," + Std.int(pav.statUpgrade3) + ","
					+ Std.int(pav.statUpgrade4);
				if (curStr == autoPendingWanted) {
					ctx.log("auto-train confirmed: " + autoPendingMsg);
					showTrainToast(autoPendingMsg, 0x69F0AE, 4.5, false);
					autoPendingHeroId = 0;
					autoPendingWanted = "";
					autoPendingMsg = "";
					return;
				}
			}
			if (now - autoPendingSince > 45.0) {
				ctx.log("auto-train confirmation timed out");
				autoPendingHeroId = 0;
				autoPendingWanted = "";
				autoPendingMsg = "";
			}
			return;
		}

		// Never auto-spend while the Training screen is open or a manual apply/retrain is running
		if (trainingState != null || pendingStatApply != null || now < autoWaitUntil)
			return;

		var facade = ctx.core.facade;
		if (facade == null || facade.dbAccountInfo == null || facade.dbAccountInfo.inventoryInfo == null)
			return;

		// If the local hero just leveled up inside a dungeon, ask the server once for updated skillPointsEarned
		var activeAv = facade.dbAccountInfo.activeAvatarInfo;
		if (activeAv != null && liveDungeonHero != null && liveDungeonHero.local && liveDungeonHero.classId == activeAv.avatarType) {
			var liveLv:Int = cast liveDungeonHero.level;
			var avId:Int = cast activeAv.id;
			var cloutLv:Int = cast activeAv.cloutLevel;
			if (liveLv > cloutLv && now >= autoRefreshAt && (avId != autoLastHeroId || liveLv > autoLastLevel || liveLv > cloutLv)) {
				autoRefreshAt = now + 10.0;
				try {
					facade.dbAccountInfo.getUsersFullAccountInfo();
				} catch (e:Dynamic) {
					logOnce("auto_train_refresh", "cannot refresh account after dungeon level-up: " + e);
				}
			}
			autoLastHeroId = avId;
			autoLastLevel = liveLv;
		}

		try {
			var it:Dynamic = facade.dbAccountInfo.inventoryInfo.avatars.iterator();
			while (it.hasNext()) {
				var av:AvatarInfo = it.next();
				if (av == null)
					continue;
				var gmH:GMHero = Dictionaries.get(facade.gameMaster.heroById, av.avatarType);
				if (gmH == null || gmH.Name == null)
					continue;
				var heroName = gmH.Name;
				var prof = getAutoTrainProfile(heroName);
				if (prof == "")
					continue;
				var cur = [
					Std.int(av.statUpgrade1),
					Std.int(av.statUpgrade2),
					Std.int(av.statUpgrade3),
					Std.int(av.statUpgrade4)
				];
				var earned = Std.int(av.skillPointsEarned);
				var spent = cur[0] + cur[1] + cur[2] + cur[3];
				if (earned <= spent)
					continue;
				var guide = db.getStatGuide(heroName);
				if (guide == null)
					continue;
				var plan = guide.getProfile(prof);
				if (plan == null)
					continue;
				var wanted = plan.allocateIncremental(cur, earned);
				if (wanted[0] == cur[0] && wanted[1] == cur[1] && wanted[2] == cur[2] && wanted[3] == cur[3])
					continue;

				var key = Std.string(av.id) + ":" + wanted.join(",");
				if (key == autoLastKey && now < autoRetryAt)
					continue;
				autoLastKey = key;
				autoRetryAt = now + 30.0;
				autoWaitUntil = now + 3.0;

				var parts:Array<String> = [];
				for (i in 0...4) {
					var added = wanted[i] - cur[i];
					if (added > 0 && i < guide.stats.length) {
						var sName = LocaleText.spanish ? guide.stats[i].nameEs : guide.stats[i].nameEn;
						parts.push("+" + added + " " + sName + " (" + wanted[i] + "/75)");
					}
				}
				var msg = "Auto-Stats " + heroName + " (" + LocaleText.profileName(prof) + "): " + parts.join(", ");
				autoPendingHeroId = cast av.id;
				autoPendingWanted = wanted.join(",");
				autoPendingMsg = msg;
				autoPendingSince = now;
				ctx.log("auto-train sending for " + heroName + ": " + cur.join(",") + " -> " + autoPendingWanted);
				av.RPC_updateAvatarSlots(cast wanted[0], cast wanted[1], cast wanted[2], cast wanted[3], null, function(err:Dynamic) {
					ctx.log("auto-train refused by server: " + Std.string(err));
					autoPendingHeroId = 0;
					autoPendingWanted = "";
					autoPendingMsg = "";
				});
				return;
			}
		} catch (e:Dynamic) {
			logOnce("auto_train_tick", "auto-train tick error: " + e);
		}
	}

	function readHeroLiveStats(heroName:String):{level:Int, ascension:Int, earned:Int, stats:Array<Int>, avatar:AvatarInfo} {
		var facade = ctx.core.facade;
		if (facade == null || facade.dbAccountInfo == null || facade.dbAccountInfo.inventoryInfo == null)
			return {level: 0, ascension: 0, earned: 0, stats: null, avatar: null};
		var target = RatingsDb.normalizeKey(heroName);
		try {
			var it:Dynamic = facade.dbAccountInfo.inventoryInfo.avatars.iterator();
			while (it.hasNext()) {
				var av:AvatarInfo = it.next();
				if (av == null)
					continue;
				var gmH:GMHero = Dictionaries.get(facade.gameMaster.heroById, av.avatarType);
				if (gmH == null || gmH.Name == null)
					continue;
				if (RatingsDb.normalizeKey(gmH.Name) != target)
					continue;
				var lv:Int = cast av.cloutLevel;
				var asc:Int = cast av.mAscensionLevel;
				var earned:Int = Std.int(av.skillPointsEarned);
				if (earned <= 0 && lv > 0)
					earned = Std.int(Math.min(300, lv * 2));
				var arr:Array<Int> = [
					Std.int(av.statUpgrade1),
					Std.int(av.statUpgrade2),
					Std.int(av.statUpgrade3),
					Std.int(av.statUpgrade4)
				];
				return {level: lv, ascension: asc, earned: earned, stats: arr, avatar: av};
			}
		} catch (e:Dynamic) {
			logOnce("live_stats_read", "cannot read live hero stats: " + e);
		}
		return {level: 0, ascension: 0, earned: 0, stats: null, avatar: null};
	}

	function findAvatarById(avatarId:Int):AvatarInfo {
		var facade = ctx.core.facade;
		if (facade == null || facade.dbAccountInfo == null || facade.dbAccountInfo.inventoryInfo == null)
			return null;
		try {
			return facade.dbAccountInfo.inventoryInfo.getAvatarInfoForAvatarInstanceId(cast avatarId);
		} catch (e:Dynamic) {
			logOnce("find_avatar", "cannot find avatar by id: " + e);
		}
		return null;
	}

	function startApplyStatBuild(heroName:String, profile:String, target:Array<Int>, needsRetrain:Bool):Void {
		if (pendingStatApply != null || trainingState == null || target == null || target.length != 4)
			return;
		var live = readHeroLiveStats(heroName);
		var av = live.avatar;
		if (av == null)
			return;
		var selAv = getTrainingSelectedAvatar();
		if (selAv == null || (cast selAv.id : Int) != (cast av.id : Int)) {
			showTrainToast(LocaleText.t("Select " + heroName + " in Training first.", "Selecciona a " + heroName + " en Training primero."),
				0xEF5350, 4.0, false);
			return;
		}
		var sum = 0;
		for (v in target) {
			if (v < 0 || v > 75)
				return;
			sum += v;
		}
		if (sum > live.earned) {
			showTrainToast(LocaleText.t("Target exceeds available training points.", "La build supera tus puntos de entrenamiento disponibles."),
				0xEF5350, 4.0, false);
			return;
		}

		var profLbl = LocaleText.profileName(profile);
		var now = haxe.Timer.stamp();

		if (!needsRetrain) {
			for (i in 0...4) {
				if (live.stats != null && target[i] < live.stats[i]) {
					showTrainToast(LocaleText.t("Retrain is required to lower stats.", "Se necesita Retrain para bajar stats."), 0xFFB74D, 4.0, false);
					return;
				}
			}
			pendingStatApply = {
				avatarId: cast av.id,
				heroName: heroName,
				profileLabel: profLbl,
				target: target.copy(),
				phase: "applying",
				zeroFallbackTried: false,
				startedAt: now
			};
			showTrainToast(LocaleText.t("Applying " + heroName + " (" + profLbl + "): " + target.join(" / ") + "...",
				"Aplicando " + heroName + " (" + profLbl + "): " + target.join(" / ") + "..."), 0x4FC3F7, 15.0, false);
			if (trainingWin != null && trainingWin.visible)
				refreshTrainingWindow();
			sendApplyAvatarSlots(av, target, false);
			return;
		}

		// Direct 1-click Retrain flow: buy official Respec offer (51303, 20 Gems) -> immediately apply target stats
		var gems:Int = (ctx.state != null && ctx.state.account != null) ? cast ctx.state.account.gems : 0;
		if (gems < 20) {
			showTrainToast(LocaleText.t("Not enough Gems (20 required).", "Gemas insuficientes (se necesitan 20)."), 0xEF5350, 4.0, false);
			return;
		}

		var facade = ctx.core.facade;
		if (facade == null)
			return;

		var t = getTrainingUI();
		if (t != null) {
			try
				Reflect.setField(t, "mPendingDBWrite", false)
			catch (e:Dynamic)
				logOnce("train_clear_dirty", "cannot clear pending DB write flag: " + e);
		}

		pendingStatApply = {
			avatarId: cast av.id,
			heroName: heroName,
			profileLabel: profLbl,
			target: target.copy(),
			phase: "buying_retrain",
			zeroFallbackTried: false,
			startedAt: now
		};

		showTrainToast(LocaleText.t("Retraining " + heroName + " (20 Gems)...", "Reentrenando " + heroName + " (20 Gemas)..."), 0xFFB74D, 25.0,
			false);
		if (trainingWin != null && trainingWin.visible)
			refreshTrainingWindow();

		var targetCopy = target.copy();
		var avId:Int = cast av.id;
		ctx.log("retrain: purchasing respec offer 51303 for " + heroName);
		try {
			account.StoreServices.purchaseOffer(facade, 51303, function(_:Dynamic) {
				ctx.log("retrain: offer 51303 confirmed by server; applying target stats " + targetCopy.join(","));
				var freshAv = findAvatarById(avId);
				if (freshAv == null || pendingStatApply == null) {
					pendingStatApply = null;
					return;
				}
				pendingStatApply.phase = "applying";
				pendingStatApply.startedAt = haxe.Timer.stamp();
				showTrainToast(LocaleText.t("Retrain paid! Applying " + targetCopy.join(" / ") + "...",
					"Retrain pagado! Aplicando " + targetCopy.join(" / ") + "..."), 0x4FC3F7, 20.0, false);
				sendApplyAvatarSlots(freshAv, targetCopy, true);
			}, function(err:Dynamic) {
				ctx.log("retrain: purchaseOffer 51303 failed: " + Std.string(err));
				pendingStatApply = null;
				showTrainToast(LocaleText.t("Retrain failed (no Gems charged).", "No se pudo completar el Retrain."), 0xEF5350, 5.0, false);
				if (trainingWin != null && trainingWin.visible)
					refreshTrainingWindow();
			}, 0, {});
		} catch (e:Dynamic) {
			ctx.log("retrain: purchaseOffer exception: " + e);
			pendingStatApply = null;
			showTrainToast(LocaleText.t("Could not send Retrain request.", "No se pudo enviar la solicitud de Retrain."), 0xEF5350, 5.0, false);
			if (trainingWin != null && trainingWin.visible)
				refreshTrainingWindow();
		}
	}

	function sendApplyAvatarSlots(av:AvatarInfo, target:Array<Int>, allowZeroFallback:Bool):Void {
		ctx.log("applying stat build for avatar " + av.id + ": " + target.join(","));
		try {
			av.RPC_updateAvatarSlots(cast target[0], cast target[1], cast target[2], cast target[3], null, function(err:Dynamic) {
				ctx.log("RPC_updateAvatarSlots refused: " + Std.string(err));
				// If direct apply after retrain was refused, reset to 0/0/0/0 first then apply target
				if (allowZeroFallback && pendingStatApply != null && !pendingStatApply.zeroFallbackTried) {
					pendingStatApply.zeroFallbackTried = true;
					pendingStatApply.phase = "zeroing";
					pendingStatApply.startedAt = haxe.Timer.stamp();
					ctx.log("retrying via 0,0,0,0 reset first...");
					try {
						av.RPC_updateAvatarSlots(0, 0, 0, 0, null, function(err2:Dynamic) {
							ctx.log("0,0,0,0 reset also refused: " + Std.string(err2));
							pendingStatApply = null;
							showTrainToast(LocaleText.t("Server refused the stat build.", "El servidor rechazo la distribucion de stats."),
								0xEF5350, 5.0, false);
							if (trainingWin != null && trainingWin.visible)
								refreshTrainingWindow();
						});
					} catch (e2:Dynamic) {
						ctx.log("0,0,0,0 reset exception: " + e2);
						pendingStatApply = null;
					}
					return;
				}
				pendingStatApply = null;
				showTrainToast(LocaleText.t("Server refused the stat build.", "El servidor rechazo la distribucion de stats."), 0xEF5350, 5.0, false);
				if (trainingWin != null && trainingWin.visible)
					refreshTrainingWindow();
			});
		} catch (e:Dynamic) {
			ctx.log("RPC_updateAvatarSlots exception: " + e);
			pendingStatApply = null;
			showTrainToast(LocaleText.t("Could not send stat training request.", "No se pudo enviar la solicitud de entrenamiento."), 0xEF5350, 5.0,
				false);
			if (trainingWin != null && trainingWin.visible)
				refreshTrainingWindow();
		}
	}

	function tickPendingStatApply():Void {
		if (pendingStatApply == null && trainToastUntil == 0.0)
			return;
		var now = haxe.Timer.stamp();
		if (trainToastUntil > 0.0 && now >= trainToastUntil)
			hideTrainToast();

		if (pendingStatApply == null)
			return;
		var job = pendingStatApply;
		var av = findAvatarById(job.avatarId);
		if (av == null) {
			pendingStatApply = null;
			hideTrainToast();
			return;
		}
		var s1 = Std.int(av.statUpgrade1);
		var s2 = Std.int(av.statUpgrade2);
		var s3 = Std.int(av.statUpgrade3);
		var s4 = Std.int(av.statUpgrade4);

		if (job.phase == "buying_retrain") {
			if (now - job.startedAt >= 20.0) {
				pendingStatApply = null;
				showTrainToast(LocaleText.t("Retrain timed out. Check your stats.", "El Retrain tardo demasiado en responder."), 0xFFB74D, 5.0,
					false);
				if (trainingWin != null && trainingWin.visible)
					refreshTrainingWindow();
			}
			return;
		}

		if (job.phase == "zeroing") {
			if (s1 == 0 && s2 == 0 && s3 == 0 && s4 == 0) {
				job.phase = "applying";
				job.startedAt = now;
				sendApplyAvatarSlots(av, job.target, false);
			} else if (now - job.startedAt >= 15.0) {
				pendingStatApply = null;
				showTrainToast(LocaleText.t("Stat reset timed out.", "El reinicio de stats tardo demasiado."), 0xFFB74D, 5.0, false);
				if (trainingWin != null && trainingWin.visible)
					refreshTrainingWindow();
			}
			return;
		}

		if (job.phase == "applying") {
			if (s1 == job.target[0] && s2 == job.target[1] && s3 == job.target[2] && s4 == job.target[3]) {
				var t = getTrainingUI();
				if (t != null) {
					try {
						Reflect.setField(t, "mPendingDBWrite", false);
						Reflect.callMethod(t, Reflect.field(t, "updateUIFromDB"), []);
					} catch (e:Dynamic) {
						ctx.log("cannot refresh training UI: " + e);
					}
				}
				var doneHero = job.heroName;
				var doneProf = job.profileLabel;
				var doneTgt = job.target.join(" / ");
				pendingStatApply = null;
				showTrainToast(LocaleText.t("Build applied! " + doneHero + " (" + doneProf + "): " + doneTgt,
					"Build aplicada! " + doneHero + " (" + doneProf + "): " + doneTgt), 0x66BB6A, 5.0, false);
				if (trainingWin != null && trainingWin.visible)
					refreshTrainingWindow();
			} else if (now - job.startedAt >= 20.0) {
				pendingStatApply = null;
				showTrainToast(LocaleText.t("Training server timed out. Check your stats.",
					"El servidor tardo demasiado en confirmar. Revisa tus stats."), 0xFFB74D, 5.0, false);
				if (trainingWin != null && trainingWin.visible)
					refreshTrainingWindow();
			}
		}
	}

	function showTrainToast(msg:String, accent:Int, durationSec:Float, allowCancel:Bool):Void {
		if (trainToast == null)
			return;
		while (trainToast.numChildren > 0)
			trainToast.removeChildAt(0);
		trainToast.graphics.clear();

		var tf = new TextField();
		tf.selectable = false;
		tf.mouseEnabled = false;
		tf.autoSize = TextFieldAutoSize.LEFT;
		tf.defaultTextFormat = new TextFormat("_sans", 13, accent, true);
		tf.text = msg;
		tf.x = 14;
		tf.y = 8;

		var cancelW = allowCancel ? 86.0 : 0.0;
		var w = tf.width + 28 + (allowCancel ? cancelW + 10 : 0);
		var h = 34.0;

		trainToast.graphics.lineStyle(1.5, accent, 0.95);
		trainToast.graphics.beginFill(0x10141F, 0.96);
		trainToast.graphics.drawRoundRect(0, 0, w, h, 7, 7);
		trainToast.graphics.endFill();
		trainToast.addChild(tf);

		if (allowCancel) {
			var cBtn = new Sprite();
			cBtn.buttonMode = true;
			cBtn.mouseChildren = false;
			cBtn.x = w - cancelW - 8;
			cBtn.y = 5;
			cBtn.graphics.lineStyle(1, 0xFF8A80, 0.7);
			cBtn.graphics.beginFill(0x3A1E24, 1.0);
			cBtn.graphics.drawRoundRect(0, 0, cancelW, 24, 4, 4);
			cBtn.graphics.endFill();
			var cTf = new TextField();
			cTf.selectable = false;
			cTf.mouseEnabled = false;
			cTf.autoSize = TextFieldAutoSize.LEFT;
			cTf.defaultTextFormat = new TextFormat("_sans", 11, 0xFF8A80, true);
			cTf.text = LocaleText.t("Cancel", "Cancelar");
			cTf.x = Math.round((cancelW - cTf.width) / 2);
			cTf.y = Math.round((24 - cTf.height) / 2);
			cBtn.addChild(cTf);
			cBtn.addEventListener(MouseEvent.CLICK, function(_:MouseEvent) {
				pendingStatApply = null;
				hideTrainToast();
			});
			trainToast.addChild(cBtn);
		}

		var vw = ctx.viewWidth > 0 ? ctx.viewWidth : 1920.0;
		trainToast.x = Math.round((vw - w) / 2);
		trainToast.y = 84;
		trainToast.visible = true;
		trainToastUntil = haxe.Timer.stamp() + durationSec;
	}

	function hideTrainToast():Void {
		trainToastUntil = 0.0;
		if (trainToast != null)
			trainToast.visible = false;
	}

	function openBuildsWindow(preferredHero:String = ""):Void {
		if (buildsWin == null)
			return;
		if (calendarWin != null)
			calendarWin.visible = false;
		if (plannerWin != null)
			plannerWin.visible = false;
		if (trainingWin != null)
			trainingWin.visible = false;
		if (preferredHero != "") {
			buildsWin.selectedHero = preferredHero;
		} else {
			var heroInfo = activeHeroAllowedWeapons();
			if (heroInfo.name != "" && heroInfo.name != "All")
				buildsWin.selectedHero = heroInfo.name;
			else if (buildsWin.selectedHero == "" && db.heroNames.length > 0)
				buildsWin.selectedHero = db.heroNames[0];
		}
		buildsWin.visible = true;
		updateFloatingButtons();
		refreshBuildsWindow();
	}

	function openPlannerWindow(preferredHero:String = ""):Void {
		if (plannerWin == null)
			return;
		if (calendarWin != null)
			calendarWin.visible = false;
		if (buildsWin != null)
			buildsWin.visible = false;
		if (trainingWin != null)
			trainingWin.visible = false;
		if (preferredHero != "") {
			plannerWin.selectedHero = preferredHero;
		} else {
			var heroInfo = activeHeroAllowedWeapons();
			if (heroInfo.name != "" && heroInfo.name != "All")
				plannerWin.selectedHero = heroInfo.name;
			else if (plannerWin.selectedHero == "" && db.heroNames.length > 0)
				plannerWin.selectedHero = db.heroNames[0];
		}
		plannerWin.page = 0;
		plannerWin.visible = true;
		updateFloatingButtons();
		refreshPlannerWindow();
	}

	function cyclePlannerHero():Void {
		if (plannerWin == null || db.heroNames.length == 0)
			return;
		var idx = -1;
		for (i in 0...db.heroNames.length) {
			if (RatingsDb.normalizeKey(db.heroNames[i]) == RatingsDb.normalizeKey(plannerWin.selectedHero)) {
				idx = i;
				break;
			}
		}
		plannerWin.selectedHero = db.heroNames[(idx + 1) % db.heroNames.length];
		plannerWin.page = 0;
		refreshPlannerWindow();
	}

	function refreshPlannerWindow():Void {
		if (plannerWin == null)
			return;
		var hero = plannerWin.selectedHero != "" ? plannerWin.selectedHero : (db.heroNames.length > 0 ? db.heroNames[0] : "Pyromancer");
		var isLeveling = (activeProfile == Evaluator.PROFILE_LEVELING);
		var heroRes = allowedWeaponsForHeroName(hero);
		var owned = collectInventoryCandidates(heroRes.allowed, heroRes.avatarId, activeProfile, isLeveling);
		var shop = collectShopCandidates(heroRes.allowed, activeProfile, isLeveling);
		var plans = isLeveling ? LoadoutPlanner.planLevelingLadder(hero, owned, shop, db,
			plannerWin.invOnly) : LoadoutPlanner.planUltimate(hero, activeProfile, owned, shop, db, plannerWin.invOnly);
		plannerWin.refresh(ctx, hero, activeProfile, plans, owned.length, shop.length);
		fitAndCenterWindow(plannerWin, PlannerWindow.WIN_W, PlannerWindow.WIN_H);
	}

	function allowedWeaponsForHeroName(heroName:String):{avatarId:Int, allowed:Map<Int, Bool>} {
		var facade = ctx.core.facade;
		if (facade == null || facade.gameMaster == null || facade.gameMaster.heroById == null)
			return {avatarId: 0, allowed: null};
		var target = RatingsDb.normalizeKey(heroName);
		var allowed:Map<Int, Bool> = null;
		var matchedHeroId:Int = -1;
		try {
			var heroes:Array<Dynamic> = Dictionaries.values(facade.gameMaster.heroById);
			for (raw in heroes) {
				var h:GMHero = cast raw;
				if (h == null || h.Name == null)
					continue;
				if (RatingsDb.normalizeKey(h.Name) == target || (h.Constant != null && RatingsDb.normalizeKey(h.Constant) == target)) {
					matchedHeroId = cast h.Id;
					if (h.AllowedWeapons != null) {
						allowed = new Map();
						for (wid in masterTypeByWeaponId.keys()) {
							var mt = masterTypeByWeaponId.get(wid);
							if (mt != null && Dictionaries.get(h.AllowedWeapons, mt) == true)
								allowed.set(wid, true);
						}
					}
					break;
				}
			}
			var avatarId = 0;
			if (matchedHeroId >= 0 && facade.dbAccountInfo != null && facade.dbAccountInfo.inventoryInfo != null) {
				var it:Dynamic = facade.dbAccountInfo.inventoryInfo.avatars.iterator();
				while (it.hasNext()) {
					var av:AvatarInfo = it.next();
					if (av != null && (cast av.avatarType : Int) == matchedHeroId) {
						avatarId = cast av.id;
						break;
					}
				}
			}
			return {avatarId: avatarId, allowed: allowed};
		} catch (e:Dynamic) {
			logOnce("planner_hero_allowed", "cannot resolve allowed weapons for " + heroName + ": " + e);
			return {avatarId: 0, allowed: null};
		}
	}

	function collectInventoryCandidates(allowed:Map<Int, Bool>, heroAvatarId:Int, profile:String, isLeveling:Bool):Array<PlannerCandidate> {
		var out:Array<PlannerCandidate> = [];
		var facade = ctx.core.facade;
		if (facade == null || facade.dbAccountInfo == null || facade.dbAccountInfo.inventoryInfo == null)
			return out;
		try {
			var allItems:Array<Dynamic> = facade.dbAccountInfo.inventoryInfo.items.toArray();
			for (raw in allItems) {
				if (raw == null || !Std.isOfType(raw, ItemInfo))
					continue;
				var item:ItemInfo = cast raw;
				if (item.gmWeaponItem == null)
					continue;
				var wid:Int = cast item.gmWeaponItem.Id;
				if (allowed != null && !allowed.exists(wid))
					continue;
				var regular = extractItemMods(item);
				var leg = extractItemLegendary(item);
				var lvl:Int = cast item.requiredLevel;
				var pwr:Int = cast item.power;
				var rarStr = (item.rarity != null && item.rarity.Constant != null) ? item.rarity.Constant.toUpperCase() : "";
				var isLeg = (rarStr == "LEGENDARY") || (leg != null);
				// In Ultimate mode, focus on Legendaries (plus high-level Rares as fallback)
				if (!isLeveling && !isLeg && lvl < 70)
					continue;

				var ev = evaluator.evaluate(wid, regular, leg, profile, lvl);
				var eff = isLeveling ? LoadoutPlanner.levelingEffectiveScore(ev, db, wid, lvl, pwr, isLeg,
					true) : LoadoutPlanner.ultimateEffectiveScore(ev, lvl, pwr, isLeg, true, 0);
				var isEq = (heroAvatarId > 0 && (cast item.avatarId : Int) == heroAvatarId);
				var wName = familyByWeaponId.exists(wid) ? familyByWeaponId.get(wid) : ("Weapon #" + wid);
				out.push(new PlannerCandidate("inv:" + Std.string(item.databaseId), wid, wName, isEq ? "EQ" : "INV", "", false, lvl, pwr, 0, "BASIC",
					isLeg, rarStr, regular, leg, ev, eff));
			}
		} catch (e:Dynamic) {
			logOnce("planner_inv_scan", "cannot scan inventory for planner: " + e);
		}
		return out;
	}

	function collectShopCandidates(allowed:Map<Int, Bool>, profile:String, isLeveling:Bool):Array<PlannerCandidate> {
		var out:Array<PlannerCandidate> = [];
		if (shopCalendar == null)
			return out;
		for (o in shopCalendar.upcomingOffers) {
			if (allowed != null && !allowed.exists(o.weaponId))
				continue;
			if (!isLeveling && !o.isLegendaryRarity)
				continue;
			var ev = evaluator.evaluate(o.weaponId, o.regularMods, o.legendaryMod, profile, o.level);
			var eff = isLeveling ? LoadoutPlanner.levelingEffectiveScore(ev, db, o.weaponId, o.level, o.power, o.isLegendaryRarity,
				false) : LoadoutPlanner.ultimateEffectiveScore(ev, o.level, o.power, o.isLegendaryRarity, false, o.price);
			out.push(new PlannerCandidate("shop:" + o.offerId + ":" + o.weaponId, o.weaponId, o.weaponName, "SHOP", o.dateLabel, o.isToday, o.level,
				o.power, o.price, o.currency, o.isLegendaryRarity, o.rarity, o.regularMods, o.legendaryMod, ev, eff));
		}
		return out;
	}

	function cycleBuildsHero():Void {
		if (buildsWin == null || db.heroNames.length == 0)
			return;
		var idx = -1;
		for (i in 0...db.heroNames.length) {
			if (RatingsDb.normalizeKey(db.heroNames[i]) == RatingsDb.normalizeKey(buildsWin.selectedHero)) {
				idx = i;
				break;
			}
		}
		buildsWin.selectedHero = db.heroNames[(idx + 1) % db.heroNames.length];
		refreshBuildsWindow();
	}

	function refreshBuildsWindow():Void {
		if (buildsWin == null)
			return;
		var hero = buildsWin.selectedHero != "" ? buildsWin.selectedHero : (db.heroNames.length > 0 ? db.heroNames[0] : "Pyromancer");
		var heroInfo = activeHeroAllowedWeapons();
		var eqSet:Map<Int, Bool> = new Map();
		if (heroInfo.avatarId > 0 && RatingsDb.normalizeKey(heroInfo.name) == RatingsDb.normalizeKey(hero)) {
			for (eq in getEquippedWeapons(heroInfo.avatarId))
				eqSet.set(eq.id, true);
		}
		var list = db.getBuilds(hero, activeProfile);
		buildsWin.refresh(ctx, hero, activeProfile, list, familyByWeaponId, db, eqSet);
		fitAndCenterWindow(buildsWin, BuildsWindow.WIN_W, BuildsWindow.WIN_H);
	}

	function fitAndCenterWindow(win:Sprite, winW:Float, winH:Float):Void {
		var vw = ctx.viewWidth > 0 ? ctx.viewWidth : 1920.0;
		var vh = ctx.viewHeight > 0 ? ctx.viewHeight : 1080.0;
		var scaleX = (vw - 24.0) / winW;
		var scaleY = (vh - 24.0) / winH;
		var sc = Math.min(1.0, Math.min(scaleX, scaleY));
		if (sc < 0.5)
			sc = 0.5;
		win.scaleX = sc;
		win.scaleY = sc;
		win.x = Math.round((vw - winW * sc) / 2);
		win.y = Math.round((vh - winH * sc) / 2);
	}

	function cycleCalendarWeapon():Void {
		if (calendarWin == null || shopCalendar == null)
			return;
		var heroInfo = activeHeroAllowedWeapons();
		var allowed = calendarWin.heroOnly ? heroInfo.allowed : null;
		var list = shopCalendar.weaponIdsForFilter(allowed, calendarWin.legendaryOnly);
		if (list.length == 0) {
			calendarWin.filterWeaponId = 0;
			refreshCalendarWindow();
			return;
		}
		if (calendarWin.filterWeaponId == 0) {
			calendarWin.filterWeaponId = list[0].id;
		} else {
			var nextId = 0;
			for (i in 0...list.length) {
				if (list[i].id == calendarWin.filterWeaponId) {
					nextId = (i + 1 < list.length) ? list[i + 1].id : 0;
					break;
				}
			}
			calendarWin.filterWeaponId = nextId;
		}
		refreshCalendarWindow();
	}

	function refreshCalendarWindow():Void {
		if (calendarWin == null || shopCalendar == null)
			return;
		var heroInfo = activeHeroAllowedWeapons();
		var allowed = calendarWin.heroOnly ? heroInfo.allowed : null;
		var eqMaps = buildEquippedScoreMaps(calendarWin.heroOnly ? heroInfo.avatarId : 0);
		var list = shopCalendar.queryUpcoming(evaluator, activeProfile, allowed, calendarWin.filterWeaponId, calendarWin.legendaryOnly,
			calendarWin.upgradesOnly, eqMaps.scores, eqMaps.powers);
		var wepLabel = calendarWin.filterWeaponId > 0
			&& familyByWeaponId.exists(calendarWin.filterWeaponId) ? familyByWeaponId.get(calendarWin.filterWeaponId) : "";
		var selRule = calendarWin.filterWeaponId > 0 ? db.getWeapon(calendarWin.filterWeaponId) : null;
		calendarWin.refresh(ctx, list, heroInfo.name, wepLabel, activeProfile, notableTodayCount, selRule);
		fitAndCenterWindow(calendarWin, CalendarWindow.WIN_W, CalendarWindow.WIN_H);
	}

	function buildEquippedScoreMaps(avatarId:Int):{scores:Map<Int, Int>, powers:Map<Int, Int>} {
		var scores:Map<Int, Int> = new Map();
		var powers:Map<Int, Int> = new Map();
		if (avatarId > 0) {
			for (eq in getEquippedWeapons(avatarId)) {
				var cur:Int = scores.exists(eq.id) ? scores.get(eq.id) : -1;
				if (eq.eval.score > cur) {
					scores.set(eq.id, eq.eval.score);
					powers.set(eq.id, eq.power);
				}
			}
			return {scores: scores, powers: powers};
		}
		// All owned avatars when calendar shows all heroes
		var facade = ctx.core.facade;
		if (facade == null || facade.dbAccountInfo == null)
			return {scores: scores, powers: powers};
		try {
			var it:Dynamic = facade.dbAccountInfo.inventoryInfo.avatars.iterator();
			while (it.hasNext()) {
				var av:AvatarInfo = it.next();
				if (av == null)
					continue;
				for (eq in getEquippedWeapons(cast av.id)) {
					var cur:Int = scores.exists(eq.id) ? scores.get(eq.id) : -1;
					if (eq.eval.score > cur) {
						scores.set(eq.id, eq.eval.score);
						powers.set(eq.id, eq.power);
					}
				}
			}
		} catch (e:Dynamic) {
			logOnce("eq_maps", "cannot build equipped maps: " + e);
		}
		return {scores: scores, powers: powers};
	}

	function activeHeroAllowedWeapons():{avatarId:Int, name:String, allowed:Map<Int, Bool>} {
		var facade = ctx.core.facade;
		var activeId:Int = (ctx.state.account != null && ctx.state.account.hasActiveAvatar) ? cast ctx.state.account.activeAvatarId : 0;
		if (facade == null || facade.dbAccountInfo == null || activeId == 0)
			return {avatarId: 0, name: "All", allowed: null};
		try {
			var it:Dynamic = facade.dbAccountInfo.inventoryInfo.avatars.iterator();
			while (it.hasNext()) {
				var av:AvatarInfo = it.next();
				if (av == null || (cast av.id : Int) != activeId)
					continue;
				var hero:GMHero = Dictionaries.get(facade.gameMaster.heroById, av.avatarType);
				if (hero == null || hero.AllowedWeapons == null)
					break;
				var allowed:Map<Int, Bool> = new Map();
				for (wid in masterTypeByWeaponId.keys()) {
					var mt = masterTypeByWeaponId.get(wid);
					if (mt != null && Dictionaries.get(hero.AllowedWeapons, mt) == true)
						allowed.set(wid, true);
				}
				return {avatarId: activeId, name: hero.Name, allowed: allowed};
			}
		} catch (e:Dynamic) {
			logOnce("active_hero_weapons", "cannot read active hero allowed weapons: " + e);
		}
		return {avatarId: 0, name: "All", allowed: null};
	}

	static function drawCalendarButtonIcon(s:Sprite, hasAlert:Bool):Void {
		var g = s.graphics;
		g.lineStyle(2, 0xFFD54F, 1.0);
		g.beginFill(0x1B2233, 1.0);
		g.drawRoundRect(-13, -11, 26, 22, 4, 4);
		g.endFill();
		g.beginFill(0xFFD54F, 1.0);
		g.drawRect(-13, -11, 26, 6);
		g.endFill();
		g.lineStyle(2, 0x66BB6A, 1.0);
		g.moveTo(-6, 4);
		g.lineTo(-1, 8);
		g.lineTo(7, -1);
		if (hasAlert) {
			g.lineStyle(1.5, 0x10131A, 1.0);
			g.beginFill(0x66BB6A, 1.0);
			g.drawCircle(11, -10, 4.5);
			g.endFill();
		}
	}

	function logOnce(key:String, msg:String):Void {
		if (!loggedErrorOnce.exists(key)) {
			loggedErrorOnce.set(key, true);
			ctx.log(msg);
		}
	}

	function clearMarksIfNeeded():Void {
		if (!marksDirty)
			return;
		marksLayer.graphics.clear();
		marksDirty = false;
	}

	function buildWeaponIndex():Void {
		var facade = ctx.core.facade;
		if (facade == null || facade.gameMaster == null) {
			ctx.log("gameMaster not available yet");
			return;
		}
		weaponIdByLook = new Map();
		var items = facade.gameMaster.WeaponItems;
		for (i in 0...items.length) {
			var item:GMWeaponItem = items[i];
			if (item == null)
				continue;
			var id:Int = cast item.Id;
			if (item.MasterType != null)
				masterTypeByWeaponId.set(id, item.MasterType);
			var looks = item.WeaponAestheticList;
			if (looks == null)
				continue;

			var minIdx = -1;
			var minLvl = 0;
			for (j in 0...looks.length) {
				var lvl:Int = cast looks[j].MinLevel;
				if (minIdx < 0 || lvl < minLvl) {
					minIdx = j;
					minLvl = lvl;
				}
			}
			if (minIdx >= 0) {
				var fam = GameMasterLocale.getGameMasterSubString("WEAPON_AESTHETIC_NAME", looks[minIdx].Constant);
				if (fam != null && fam != "")
					familyByWeaponId.set(id, StringTools.trim(fam));
			}
			for (j in 0...looks.length) {
				var lookName = GameMasterLocale.getGameMasterSubString("WEAPON_AESTHETIC_NAME", looks[j].Constant);
				if (lookName == null || lookName == "")
					continue;
				var key = StringTools.trim(lookName.toUpperCase());
				if (!weaponIdByLook.exists(key) || (!evaluator.hasWeaponData(weaponIdByLook.get(key)) && evaluator.hasWeaponData(id)))
					weaponIdByLook.set(key, id);
			}
		}
		lookNames = [for (k in weaponIdByLook.keys()) k];
		ctx.log("indexed " + lookNames.length + " weapon look names");
	}

	function onEnterFrame(_:Event):Void {
		frameCount++;
		tickPendingStatApply();
		tickAutoTrain();
		var inTown = ctx.state != null && ctx.state.inTown;
		var inShopOrInv = (inventoryState != null || shopState != null);

		// Adaptive scan cadence: near-zero overhead during dungeon combat or walking around town
		var scanEvery = inTown ? (inShopOrInv ? SCAN_UI_INTERVAL : SCAN_IDLE_INTERVAL) : SCAN_DUNGEON_INTERVAL;
		if (frameCount % scanEvery != 0)
			return;

		LocaleText.toggleKeyLabel = toggleKey != null ? toggleKey.label : "";
		LocaleText.langKeyLabel = langKey != null ? langKey.label : "";
		LocaleText.profileKeyLabel = profileKey != null ? profileKey.label : "";

		var modalOpen = (calendarWin != null && calendarWin.visible) || (buildsWin != null && buildsWin.visible)
			|| (plannerWin != null && plannerWin.visible) || (trainingWin != null && trainingWin.visible);
		if (modalOpen) {
			for (p in panels)
				p.visible = false;
			return;
		}

		var stage = ctx.overlay.stage;
		var tooltips:Array<UIWeaponTooltip> = [];
		if (stage != null)
			findTooltips(stage, 0, tooltips);

		var used = 0;
		for (tip in tooltips) {
			var eval = evaluateTooltip(tip);
			positionPanel(panelAt(used++), eval, tip);
		}

		if (inTown && shopState != null && stage != null) {
			var offers = getShopOffers();
			for (offer in offers) {
				var root = offer.root;
				if (root != null && isVisibleInStage(root) && root.hitTestPoint(stage.mouseX, stage.mouseY, true)) {
					var eval = evaluateShopOffer(offer);
					var titleObj = root.getChildByName("offer_title");
					positionPanel(panelAt(used++), eval, titleObj != null ? titleObj : root);
					break;
				}
			}
		}

		for (i in used...panels.length)
			panels[i].visible = false;

		if (inTown && (inShopOrInv || trainingState != null)) {
			if (frameCount % MARKS_INTERVAL == 0) {
				if (inShopOrInv)
					redrawSlotMarks();
				updateFloatingButtons();
			}
		} else {
			clearMarksIfNeeded();
		}
	}

	function findTooltips(node:DisplayObjectContainer, depth:Int, out:Array<UIWeaponTooltip>):Void {
		if (depth > MAX_SCAN_DEPTH || node == ctx.overlay)
			return;
		var n = node.numChildren;
		for (i in 0...n) {
			var child:DisplayObject = node.getChildAt(i);
			if (child == null || !child.visible || child.alpha <= 0)
				continue;
			if (Std.isOfType(child, UIWeaponTooltip)) {
				out.push(cast child);
			} else if (Std.isOfType(child, DisplayObjectContainer)) {
				findTooltips(cast child, depth + 1, out);
			}
		}
	}

	function panelAt(idx:Int):EvalPanel {
		while (panels.length <= idx) {
			var p = new EvalPanel();
			ctx.overlay.addChild(p);
			panels.push(p);
		}
		var p:EvalPanel = panels[idx];
		p.visible = true;
		return p;
	}

	function positionPanel(panel:EvalPanel, eval:EvalResult, target:DisplayObject):Void {
		panel.render(ctx, eval, showCompare, showBreakdown, showBis);
		var bounds = target.getBounds(ctx.overlay);
		var stage = ctx.overlay.stage;
		var sw:Float = stage != null ? stage.stageWidth : 1920.0;
		var sh:Float = stage != null ? stage.stageHeight : 1080.0;

		var aboveY = bounds.y - panel.panelHeight - 4;
		if (aboveY >= 4) {
			var cx = bounds.x + bounds.width / 2 - panel.panelWidth / 2;
			panel.x = Math.round(Math.max(4, Math.min(cx, sw - panel.panelWidth - 4)));
			panel.y = Math.round(aboveY);
			return;
		}
		var fitsRight = bounds.x + bounds.width + 4 + panel.panelWidth <= sw - 4;
		panel.x = Math.round(fitsRight ? (bounds.x + bounds.width + 4) : Math.max(4, bounds.x - panel.panelWidth - 4));
		var midY = bounds.y + bounds.height / 2 - panel.panelHeight / 2;
		panel.y = Math.round(Math.max(4, Math.min(midY, sh - panel.panelHeight - 4)));
	}

	function evaluateTooltip(tooltip:UIWeaponTooltip):EvalResult {
		if (weaponIdByLook == null)
			buildWeaponIndex();
		var label:TextField = Reflect.field(tooltip, "mNameLabel");
		var titleText = label != null ? label.text : "";
		var id = resolveWeaponId(titleText);
		if (id < 0) {
			var unk = LocaleText.t("Weapon not recognised", "Arma no reconocida");
			return new EvalResult(-1, activeProfile, 0, "?", "?", "", 0, unk, unk, [], "", [], "", "", "", "", false, false, []);
		}

		var modList:Vector<UIModifier> = Reflect.field(tooltip, "mModifiersList");
		var regular = extractRegularMods(modList);
		var legendary = extractLegendaryMod(modList);
		var power = parseIntFromField(Reflect.field(tooltip, "mPowerLabel"));
		var level = parseIntFromField(Reflect.field(tooltip, "mLevelLabel"));
		logDebugItem(id, titleText, legendary);
		var res = attachComparisons(evaluator.evaluate(id, regular, legendary, activeProfile, level), id, power, buildModSignature(regular, legendary));
		return attachShopForecast(res, id, false, -1);
	}

	function evaluateShopOffer(offer:UIShopWeaponOffer):EvalResult {
		var gmItem:GMWeaponItem = Reflect.field(offer, "mGMWeaponItem");
		if (gmItem == null) {
			var unk = LocaleText.t("Weapon not recognised", "Arma no reconocida");
			return new EvalResult(-1, activeProfile, 0, "?", "?", "", 0, unk, unk, [], "", [], "", "", "", "", false, false, []);
		}
		var id:Int = cast gmItem.Id;
		var modList:Vector<UIModifier> = Reflect.field(offer, "mUIModifierList");
		var regular = extractRegularMods(modList);
		var legendary = extractLegendaryMod(modList);
		var power = parseIntFromField(Reflect.field(offer, "mPowerLabel"));
		var level = parseIntFromField(Reflect.field(offer, "mLevelLabel"));
		var price = parseIntFromField(Reflect.field(offer, "mPriceLabel"));
		logDebugItem(id, familyByWeaponId.exists(id) ? familyByWeaponId.get(id) : ("ID " + id), legendary);
		var res = attachComparisons(evaluator.evaluate(id, regular, legendary, activeProfile, level), id, power, buildModSignature(regular, legendary));
		return attachShopForecast(res, id, true, price);
	}

	function attachShopForecast(res:EvalResult, weaponId:Int, isShopCard:Bool, cardPrice:Int = -1):EvalResult {
		if (shopCalendar == null || !res.hasData)
			return res;
		var best = shopCalendar.bestUpcomingForWeapon(weaponId, evaluator, activeProfile);
		if (best == null)
			return res;
		var bestPriceStr = formatPrice(best.offer.price, best.offer.currency);
		if (isShopCard && res.score >= best.eval.score) {
			var expensive = cardPrice >= 100000 || (cardPrice < 0 && best.offer.price >= 100000);
			if (res.score >= 78) {
				res.shopForecastBest = true;
				res.shopForecastLine = LocaleText.t("Shop: Best upcoming roll of this weapon. Worth buying!",
					"Tienda: Es la mejor variante que saldra en tienda. Vale la pena!");
			} else if (res.score >= 68 && !expensive) {
				res.shopForecastBest = true;
				res.shopForecastLine = LocaleText.t("Shop: Best upcoming roll of this weapon (good value).",
					"Tienda: Es la mejor variante que saldra en tienda (buen precio/roll).");
			} else if (res.score >= 68) {
				res.shopForecastBest = false;
				res.shopForecastLine = LocaleText.t("Shop: Best upcoming roll, but too pricey for " + res.score + "/100.",
					"Tienda: Es la mejor que saldra, pero cara para " + res.score + "/100.");
			} else {
				res.shopForecastBest = false;
				res.shopForecastLine = LocaleText.t("Shop: Best upcoming roll, but too weak to buy (skip).",
					"Tienda: Es la mejor que saldra, pero su roll es flojo (saltar).");
			}
		} else if (best.eval.score > res.score) {
			res.shopForecastBest = false;
			if (best.offer.isToday) {
				res.shopForecastLine = LocaleText.t("Shop today: A better roll is on sale right now (" + best.eval.score + "/100 [" + best.eval.tier
					+ "], " + bestPriceStr + ").", "Tienda hoy: Hay una variante mejor a la venta ahora (" + best.eval.score + "/100 ["
					+ best.eval.tier + "], " + bestPriceStr + ").");
			} else if (best.eval.score >= 74) {
				res.shopForecastLine = LocaleText.t("Upcoming shop: A better roll appears on " + best.offer.dateLabel + " (" + best.eval.score
					+ "/100 [" + best.eval.tier + "], " + bestPriceStr + ").", "Proxima tienda: Sale una variante mejor el " + best.offer.dateLabel
					+ " (" + best.eval.score + "/100 [" + best.eval.tier + "], " + bestPriceStr + ").");
			} else {
				res.shopForecastLine = LocaleText.t("Upcoming shop: Best coming is only " + best.eval.score + "/100 [" + best.eval.tier + "] on "
					+ best.offer.dateLabel + " (" + bestPriceStr + ").", "Proxima tienda: La mejor que sale es solo " + best.eval.score + "/100 ["
					+ best.eval.tier + "] el " + best.offer.dateLabel + " (" + bestPriceStr + ").");
			}
		} else {
			res.shopForecastBest = false;
			res.shopForecastLine = LocaleText.t("Upcoming shop: No better roll coming (best is " + best.eval.score + "/100 [" + best.eval.tier
				+ "] on " + best.offer.dateLabel + ").", "Proxima tienda: No sale ninguna variante mejor (max " + best.eval.score + "/100 ["
				+ best.eval.tier + "] el " + best.offer.dateLabel + ").");
		}
		return res;
	}

	public static function formatPrice(price:Int, currency:String):String {
		if (price <= 0)
			return "-";
		var isGems = (currency != null && currency.toUpperCase() == "PREMIUM");
		if (price >= 1000)
			return Math.round(price / 1000) + "k" + (isGems ? " gems" : "");
		return Std.string(price) + (isGems ? " gems" : "");
	}

	function evaluateItemInfo(item:ItemInfo):EvalResult {
		var id:Int = cast item.gmWeaponItem.Id;
		var regular = extractItemMods(item);
		var legendary = extractItemLegendary(item);
		var power:Int = cast item.power;
		var level:Int = cast item.requiredLevel;
		return attachComparisons(evaluator.evaluate(id, regular, legendary, activeProfile, level), id, power, buildModSignature(regular, legendary));
	}

	function logDebugItem(weaponId:Int, label:String, legendary:ModEntry):Void {
		if (!debugIds)
			return;
		var wKey = "w:" + weaponId;
		if (!loggedDebug.exists(wKey)) {
			loggedDebug.set(wKey, true);
			var rated = evaluator.hasWeaponData(weaponId) ? "rated" : "UNRATED";
			ctx.log("[DEBUG] Weapon ID=" + weaponId + " (" + label + ") [" + rated + "]");
		}
		if (legendary != null) {
			var lKey = "l:" + legendary.constant;
			if (!loggedDebug.exists(lKey)) {
				loggedDebug.set(lKey, true);
				ctx.log("[DEBUG] Legendary Constant=\"" + legendary.constant + "\" Name=\"" + legendary.displayName + "\"");
			}
		}
	}

	function resolveWeaponId(title:String):Int {
		if (title == null || weaponIdByLook == null)
			return -1;
		var key = StringTools.trim(title.toUpperCase());
		if (labelCache.exists(key))
			return labelCache.get(key);
		var best = "";
		for (look in lookNames) {
			if (look.length > best.length && StringTools.endsWith(key, look))
				best = look;
		}
		var id = best == "" ? -1 : weaponIdByLook.get(best);
		labelCache.set(key, id);
		return id;
	}

	function extractRegularMods(list:Vector<UIModifier>):Array<ModEntry> {
		var out:Array<ModEntry> = [];
		if (list == null)
			return out;
		for (i in 0...list.length) {
			var uiMod:UIModifier = list[i];
			if (uiMod == null || uiMod.gmModifier == null)
				continue;
			out.push(modFromGM(uiMod.gmModifier));
		}
		return out;
	}

	function extractLegendaryMod(list:Vector<UIModifier>):ModEntry {
		if (list == null)
			return null;
		for (i in 0...list.length) {
			if (list[i] == null)
				continue;
			var gmLeg:GMLegendaryModifier = Reflect.field(list[i], "mGMLegendaryModifier");
			if (gmLeg != null)
				return modFromLegendary(gmLeg);
		}
		return null;
	}

	function extractItemMods(item:ItemInfo):Array<ModEntry> {
		var out:Array<ModEntry> = [];
		var list = item.modifiers;
		if (list != null) {
			for (i in 0...list.length) {
				if (list[i] != null)
					out.push(modFromGM(list[i]));
			}
		}
		return out;
	}

	function extractItemLegendary(item:ItemInfo):ModEntry {
		try {
			var legId:Dynamic = Reflect.field(item, "mLegendaryModifier");
			if (legId == null || legId == 0)
				return null;
			var gmLeg:GMLegendaryModifier = Dictionaries.get(ctx.core.facade.gameMaster.legendaryModifiersById, legId);
			return (gmLeg != null && gmLeg.Constant != null) ? modFromLegendary(gmLeg) : null;
		} catch (e:Dynamic) {
			logOnce("item_leg", "cannot read item legendary: " + e);
			return null;
		}
	}

	static function modFromGM(gm:GMModifier):ModEntry {
		var name = GameMasterLocale.getGameMasterSubString("MODIFIER_NAME", gm.Constant);
		return new ModEntry(gm.Type, cast gm.Level, gm.Constant, name, gm.IconName, false);
	}

	static function modFromLegendary(gm:GMLegendaryModifier):ModEntry {
		var name = GameMasterLocale.getGameMasterSubString("LEGENDARY_MODIFIER_NAME", gm.Constant);
		return new ModEntry("LEGENDARY", 0, gm.Constant, name, gm.IconName, true);
	}

	static function buildModSignature(regular:Array<ModEntry>, legendary:ModEntry):String {
		var arr = [for (m in regular) m.type + ":" + m.stars];
		arr.sort(Reflect.compare);
		if (legendary != null)
			arr.push("LEG:" + legendary.constant);
		return arr.join(",");
	}

	static function parseIntFromField(tf:TextField):Int {
		if (tf == null || tf.text == null)
			return -1;
		var digits = "";
		for (i in 0...tf.text.length) {
			var ch = tf.text.charAt(i);
			if (ch >= "0" && ch <= "9")
				digits += ch;
		}
		return digits == "" ? -1 : Std.parseInt(digits);
	}

	function attachComparisons(eval:EvalResult, weaponId:Int, power:Int, modSig:String):EvalResult {
		var family = familyByWeaponId.get(weaponId);
		var mType = masterTypeByWeaponId.get(weaponId);
		var avatarId = findHeroForWeapon(weaponId);
		if (avatarId == 0)
			return eval;

		eval.heroName = heroNameByAvatarId.exists(avatarId) ? heroNameByAvatarId.get(avatarId) : "";
		var equipped = getEquippedWeapons(avatarId);

		// Non-stacking legendary check across ALL 3 equipped slots (J, K, L)
		if (eval.hasLegendary && Evaluator.isNonStackingLegendary(eval.legendaryConstant)) {
			var slotKeys = ["J", "K", "L"];
			for (eq in equipped) {
				var isSelf = (eq.id == weaponId && eq.power == power && eq.modSignature == modSig);
				if (!isSelf && eq.legendaryConstant == eval.legendaryConstant) {
					var sk = (eq.slot >= 0 && eq.slot < slotKeys.length) ? slotKeys[eq.slot] : Std.string(eq.slot + 1);
					var lName = eq.legendaryName != "" ? eq.legendaryName : eval.legendaryConstant;
					eval.stackWarningLine = LocaleText.t(lName + " already on [" + sk + "] (does not stack)",
						"Ya llevas " + lName + " en [" + sk + "] (no stackea)");
					break;
				}
			}
		}

		if (family != null) {
			for (eq in equipped) {
				if (familyByWeaponId.get(eq.id) != family)
					continue;
				var sameItem = (eq.id == weaponId && eq.power == power && eq.modSignature == modSig);
				eval.comparisons.push(Evaluator.compareAgainst(eq.slot, eq.name, eq.eval, eq.power, eval, power, true, sameItem));
			}
			if (eval.comparisons.length > 0) {
				eval.familyLabel = LocaleText.t(family + " line", "Rama " + family);
				return eval;
			}
		}

		if (mType != null) {
			for (eq in equipped) {
				if (masterTypeByWeaponId.get(eq.id) == mType) {
					eval.comparisons.push(Evaluator.compareAgainst(eq.slot, eq.name, eq.eval, eq.power, eval, power, false, false));
				}
			}
		}

		if (eval.comparisons.length > 0) {
			eval.familyLabel = LocaleText.t("Same weapon type", "Mismo tipo (otra rama)");
		} else {
			eval.compareNote = LocaleText.t("No weapon of this type equipped", "Sin arma de este tipo equipada");
		}
		return eval;
	}

	function findHeroForWeapon(weaponId:Int):Int {
		var mType = masterTypeByWeaponId.get(weaponId);
		var facade = ctx.core.facade;
		if (mType == null || facade == null || facade.dbAccountInfo == null)
			return 0;
		var activeId:Int = (ctx.state.account != null && ctx.state.account.hasActiveAvatar) ? cast ctx.state.account.activeAvatarId : 0;
		var fallbackId = 0;
		try {
			var it:Dynamic = facade.dbAccountInfo.inventoryInfo.avatars.iterator();
			while (it.hasNext()) {
				var av:AvatarInfo = it.next();
				if (av == null)
					continue;
				var hero:GMHero = Dictionaries.get(facade.gameMaster.heroById, av.avatarType);
				if (hero == null || hero.AllowedWeapons == null || Dictionaries.get(hero.AllowedWeapons, mType) != true)
					continue;
				var aid:Int = cast av.id;
				heroNameByAvatarId.set(aid, hero.Name);
				if (aid == activeId)
					return aid;
				if (fallbackId == 0)
					fallbackId = aid;
			}
		} catch (e:Dynamic) {
			logOnce("hero_lookup", "cannot resolve hero for weapon: " + e);
		}
		return fallbackId;
	}

	function getEquippedWeapons(avatarId:Int):Array<EquippedWeapon> {
		if (avatarId == 0)
			return [];
		var cachedAt = equippedCacheFrame.get(avatarId);
		if (cachedAt != null && frameCount - cachedAt < EQUIPPED_CACHE_FRAMES)
			return equippedCache.get(avatarId);

		equippedCacheFrame.set(avatarId, frameCount);
		var list:Array<EquippedWeapon> = [];
		equippedCache.set(avatarId, list);
		try {
			var facade = ctx.core.facade;
			if (facade == null || facade.dbAccountInfo == null)
				return list;
			var items:Vector<ItemInfo> = facade.dbAccountInfo.inventoryInfo.getEquipedItemsOnAvatar(avatarId);
			for (i in 0...items.length) {
				var item:ItemInfo = items[i];
				if (item == null || item.gmWeaponItem == null)
					continue;
				var id:Int = cast item.gmWeaponItem.Id;
				var regular = extractItemMods(item);
				var legendary = extractItemLegendary(item);
				var level:Int = cast item.requiredLevel;
				var ev = evaluator.evaluate(id, regular, legendary, activeProfile, level);
				var legConst = legendary != null ? RatingsDb.normalizeKey(legendary.constant) : "";
				var legName = legendary != null ? legendary.shortLabel() : "";
				list.push(new EquippedWeapon(cast item.avatarSlot, item.Name, id, cast item.power, ev, buildModSignature(regular, legendary),
					legConst, legName));
			}
			list.sort(function(a:EquippedWeapon, b:EquippedWeapon) return a.slot - b.slot);
		} catch (e:Dynamic) {
			logOnce("equipped_read", "cannot read equipped weapons: " + e);
		}
		return list;
	}

	function getShopOffers():Array<UIShopWeaponOffer> {
		var out:Array<UIShopWeaponOffer> = [];
		if (shopState == null)
			return out;
		var shop:Dynamic = Reflect.field(shopState, "mUIShop");
		if (shop == null)
			return out;
		var offers:Vector<UIShopOffer> = Reflect.field(shop, "mUIOffers");
		if (offers == null)
			return out;
		for (i in 0...offers.length) {
			if (Std.isOfType(offers[i], UIShopWeaponOffer))
				out.push(cast offers[i]);
		}
		return out;
	}

	function isVisibleInStage(obj:DisplayObject):Bool {
		if (obj == null || obj.stage == null)
			return false;
		var cur = obj;
		while (cur != null) {
			if (!cur.visible || cur.alpha <= 0)
				return false;
			cur = cur.parent;
		}
		return true;
	}

	function isPopupOpen():Bool {
		var facade = ctx.core.facade;
		return facade != null && facade.sceneGraphManager != null && facade.sceneGraphManager.popupCurtainShown;
	}

	function refreshBestByFamily():Void {
		bestCacheFrame = frameCount;
		var bestMap:Map<String, ItemInfo> = new Map();
		var bestScore:Map<String, Int> = new Map();
		var countMap:Map<String, Int> = new Map();
		try {
			var it:Dynamic = ctx.core.facade.dbAccountInfo.inventoryInfo.items.iterator();
			while (it.hasNext()) {
				var raw:Dynamic = it.next();
				if (raw == null || !Std.isOfType(raw, ItemInfo))
					continue;
				var item:ItemInfo = raw;
				if (item.gmWeaponItem == null)
					continue;
				var id:Int = cast item.gmWeaponItem.Id;
				var fam = familyByWeaponId.get(id);
				if (fam == null)
					continue;
				var level:Int = cast item.requiredLevel;
				var ev = evaluator.evaluate(id, extractItemMods(item), extractItemLegendary(item), activeProfile, level);
				var composite = ev.score * 100000 + (cast item.power : Int);
				countMap.set(fam, countMap.exists(fam) ? countMap.get(fam) + 1 : 1);
				if (!bestScore.exists(fam) || composite > bestScore.get(fam)) {
					bestScore.set(fam, composite);
					bestMap.set(fam, item);
				}
			}
		} catch (e:Dynamic) {
			logOnce("best_scan", "cannot scan best weapons: " + e);
		}
		bestByFamily = new Map();
		for (fam in bestMap.keys()) {
			if (countMap.get(fam) >= 2)
				bestByFamily.set(fam, bestMap.get(fam));
		}
	}

	function redrawSlotMarks():Void {
		var g = marksLayer.graphics;
		g.clear();
		marksDirty = false;
		if (!showMarks || weaponIdByLook == null || isPopupOpen())
			return;
		try {
			if (inventoryState != null) {
				if (bestCacheFrame < 0 || frameCount - bestCacheFrame >= BEST_CACHE_FRAMES)
					refreshBestByFamily();

				var inv:Dynamic = Reflect.field(inventoryState, "mUIInventory");
				var items:Vector<UIInventoryItem> = inv != null ? Reflect.field(inv, "mItems") : null;
				if (items != null) {
					var tipRects = activeTooltipRects(items);
					for (i in 0...items.length) {
						var slotItem:UIInventoryItem = items[i];
						if (slotItem == null)
							continue;
						var info:Dynamic = Reflect.field(slotItem, "mInfo");
						if (info == null || !Std.isOfType(info, ItemInfo))
							continue;
						var item:ItemInfo = info;
						if (item.gmWeaponItem == null)
							continue;
						var typedUi:UIObject = cast slotItem;
						var root = typedUi.root;
						var parentSlot:DisplayObjectContainer = Reflect.field(slotItem, "mParentSlot");
						if (root == null || parentSlot == null || !isVisibleInStage(root))
							continue;
						var rect = slotFrameRect(parentSlot, root);
						if (rect == null)
							continue;

						var eval = evaluateItemInfo(item);
						var upg = upgradeQuality(eval);
						var rx = rect.x + rect.width - 18;
						var lx = rect.x + 18;
						var ty = rect.y + 18;

						if (upg > 0 && !overlapsAny(tipRects, rx, ty)) {
							drawUpArrow(g, rx, ty, upg == 2 ? 0x66BB6A : 0xFFD54F);
							marksDirty = true;
						}
						if (!overlapsAny(tipRects, lx, ty)) {
							var fam = familyByWeaponId.get(cast item.gmWeaponItem.Id);
							if (fam != null && bestByFamily.get(fam) == item) {
								drawCrown(g, lx, ty);
								marksDirty = true;
							} else if (upg == 0 && isSafeToSell(eval)) {
								drawSellDot(g, lx, ty);
								marksDirty = true;
							}
						}
					}
				}
			}

			if (shopState != null) {
				for (offer in getShopOffers()) {
					var root = offer.root;
					if (root == null || !isVisibleInStage(root))
						continue;
					var upg = upgradeQuality(evaluateShopOffer(offer));
					if (upg > 0) {
						var titleObj = root.getChildByName("offer_title");
						var tgt:DisplayObject = titleObj != null ? titleObj : root;
						var b = tgt.getBounds(marksLayer);
						drawUpArrow(g, b.x + b.width + 8, b.y + b.height / 2, upg == 2 ? 0x66BB6A : 0xFFD54F);
						marksDirty = true;
					}
				}
			}
		} catch (e:Dynamic) {
			logOnce("marks_draw", "cannot draw slot marks: " + e);
		}
	}

	function activeTooltipRects(items:Vector<UIInventoryItem>):Array<Rectangle> {
		var rects:Array<Rectangle> = [];
		for (i in 0...items.length) {
			if (items[i] == null)
				continue;
			var tip:DisplayObject = Reflect.field(items[i], "mWeaponTooltip");
			if (tip != null && isVisibleInStage(tip))
				rects.push(tip.getBounds(marksLayer));
		}
		return rects;
	}

	function slotFrameRect(slot:DisplayObjectContainer, itemRoot:DisplayObject):Rectangle {
		var out:Rectangle = null;
		for (i in 0...slot.numChildren) {
			var ch = slot.getChildAt(i);
			if (ch == itemRoot || !ch.visible)
				continue;
			var b = ch.getBounds(marksLayer);
			if (b.width <= 0 || b.height <= 0)
				continue;
			out = out == null ? b : out.union(b);
		}
		return out;
	}

	static function overlapsAny(rects:Array<Rectangle>, x:Float, y:Float):Bool {
		var probe = new Rectangle(x - 10, y - 10, 20, 20);
		for (r in rects)
			if (r.intersects(probe))
				return true;
		return false;
	}

	static function upgradeQuality(eval:EvalResult):Int {
		var q = 0;
		for (c in eval.comparisons) {
			if (c.isSameItem)
				return 0;
			if (c.verdict == "UPGRADE") {
				if (c.sameLine && eval.hasData)
					q = 2;
				else if (q < 1)
					q = 1;
			}
		}
		return q;
	}

	static function isSafeToSell(eval:EvalResult):Bool {
		if (eval.hasLegendary || eval.comparisons.length == 0)
			return false;
		for (c in eval.comparisons) {
			if (c.isSameItem || !c.sameLine)
				return false;
			if (c.verdict != "DOWNGRADE" && c.verdict != "EQUAL")
				return false;
		}
		return true;
	}

	static function drawUpArrow(g:Graphics, x:Float, y:Float, color:Int):Void {
		g.lineStyle(6, 0x10131A, 0.85);
		g.moveTo(x, y + 6);
		g.lineTo(x, y - 6);
		g.moveTo(x - 6, y);
		g.lineTo(x, y - 6);
		g.lineTo(x + 6, y);

		g.lineStyle(3, color, 0.98);
		g.moveTo(x, y + 6);
		g.lineTo(x, y - 6);
		g.moveTo(x - 6, y);
		g.lineTo(x, y - 6);
		g.lineTo(x + 6, y);
	}

	static function drawCrown(g:Graphics, x:Float, y:Float):Void {
		g.lineStyle(2, 0x3E2723, 0.9);
		g.beginFill(0xFFD54F, 0.98);
		g.moveTo(x - 7, y + 5);
		g.lineTo(x - 8, y - 4);
		g.lineTo(x - 3, y);
		g.lineTo(x, y - 6);
		g.lineTo(x + 3, y);
		g.lineTo(x + 8, y - 4);
		g.lineTo(x + 7, y + 5);
		g.lineTo(x - 7, y + 5);
		g.endFill();
	}

	static function drawSellDot(g:Graphics, x:Float, y:Float):Void {
		g.lineStyle(2, 0x4E342E, 0.9);
		g.beginFill(0xFFB300, 0.95);
		g.drawCircle(x, y, 6.0);
		g.endFill();
	}
}
