package mods.build_gear_advisor;

import account.AvatarInfo;
import account.ItemInfo;
import account.StackableInfo;
import brain.stateMachine.State;
import brain.stateMachine.StateMachine;
import brain.uI.UIObject;
import facade.GameMasterLocale;
import gameMasterDictionary.GMHero;
import gameMasterDictionary.GMLegendaryModifier;
import gameMasterDictionary.GMModifier;
import gameMasterDictionary.GMOffer;
import gameMasterDictionary.GMWeaponItem;
import mods.api.Context;
import mods.api.Dictionaries;
import mods.api.MenuButton;
import mods.api.Mod;
import mods.api.account.OwnedHero;
import mods.api.account.Pet;
import mods.api.dungeon.Hero;
import mods.api.settings.Choice;
import mods.api.settings.Flag;
import mods.api.settings.KeyAction;
import mods.build_gear_advisor.Evaluator;
import mods.build_gear_advisor.LoadoutPlanner;
import mods.build_gear_advisor.ShopCalendar;
import mods.build_gear_advisor.ui.BuildsWindow;
import mods.build_gear_advisor.ui.CalendarWindow;
import mods.build_gear_advisor.ui.EvalPanel;
import mods.build_gear_advisor.ui.IconLoader;
import mods.build_gear_advisor.ui.PlannerWindow;
import mods.build_gear_advisor.ui.TrainingWindow;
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
	var invBuildsTitle:TextField;
	var invBuildsSub:TextField;
	var trainStatsBtn:Sprite;
	var trainStatsTitle:TextField;
	var trainStatsSub:TextField;
	var calendarHeroInitialized:Bool = false;
	var lastObservedTrainHero:String = "";
	var lastObservedInvHero:String = "";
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

	// Saved weapon presets ("heroKey:profile" -> [dbId0, dbId1, dbId2]) + sequential equip queue
	var presetsByKey:Map<String, Array<Int>> = new Map();
	var equipQueue:Array<{
		avatarId:Int,
		heroName:String,
		slot:Int,
		itemDbId:Int,
		weaponLabel:String,
		fromAuto:Bool
	}> = [];
	var equipActive:Bool = false;
	var equipStartedAt:Float = 0.0;
	var equipLastSuccessCount:Int = 0;

	// Persistent per-hero Auto-Equip ("auto" | "hybrid" | "manual") + manual pins
	var autoEquipModeByHero:Map<String, String> = new Map();
	var autoEquipPinsByHero:Map<String, Array<{slot:Int, itemDbId:Int, level:Int}>> = new Map();
	var autoEquipCount:Int = 0;
	var autoEquipTickAt:Float = 0.0;
	var autoEquipDedupe:Map<String, Float> = new Map();

	// Persistent Shop Wishlist (specific offerIds + watched weaponIds for >= 75 score)
	var wishOfferIds:Map<Int, Bool> = new Map();
	var watchedWeaponIds:Map<Int, Bool> = new Map();
	var wishTodayAnnounced:Bool = false;
	var knownInventoryDbIds:Map<Int, Bool> = new Map();
	var knownInventorySeeded:Bool = false;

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
		loadPresetsPrefs();
		loadAutoEquipPrefs();
		loadWishlistPrefs();

		marksLayer = new Sprite();
		marksLayer.mouseEnabled = false;
		marksLayer.mouseChildren = false;
		ctx.overlay.addChild(marksLayer);

		calendarWin = new CalendarWindow(function() updateFloatingButtons(), function() refreshCalendarWindow(), function(prof:String) {
			if (profileChoice != null)
				profileChoice.value = prof;
		}, function() openBuildsWindow(calendarWin.selectedHero), function(oid:Int) toggleWishOffer(oid),
			function(wid:Int) toggleWatchWeapon(wid), function() exportWishlistReminders());
		ctx.overlay.addChild(calendarWin);

		buildsWin = new BuildsWindow(function() updateFloatingButtons(), function(hero:String) {
			buildsWin.selectedHero = hero;
			refreshBuildsWindow();
		}, function(prof:String) {
			if (profileChoice != null)
				profileChoice.value = prof;
		}, function() openPlannerWindow(buildsWin.selectedHero), function(hero:String, petUid:Int) equipRecommendedPet(hero, petUid),
			function(hero:String, stackIds:Array<Int>) equipRecommendedConsumables(hero, stackIds));
		ctx.overlay.addChild(buildsWin);

		plannerWin = new PlannerWindow(function() updateFloatingButtons(), function() openBuildsWindow(plannerWin.selectedHero),
			function(hero:String) {
				plannerWin.selectedHero = hero;
				plannerWin.page = 0;
				refreshPlannerWindow();
			}, function(prof:String) {
				if (profileChoice != null)
					profileChoice.value = prof;
			}, function() refreshPlannerWindow(), function(hero:String, ids:Array<Int>) queueEquipTrio(hero, ids),
			function(hero:String, prof:String) saveHeroPreset(hero, prof), function(hero:String, prof:String) loadHeroPreset(hero, prof),
			function(hero:String, mode:String) setHeroAutoEquipMode(hero, mode),
			function(hero:String, sl:Int, dbId:Int, lvl:Int) toggleHeroPin(hero, sl, dbId, lvl), function(hero:String) clearHeroPins(hero),
			function(oid:Int) toggleWishOffer(oid), function(oids:Array<Int>) addOffersToWishlist(oids), function() openWishlistCalendar());
		ctx.overlay.addChild(plannerWin);

		trainingWin = new TrainingWindow(function() updateFloatingButtons(), function(hero:String) {
			trainingWin.selectedHero = hero;
			trainingWin.milestoneIdx = 0;
			refreshTrainingWindow();
		}, function(prof:String) {
			if (profileChoice != null)
				profileChoice.value = prof;
		}, function() refreshTrainingWindow(), function(hero:String, prof:String, target:Array<Int>, needsRetrain:Bool) {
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
					if (trainingWin.dropdownOpen) {
						trainingWin.closeDropdown();
						return true;
					}
					trainingWin.visible = false;
					updateFloatingButtons();
					return true;
				}
				if (plannerWin != null && plannerWin.visible) {
					if (plannerWin.dropdownOpen) {
						plannerWin.closeDropdown();
						return true;
					}
					plannerWin.visible = false;
					updateFloatingButtons();
					return true;
				}
				if (buildsWin != null && buildsWin.visible) {
					if (buildsWin.dropdownOpen) {
						buildsWin.closeDropdown();
						return true;
					}
					buildsWin.visible = false;
					updateFloatingButtons();
					return true;
				}
				if (calendarWin != null && calendarWin.visible) {
					if (calendarWin.dropdownOpen) {
						calendarWin.closeDropdown();
						return true;
					}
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
			announceTodayWishlistIfNeeded();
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
			if (Std.isOfType(state, ShopTownSubState)) {
				shopState = state;
				seedKnownInventoryDbIds();
			}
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
		seedKnownInventoryDbIds();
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

	function heroLevelCap(avatarId:Int):{cur:Int, max:Int} {
		var av = findAvatarById(avatarId);
		if (av == null)
			return {cur: -1, max: 100};
		var cur:Int = cast av.cloutLevel;
		var asc:Int = cast av.mAscensionLevel;
		var maxCap = 100 + asc * 5;
		if (maxCap < 100)
			maxCap = 100;
		if (maxCap > 150)
			maxCap = 150;
		if (cur > maxCap)
			maxCap = cur;
		return {cur: cur, max: maxCap};
	}

	function refreshTodayAlert():Void {
		if (shopCalendar == null || weaponIdByLook == null)
			return;
		var heroInfo = activeHeroAllowedWeapons();
		var eqMaps = buildEquippedScoreMaps(heroInfo.avatarId);
		var cap = heroLevelCap(heroInfo.avatarId);
		var prev = notableTodayCount;
		var baseToday = shopCalendar.countNotableToday(evaluator, activeProfile, heroInfo.allowed, eqMaps.scores, cap.max, cap.cur);
		var wishToday = collectTodayWishlistMatches().length;
		notableTodayCount = baseToday > wishToday ? baseToday : wishToday;
		if (menuBtn != null && (prev > 0) != (notableTodayCount > 0)) {
			var hasAlert = notableTodayCount > 0;
			menuBtn.icon = function(s:Sprite) drawCalendarButtonIcon(s, hasAlert);
		}
	}

	function announceTodayWishlistIfNeeded():Void {
		if (wishTodayAnnounced || shopCalendar == null)
			return;
		var hits = collectTodayWishlistMatches();
		if (hits.length == 0)
			return;
		wishTodayAnnounced = true;
		var first = hits[0];
		var priceStr = formatPrice(first.offer.price, first.offer.currency);
		var extra = hits.length > 1 ? (" (+" + (hits.length - 1) + ")") : "";
		showTrainToast(LocaleText.t("WISHLIST LIVE TODAY: " + first.offer.weaponName + " [" + first.eval.tier + " " + first.eval.score + ", "
			+ priceStr + "]" + extra, "WISHLIST HOY EN TIENDA: " + first.offer.weaponName + " [" + first.eval.tier + " " + first.eval.score + ", "
			+ priceStr + "]" + extra), 0xFFD54F, 6.5, false);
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
			if (!calendarHeroInitialized) {
				var heroInfo = activeHeroAllowedWeapons();
				calendarWin.selectedHero = (heroInfo.name != "" && heroInfo.name != "All") ? heroInfo.name : "";
				calendarHeroInitialized = true;
			}
			refreshTodayAlert();
			refreshCalendarWindow();
		}
		updateFloatingButtons();
	}

	function createInvBuildsButton():Sprite {
		var built = buildAdvisorActionButton(false, function() openBuildsWindow());
		invBuildsTitle = built.title;
		invBuildsSub = built.sub;
		return built.btn;
	}

	function createTrainStatsButton():Sprite {
		var built = buildAdvisorActionButton(true, function() openTrainingWindow());
		trainStatsTitle = built.title;
		trainStatsSub = built.sub;
		return built.btn;
	}

	static function buildAdvisorActionButton(isTraining:Bool, onClick:Void->Void):{btn:Sprite, title:TextField, sub:TextField} {
		var w = 248.0;
		var h = 46.0;
		var accent = isTraining ? 0xFFB74D : 0x4FC3F7;
		var borderCol = 0xFFD54F;

		var btn = new Sprite();
		btn.buttonMode = true;
		btn.mouseChildren = false;

		function drawFrame(hover:Bool):Void {
			var g = btn.graphics;
			g.clear();
			// Drop shadow
			g.beginFill(0x000000, 0.55);
			g.drawRoundRect(2, 3, w, h, 9, 9);
			g.endFill();
			// Main chunky RPG plate
			g.lineStyle(2.5, hover ? 0xFFF59D : borderCol, 0.98);
			g.beginFill(hover ? 0x1E304A : 0x142136, 0.97);
			g.drawRoundRect(0, 0, w, h, 9, 9);
			g.endFill();
			// Top bevel highlight
			g.lineStyle(0);
			g.beginFill(0xFFFFFF, hover ? 0.14 : 0.08);
			g.drawRoundRect(3, 2, w - 6, h * 0.44, 6, 6);
			g.endFill();
			// Left emblem medallion
			g.lineStyle(1.5, accent, 0.95);
			g.beginFill(isTraining ? 0x2F2212 : 0x112B3D, 1.0);
			g.drawRoundRect(8, 7, 32, 32, 7, 7);
			g.endFill();

			// Crisp vector emblem inside medallion
			if (isTraining) {
				// Rising stat bars
				g.lineStyle(0);
				g.beginFill(0xFFB74D, 1.0);
				g.drawRect(14, 27, 4, 7);
				g.beginFill(0xFFD54F, 1.0);
				g.drawRect(20, 21, 4, 13);
				g.beginFill(0x69F0AE, 1.0);
				g.drawRect(26, 15, 4, 19);
				g.endFill();
				g.lineStyle(2, 0xFFF59D, 0.95);
				g.moveTo(31, 13);
				g.lineTo(35, 13);
				g.moveTo(33, 11);
				g.lineTo(33, 15);
			} else {
				// Crossed sword / shield emblem for Builds & Gear
				g.lineStyle(2.2, 0xFFD54F, 1.0);
				g.moveTo(15, 31);
				g.lineTo(32, 14);
				g.moveTo(19, 23);
				g.lineTo(24, 28);
				g.lineStyle(2.0, 0x4FC3F7, 0.95);
				g.moveTo(32, 31);
				g.lineTo(15, 14);
				g.moveTo(28, 23);
				g.lineTo(23, 28);
			}
		}

		drawFrame(false);

		var title = new TextField();
		title.selectable = false;
		title.mouseEnabled = false;
		title.autoSize = TextFieldAutoSize.LEFT;
		title.defaultTextFormat = new TextFormat("_sans", 13, 0xFFFFFF, true);
		title.text = isTraining ? LocaleText.t("Training Stats Guide", "Guia de Stats") : LocaleText.t("Builds & Gear", "Builds y Gear");
		title.x = 48;
		title.y = 6;
		btn.addChild(title);

		var sub = new TextField();
		sub.selectable = false;
		sub.mouseEnabled = false;
		sub.autoSize = TextFieldAutoSize.LEFT;
		sub.defaultTextFormat = new TextFormat("_sans", 10, accent, true);
		sub.text = "";
		sub.x = 48;
		sub.y = 25;
		btn.addChild(sub);

		// Right chevron accent
		var arrow = new TextField();
		arrow.selectable = false;
		arrow.mouseEnabled = false;
		arrow.autoSize = TextFieldAutoSize.LEFT;
		arrow.defaultTextFormat = new TextFormat("_sans", 14, borderCol, true);
		arrow.text = ">";
		arrow.x = w - 20;
		arrow.y = 12;
		btn.addChild(arrow);

		btn.addEventListener(MouseEvent.MOUSE_OVER, function(_:MouseEvent) drawFrame(true));
		btn.addEventListener(MouseEvent.MOUSE_OUT, function(_:MouseEvent) drawFrame(false));
		btn.addEventListener(MouseEvent.CLICK, function(_:MouseEvent) {
			if (onClick != null)
				onClick();
		});
		return {btn: btn, title: title, sub: sub};
	}

	function updateFloatingButtons():Void {
		var anyModal = (buildsWin != null && buildsWin.visible) || (calendarWin != null && calendarWin.visible)
			|| (plannerWin != null && plannerWin.visible) || (trainingWin != null && trainingWin.visible);
		var blocked = anyModal || isPopupOpen();
		var vw = ctx.viewWidth > 0 ? ctx.viewWidth : 1920.0;
		// Unified top-left placement in BOTH Inventory & Training (clear of top ribbon & hero bar)
		var btnX = 18.0;
		var btnY = vw >= 1520.0 ? 24.0 : 84.0;

		if (invBuildsBtn != null) {
			var showInv = inventoryState != null && !blocked;
			invBuildsBtn.visible = showInv;
			if (showInv) {
				var heroInfo = activeHeroAllowedWeapons();
				var tLbl = LocaleText.t("Builds & Gear", "Builds y Gear");
				var sLbl = (heroInfo.name != "All" ? heroInfo.name : "Meta") + " · " + LocaleText.profileName(activeProfile);
				if (invBuildsTitle != null && invBuildsTitle.text != tLbl)
					invBuildsTitle.text = tLbl;
				if (invBuildsSub != null && invBuildsSub.text != sLbl)
					invBuildsSub.text = sLbl;
				invBuildsBtn.x = btnX;
				invBuildsBtn.y = btnY;
			}
		}

		if (trainStatsBtn != null) {
			var showTrain = trainingState != null && !blocked;
			trainStatsBtn.visible = showTrain;
			if (showTrain) {
				var trHero = getTrainingSelectedHeroName();
				var tLbl = LocaleText.t("Training Stats Guide", "Guia de Stats");
				var autoOn = trHero != "" && getAutoTrainProfile(trHero) != "";
				var sLbl = (trHero != "" ? trHero : "Meta") + (autoOn ? LocaleText.t(" · Auto ON", " · Auto-Subir SI") : (" · "
					+ LocaleText.profileName(activeProfile)));
				if (trainStatsTitle != null && trainStatsTitle.text != tLbl)
					trainStatsTitle.text = tLbl;
				if (trainStatsSub != null && trainStatsSub.text != sLbl)
					trainStatsSub.text = sLbl;
				trainStatsBtn.x = btnX;
				trainStatsBtn.y = btnY;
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
		var trHeroNow = getTrainingSelectedHeroName();
		lastObservedTrainHero = trHeroNow;
		if (preferredHero != "") {
			trainingWin.selectedHero = preferredHero;
		} else {
			if (trHeroNow != "")
				trainingWin.selectedHero = trHeroNow;
			else if (trainingWin.selectedHero == "" && db.heroNames.length > 0)
				trainingWin.selectedHero = db.heroNames[0];
		}
		trainingWin.milestoneIdx = 0;
		trainingWin.visible = true;
		updateFloatingButtons();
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
		trainingWin.refresh(ctx, hero, activeProfile, guide, live.level, live.ascension, live.stats, live.earned, isSel, gems, busyMsg, autoProf,
			db.heroNames);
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
		var heroInfo = activeHeroAllowedWeapons();
		lastObservedInvHero = (heroInfo.name != "" && heroInfo.name != "All") ? heroInfo.name : "";
		if (preferredHero != "") {
			buildsWin.selectedHero = preferredHero;
		} else {
			if (lastObservedInvHero != "")
				buildsWin.selectedHero = lastObservedInvHero;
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
		var heroInfo = activeHeroAllowedWeapons();
		lastObservedInvHero = (heroInfo.name != "" && heroInfo.name != "All") ? heroInfo.name : "";
		if (preferredHero != "") {
			plannerWin.selectedHero = preferredHero;
		} else {
			if (lastObservedInvHero != "")
				plannerWin.selectedHero = lastObservedInvHero;
			else if (plannerWin.selectedHero == "" && db.heroNames.length > 0)
				plannerWin.selectedHero = db.heroNames[0];
		}
		plannerWin.page = 0;
		plannerWin.visible = true;
		updateFloatingButtons();
		refreshPlannerWindow();
	}

	function refreshPlannerWindow():Void {
		if (plannerWin == null)
			return;
		var hero = plannerWin.selectedHero != "" ? plannerWin.selectedHero : (db.heroNames.length > 0 ? db.heroNames[0] : "Pyromancer");
		var isLeveling = (activeProfile == Evaluator.PROFILE_LEVELING);
		var heroRes = allowedWeaponsForHeroName(hero);
		var cap = heroLevelCap(heroRes.avatarId);
		var owned = collectInventoryCandidates(heroRes.allowed, heroRes.avatarId, activeProfile, isLeveling);
		var shop = collectShopCandidates(heroRes.allowed, activeProfile, isLeveling, cap.max, cap.cur);
		var plans = isLeveling ? LoadoutPlanner.planLevelingLadder(hero, owned, shop, db,
			plannerWin.invOnly) : LoadoutPlanner.planUltimate(hero, activeProfile, owned, shop, db, plannerWin.invOnly);
		var live = readHeroLiveStats(hero);
		var heroOwned = live.avatar != null;
		var pKey = RatingsDb.normalizeKey(hero) + ":" + activeProfile;
		var preArr = presetsByKey.exists(pKey) ? presetsByKey.get(pKey) : null;
		var preCnt = 0;
		if (preArr != null) {
			for (id in preArr)
				if (id > 0)
					preCnt++;
		}
		var hk = RatingsDb.normalizeKey(hero);
		var aeMode = autoEquipModeByHero.exists(hk) ? autoEquipModeByHero.get(hk) : "";
		var pinMap:Map<String, Bool> = new Map();
		var pinCnt = 0;
		if (autoEquipPinsByHero.exists(hk)) {
			for (p in autoEquipPinsByHero.get(hk)) {
				pinMap.set(p.slot + ":" + p.itemDbId, true);
				pinCnt++;
			}
		}
		var wishCount = collectAllWishlistMatches(null, null).length;
		plannerWin.refresh(ctx, hero, activeProfile, plans, owned.length, shop.length, heroOwned, live.level, preCnt, aeMode, pinMap, pinCnt,
			wishOfferIds, wishCount, db.heroNames);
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
		var cap = heroLevelCap(heroAvatarId);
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
				var holderId:Int = cast item.avatarId;
				if (holderId != 0 && heroAvatarId > 0 && holderId != heroAvatarId)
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

				var ev = evaluator.evaluate(wid, regular, leg, profile, lvl, cap.max, cap.cur);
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

	function collectShopCandidates(allowed:Map<Int, Bool>, profile:String, isLeveling:Bool, heroMaxLevel:Int = 100,
			heroCurLevel:Int = -1):Array<PlannerCandidate> {
		var out:Array<PlannerCandidate> = [];
		if (shopCalendar == null)
			return out;
		for (o in shopCalendar.upcomingOffers) {
			if (allowed != null && !allowed.exists(o.weaponId))
				continue;
			if (!isLeveling && !o.isLegendaryRarity)
				continue;
			var ev = evaluator.evaluate(o.weaponId, o.regularMods, o.legendaryMod, profile, o.level, heroMaxLevel, heroCurLevel);
			var eff = isLeveling ? LoadoutPlanner.levelingEffectiveScore(ev, db, o.weaponId, o.level, o.power, o.isLegendaryRarity,
				false) : LoadoutPlanner.ultimateEffectiveScore(ev, o.level, o.power, o.isLegendaryRarity, false, o.price);
			out.push(new PlannerCandidate("shop:" + o.offerId + ":" + o.weaponId, o.weaponId, o.weaponName, "SHOP", o.dateLabel, o.isToday, o.level,
				o.power, o.price, o.currency, o.isLegendaryRarity, o.rarity, o.regularMods, o.legendaryMod, ev, eff));
		}
		return out;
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
		var petSt = buildPetEquipStatus(hero, activeProfile);
		var conSt = buildConsumablesEquipStatus(hero, activeProfile);
		buildsWin.refresh(ctx, hero, activeProfile, list, familyByWeaponId, db, eqSet, petSt, conSt, db.heroNames);
		fitAndCenterWindow(buildsWin, BuildsWindow.WIN_W, BuildsWindow.WIN_H);
	}

	function buildPetEquipStatus(heroName:String, profile:String):PetEquipStatus {
		var account = ctx.state != null ? ctx.state.account : null;
		if (account == null || account.inventory == null)
			return null;
		var targetHero:OwnedHero = null;
		var hk = RatingsDb.normalizeKey(heroName);
		for (h in account.inventory.heroes) {
			if (RatingsDb.normalizeKey(h.className) == hk) {
				targetHero = h;
				break;
			}
		}
		if (targetHero == null)
			return null;

		var prioIds = if (profile == Evaluator.PROFILE_LEVELING) [3301, 3311, 3302, 3316, 3313, 3314] else if (profile == Evaluator.PROFILE_ULT_TANK) [3313,
			3314, 3303] else [3313, 3314, 3316, 3303, 3302];

		// Check if hero already carries a top recommended pet (index 0 or 1 = #1 pair)
		for (ep in targetHero.pets) {
			var idx = prioIds.indexOf(cast ep.id);
			if (idx >= 0 && idx <= 1) {
				return {
					bestOwnedUid: cast ep.uid,
					bestOwnedName: ep.name,
					alreadyEquipped: true,
					equippedName: ep.name,
					canEquip: false
				};
			}
		}

		// Search all owned pets (storage first, then carried by other heroes) by priority order
		var allOwned:Array<Pet> = [];
		for (p in account.inventory.pets)
			allOwned.push(p);
		for (h in account.inventory.heroes) {
			if (h.id == targetHero.id)
				continue;
			for (p in h.pets)
				allOwned.push(p);
		}
		for (pid in prioIds) {
			// If hero already carries this priority pet, treat as already equipped
			for (ep in targetHero.pets) {
				if ((cast ep.id : Int) == pid) {
					return {
						bestOwnedUid: cast ep.uid,
						bestOwnedName: ep.name,
						alreadyEquipped: true,
						equippedName: ep.name,
						canEquip: false
					};
				}
			}
			for (p in allOwned) {
				if ((cast p.id : Int) == pid) {
					return {
						bestOwnedUid: cast p.uid,
						bestOwnedName: p.name,
						alreadyEquipped: false,
						equippedName: targetHero.pets.length > 0 ? targetHero.pets[0].name : "",
						canEquip: ctx.state.inTown
					};
				}
			}
		}
		return {
			bestOwnedUid: 0,
			bestOwnedName: "",
			alreadyEquipped: false,
			equippedName: targetHero.pets.length > 0 ? targetHero.pets[0].name : "",
			canEquip: false
		};
	}

	function equipRecommendedPet(heroName:String, petUid:Int):Void {
		var account = ctx.state != null ? ctx.state.account : null;
		if (account == null || account.inventory == null || !ctx.state.inTown || petUid <= 0)
			return;
		var targetHero:OwnedHero = null;
		var hk = RatingsDb.normalizeKey(heroName);
		for (h in account.inventory.heroes) {
			if (RatingsDb.normalizeKey(h.className) == hk) {
				targetHero = h;
				break;
			}
		}
		var targetPet:Pet = null;
		for (p in account.inventory.pets) {
			if ((cast p.uid : Int) == petUid) {
				targetPet = p;
				break;
			}
		}
		if (targetPet == null) {
			for (h in account.inventory.heroes) {
				for (p in h.pets) {
					if ((cast p.uid : Int) == petUid) {
						targetPet = p;
						break;
					}
				}
				if (targetPet != null)
					break;
			}
		}
		if (targetHero == null || targetPet == null)
			return;
		var pName = targetPet.name;
		var started = targetHero.equipPet(targetPet, function(ok:Bool) {
			showTrainToast(ok ? LocaleText.t("Equipped pet " + pName + " on " + heroName + "!",
				"Mascota " + pName + " equipada en " + heroName + "!") : LocaleText.t("Could not equip pet.", "No se pudo equipar la mascota."),
				ok ? 0x69F0AE : 0xEF5350, 3.5, false);
			if (buildsWin != null && buildsWin.visible)
				refreshBuildsWindow();
		});
		if (started)
			showTrainToast(LocaleText.t("Equipping " + pName + "...", "Equipando " + pName + "..."), 0x4FC3F7, 8.0, false);
	}

	function getInventoryStacksPicker():{picker:Dynamic, selectedAvatarId:Int} {
		if (inventoryState == null)
			return {picker: null, selectedAvatarId: 0};
		try {
			var inv:Dynamic = Reflect.field(inventoryState, "mUIInventory");
			if (inv == null)
				return {picker: null, selectedAvatarId: 0};
			var picker:Dynamic = Reflect.field(inv, "mStacksWithEquipPicker");
			if (picker == null)
				return {picker: null, selectedAvatarId: 0};
			var selAv:Dynamic = Reflect.getProperty(picker, "selectedAvatarInfo");
			var sid:Int = selAv != null ? Std.int(Reflect.field(selAv, "id")) : 0;
			return {picker: picker, selectedAvatarId: sid};
		} catch (e:Dynamic) {
			logOnce("stacks_picker", "cannot read stacks picker: " + e);
			return {picker: null, selectedAvatarId: 0};
		}
	}

	function findStackableByGmId(gmId:Int):StackableInfo {
		var facade = ctx.core.facade;
		if (gmId <= 0 || facade == null || facade.dbAccountInfo == null || facade.dbAccountInfo.inventoryInfo == null)
			return null;
		try {
			var all:Array<Dynamic> = facade.dbAccountInfo.inventoryInfo.stackables.toArray();
			for (raw in all) {
				if (raw == null)
					continue;
				var info:StackableInfo = cast raw;
				if ((cast info.gmId : Int) == gmId)
					return info;
			}
		} catch (e:Dynamic) {
			logOnce("find_stack", "cannot scan stackables: " + e);
		}
		return null;
	}

	function buildConsumablesEquipStatus(heroName:String, profile:String):ConsumablesEquipStatus {
		var facade = ctx.core.facade;
		if (facade == null || facade.dbAccountInfo == null || facade.dbAccountInfo.inventoryInfo == null)
			return null;
		var live = readHeroLiveStats(heroName);
		if (live.avatar == null)
			return null;
		var inv = facade.dbAccountInfo.inventoryInfo;
		var hk = RatingsDb.normalizeKey(heroName);
		var isManaHeavy = (hk == "PYROMANCER" || hk == "SORCERER" || hk == "GHOST SAMURAI" || hk == "GHOST_SAMURAI" || hk == "DRAGON KNIGHT"
			|| hk == "DRAGON_KNIGHT" || hk == "RANGER");

		var slotLists:Array<Array<{id:Int, name:String, icon:String}>> = if (profile == Evaluator.PROFILE_LEVELING) [
			[
				{id: 70016, name: "Health Shot", icon: "db_itemsCon_health_shot"},
				{id: 70000, name: "Health Potion", icon: "db_itemsCon_health"},
				{id: 70001, name: "Health Keg", icon: "db_itemsCon_health_party"}
			],
			isManaHeavy ? [
				{id: 70017, name: "Mana Shot", icon: "db_itemsCon_mana_shot"},
				{id: 70002, name: "Mana Potion", icon: "db_itemsCon_mana"},
				{id: 70005, name: "Move Speed-Up", icon: "db_itemsCon_speed"}
			] : [
				{id: 70005, name: "Move Speed-Up", icon: "db_itemsCon_speed"},
				{id: 70010, name: "Party Speed-Up", icon: "db_itemsCon_speed_party"},
				{id: 70006, name: "Attack Power", icon: "db_itemsCon_attackPower"}
			]
		] else if (profile == Evaluator.PROFILE_ULT_TANK) [
			[
				{id: 70001, name: "Health Keg", icon: "db_itemsCon_health_party"},
				{id: 70000, name: "Health Potion", icon: "db_itemsCon_health"}
			],
			[
				{id: 70013, name: "Party Defense", icon: "db_itemsCon_defense_party"},
				{id: 70008, name: "Defense-Up", icon: "db_itemsCon_defense"},
				{id: 70002, name: "Mana Potion", icon: "db_itemsCon_mana"}
			]
		] else if (isManaHeavy) [
			[
				{id: 70003, name: "Mana Keg", icon: "db_itemsCon_mana_party"},
				{id: 70002, name: "Mana Potion", icon: "db_itemsCon_mana"},
				{id: 70017, name: "Mana Shot", icon: "db_itemsCon_mana_shot"}
			],
			[
				{id: 70011, name: "Party Atk Power", icon: "db_itemsCon_attackPower_party"},
				{id: 70006, name: "Attack Power", icon: "db_itemsCon_attackPower"},
				{id: 70009, name: "Buster Potion", icon: "db_itemsCon_DBuster"},
				{id: 70000, name: "Health Potion", icon: "db_itemsCon_health"}
			]
		] else [
			[
				{id: 70011, name: "Party Atk Power", icon: "db_itemsCon_attackPower_party"},
				{id: 70006, name: "Attack Power", icon: "db_itemsCon_attackPower"},
				{id: 70007, name: "Attack Speed", icon: "db_itemsCon_attackSpeed"}
			],
			[
				{id: 70014, name: "Buster Keg", icon: "db_itemsCon_DBuster_party"},
				{id: 70009, name: "Buster Potion", icon: "db_itemsCon_DBuster"},
				{id: 70001, name: "Health Keg", icon: "db_itemsCon_health_party"},
				{id: 70000, name: "Health Potion", icon: "db_itemsCon_health"}
			]
		];

		var eqIds:Map<Int, Bool> = new Map();
		try {
			for (st in inv.getEquipedConsumablesOnAvatar(live.avatar)) {
				if (st != null && (cast st.count : Int) > 0)
					eqIds.set(cast st.gmId, true);
			}
		} catch (e:Dynamic) {
			logOnce("read_eq_con", "cannot read equipped consumables: " + e);
		}

		var slots:Array<ConsumableSlotStatus> = [];
		var usedIds:Map<Int, Bool> = new Map();
		var eqCount = 0;
		var missingInStock = false;

		for (opts in slotLists) {
			var chosen:ConsumableSlotStatus = null;
			// Prefer already equipped option from this slot's priority list
			for (opt in opts) {
				if (usedIds.exists(opt.id))
					continue;
				if (eqIds.exists(opt.id)) {
					var stInfo = findStackableByGmId(opt.id);
					var cnt:Int = stInfo != null ? cast stInfo.count : 0;
					chosen = {gmId: opt.id, name: opt.name, icon: opt.icon, stockCount: cnt, equipped: true};
					break;
				}
			}
			// Otherwise pick highest-priority option the player owns in stock
			if (chosen == null) {
				for (opt in opts) {
					if (usedIds.exists(opt.id))
						continue;
					var stInfo = findStackableByGmId(opt.id);
					var cnt:Int = stInfo != null ? cast stInfo.count : 0;
					if (cnt > 0) {
						chosen = {gmId: opt.id, name: opt.name, icon: opt.icon, stockCount: cnt, equipped: false};
						break;
					}
				}
			}
			// Otherwise show top ideal recommendation with 0 stock
			if (chosen == null) {
				var def = opts[0];
				chosen = {gmId: def.id, name: def.name, icon: def.icon, stockCount: 0, equipped: false};
			}
			usedIds.set(chosen.gmId, true);
			if (chosen.equipped)
				eqCount++;
			else if (chosen.stockCount > 0)
				missingInStock = true;
			slots.push(chosen);
		}

		var pk = getInventoryStacksPicker();
		var canEquipNow = (pk.picker != null && pk.selectedAvatarId == (cast live.avatar.id : Int));
		return {
			slots: slots,
			allEquipped: eqCount >= slots.length,
			hasMissingInStock: missingInStock,
			canEquipNow: canEquipNow,
			heroOwned: true
		};
	}

	function equipRecommendedConsumables(heroName:String, gmIds:Array<Int>):Void {
		var facade = ctx.core.facade;
		if (facade == null || facade.dbAccountInfo == null || facade.dbAccountInfo.inventoryInfo == null || gmIds == null)
			return;
		var live = readHeroLiveStats(heroName);
		if (live.avatar == null)
			return;
		var pk = getInventoryStacksPicker();
		if (pk.picker == null || pk.selectedAvatarId != (cast live.avatar.id : Int)) {
			showTrainToast(LocaleText.t("Open Inventory with " + heroName + " selected to equip potions.",
				"Abri el Inventario con " + heroName + " seleccionado para equipar pociones."), 0xFFB74D, 4.0, false);
			return;
		}
		var inv = facade.dbAccountInfo.inventoryInfo;
		var eqIds:Map<Int, Bool> = new Map();
		try {
			for (st in inv.getEquipedConsumablesOnAvatar(live.avatar)) {
				if (st != null && (cast st.count : Int) > 0)
					eqIds.set(cast st.gmId, true);
			}
		} catch (e:Dynamic) {
			logOnce("eq_con_check", "cannot inspect equipped consumables: " + e);
		}

		var toEquip:Array<{slot:Int, info:StackableInfo}> = [];
		for (i in 0...gmIds.length) {
			if (i >= 2)
				break;
			var gid = gmIds[i];
			if (gid <= 0 || eqIds.exists(gid))
				continue;
			var stInfo = findStackableByGmId(gid);
			if (stInfo != null && (cast stInfo.count : Int) > 0)
				toEquip.push({slot: i, info: stInfo});
		}
		if (toEquip.length == 0) {
			showTrainToast(LocaleText.t("Recommended potions are already equipped (or out of stock).",
				"Las pociones recomendadas ya estan equipadas (o sin stock)."), 0x81C784, 3.0, false);
			return;
		}

		var picker = pk.picker;
		var fn = Reflect.field(picker, "equipPotionOnCurrentAvatar");
		if (fn == null) {
			showTrainToast(LocaleText.t("Could not access potion equipper.", "No se pudo acceder al equipador de pociones."), 0xEF5350, 3.5, false);
			return;
		}

		var equippedCnt = 0;
		var step:Int->Void = null;
		step = function(idx:Int):Void {
			if (idx >= toEquip.length) {
				showTrainToast(equippedCnt > 0 ? LocaleText.t("Equipped " + equippedCnt + " potion(s) on " + heroName + "!",
					"Equipadas " + equippedCnt + " pocion(es) en " + heroName + "!") : LocaleText.t("Could not equip potions.",
					"No se pudieron equipar las pociones."), equippedCnt > 0 ? 0x69F0AE : 0xFFB74D, 3.5, false);
				if (buildsWin != null && buildsWin.visible)
					refreshBuildsWindow();
				return;
			}
			var item = toEquip[idx];
			try {
				var started:Bool = Reflect.callMethod(picker, fn, [item.info, item.slot, null, function() {
					equippedCnt++;
					step(idx + 1);
				}, function() {
					ctx.log("equipPotionOnCurrentAvatar failed for slot " + item.slot);
					step(idx + 1);
				}]);
				if (!started)
					step(idx + 1);
			} catch (e:Dynamic) {
				ctx.log("equipPotionOnCurrentAvatar error: " + e);
				step(idx + 1);
			}
		};
		showTrainToast(LocaleText.t("Equipping potions on " + heroName + "...", "Equipando pociones en " + heroName + "..."), 0x4FC3F7, 8.0, false);
		step(0);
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

	function refreshCalendarWindow():Void {
		if (calendarWin == null || shopCalendar == null)
			return;
		var activeHero = activeHeroAllowedWeapons();
		var selHero = calendarWin.selectedHero;
		var allowed:Map<Int, Bool> = null;
		var targetAvatarId = 0;
		if (selHero != "") {
			var res = allowedWeaponsForHeroName(selHero);
			allowed = res.allowed;
			targetAvatarId = res.avatarId;
		}
		var cap = targetAvatarId > 0 ? heroLevelCap(targetAvatarId) : {cur: -1, max: 100};
		var eqMaps = buildEquippedScoreMaps(targetAvatarId);
		var list = shopCalendar.queryUpcoming(evaluator, activeProfile, allowed, calendarWin.filterWeaponId, calendarWin.rarityFilter,
			calendarWin.upgradesOnly, eqMaps.scores, eqMaps.powers, cap.max, cap.cur, calendarWin.todayOnly);
		var wishMatches = collectAllWishlistMatches(eqMaps.scores, eqMaps.powers);
		if (calendarWin.wishlistOnly) {
			list = wishMatches;
		}
		var availWeapons = shopCalendar.weaponIdsForFilter(allowed, calendarWin.rarityFilter, db);
		var wepLabel = calendarWin.filterWeaponId > 0
			&& familyByWeaponId.exists(calendarWin.filterWeaponId) ? familyByWeaponId.get(calendarWin.filterWeaponId) : "";
		var selRule = calendarWin.filterWeaponId > 0 ? db.getWeapon(calendarWin.filterWeaponId) : null;
		var playerGold:Int = (ctx.state != null && ctx.state.account != null) ? cast ctx.state.account.coins : 0;
		var playerGems:Int = (ctx.state != null && ctx.state.account != null) ? cast ctx.state.account.gems : 0;
		calendarWin.refresh(ctx, list, activeHero.name != "All" ? activeHero.name : "", db.heroNames, availWeapons, wepLabel, activeProfile,
			notableTodayCount, selRule, wishOfferIds, watchedWeaponIds, wishMatches.length, cap.max, playerGold, playerGems);
		fitAndCenterWindow(calendarWin, CalendarWindow.WIN_W, CalendarWindow.WIN_H);
	}

	// =========================================================================
	// Presets, 1-Click Equip Queue, and Auto-Equip (Auto 0-100 + Pinned Plan)
	// =========================================================================

	function loadPresetsPrefs():Void {
		presetsByKey = new Map();
		var raw:Dynamic = ctx.load("loadouts");
		if (raw == null)
			return;
		var mapObj:Dynamic = Reflect.field(raw, "presets");
		if (mapObj == null)
			return;
		for (k in Reflect.fields(mapObj)) {
			var arr:Dynamic = Reflect.field(mapObj, k);
			if (arr == null || !Std.isOfType(arr, Array))
				continue;
			var ids:Array<Int> = [];
			var rawArr:Array<Dynamic> = cast arr;
			for (v in rawArr)
				ids.push(Std.int(v));
			if (ids.length > 0)
				presetsByKey.set(k, ids);
		}
	}

	function savePresetsPrefs():Void {
		var mapObj:Dynamic = {};
		for (k in presetsByKey.keys())
			Reflect.setField(mapObj, k, presetsByKey.get(k));
		ctx.save("loadouts", {schema: 1, presets: mapObj});
	}

	function saveHeroPreset(heroName:String, profile:String):Void {
		var live = readHeroLiveStats(heroName);
		if (live.avatar == null)
			return;
		var avId:Int = cast live.avatar.id;
		var facade = ctx.core.facade;
		if (facade == null || facade.dbAccountInfo == null || facade.dbAccountInfo.inventoryInfo == null)
			return;
		var ids = [0, 0, 0];
		var count = 0;
		try {
			var items = facade.dbAccountInfo.inventoryInfo.getEquipedItemsOnAvatar(cast avId);
			for (it in items) {
				if (it == null || it.gmWeaponItem == null)
					continue;
				var sl:Int = cast it.avatarSlot;
				if (sl >= 0 && sl < 3) {
					ids[sl] = cast it.databaseId;
					count++;
				}
			}
		} catch (e:Dynamic) {
			logOnce("save_preset", "cannot read equipped items for preset: " + e);
		}
		if (count == 0) {
			showTrainToast(LocaleText.t("No equipped weapons found to save.", "No hay armas equipadas para guardar."), 0xFFB74D, 3.0, false);
			return;
		}
		var pKey = RatingsDb.normalizeKey(heroName) + ":" + profile;
		presetsByKey.set(pKey, ids);
		savePresetsPrefs();
		showTrainToast(LocaleText.t("Preset saved! " + heroName + " · " + LocaleText.profileName(profile) + " (" + count + "/3)",
			"Preset guardado! " + heroName + " · " + LocaleText.profileName(profile) + " (" + count + "/3)"), 0x69F0AE, 3.5, false);
		if (plannerWin != null && plannerWin.visible)
			refreshPlannerWindow();
	}

	function loadHeroPreset(heroName:String, profile:String):Void {
		var pKey = RatingsDb.normalizeKey(heroName) + ":" + profile;
		if (!presetsByKey.exists(pKey))
			return;
		queueEquipTrio(heroName, presetsByKey.get(pKey));
	}

	function findOwnedItemByDbId(dbId:Int):ItemInfo {
		var facade = ctx.core.facade;
		if (dbId <= 0 || facade == null || facade.dbAccountInfo == null || facade.dbAccountInfo.inventoryInfo == null)
			return null;
		try {
			var raw:Dynamic = facade.dbAccountInfo.inventoryInfo.items.itemFor(dbId);
			return Std.isOfType(raw, ItemInfo) ? cast raw : null;
		} catch (e:Dynamic) {
			logOnce("find_item_db", "cannot look up item " + dbId + ": " + e);
		}
		return null;
	}

	function queueEquipTrio(heroName:String, itemDbIds:Array<Int>):Void {
		if (itemDbIds == null || itemDbIds.length == 0)
			return;
		var live = readHeroLiveStats(heroName);
		var av = live.avatar;
		var facade = ctx.core.facade;
		if (av == null || facade == null || facade.dbAccountInfo == null || facade.dbAccountInfo.inventoryInfo == null)
			return;
		var avId:Int = cast av.id;
		var added = 0;
		var skipped = 0;
		for (slot in 0...itemDbIds.length) {
			if (slot >= 3)
				break;
			var dbId = itemDbIds[slot];
			if (dbId <= 0)
				continue;
			var it = findOwnedItemByDbId(dbId);
			if (it == null || it.gmWeaponItem == null) {
				skipped++;
				continue;
			}
			var holder:Int = cast it.avatarId;
			if (holder != 0 && holder != avId) {
				skipped++;
				continue;
			}
			if ((cast it.requiredLevel : Int) > live.level) {
				skipped++;
				continue;
			}
			if (holder == avId && (cast it.avatarSlot : Int) == slot)
				continue;
			var wid:Int = cast it.gmWeaponItem.Id;
			var wLbl = familyByWeaponId.exists(wid) ? familyByWeaponId.get(wid) : ("Weapon #" + wid);
			equipQueue.push({
				avatarId: avId,
				heroName: heroName,
				slot: slot,
				itemDbId: dbId,
				weaponLabel: wLbl,
				fromAuto: false
			});
			added++;
		}
		if (added == 0) {
			var msg = skipped > 0 ? LocaleText.t("Could not equip: weapons missing, too high level, or worn by another hero.",
				"No se pudo equipar: armas faltantes, nivel muy alto o usadas por otro heroe.") : LocaleText.t("Already equipped!",
				"Ya tenes estas armas equipadas!");
			showTrainToast(msg, skipped > 0 ? 0xFFB74D : 0x66BB6A, 3.5, false);
			return;
		}
		equipLastSuccessCount = 0;
		showTrainToast(LocaleText.t("Equipping " + added + " weapon(s) on " + heroName + "...",
			"Equipando " + added + " arma(s) en " + heroName + "..."), 0x4FC3F7, 12.0, false);
	}

	function tickEquipQueue():Void {
		if (!equipActive && equipQueue.length == 0)
			return;
		var now = haxe.Timer.stamp();
		if (equipActive) {
			if (now - equipStartedAt > 12.0) {
				ctx.log("equip queue timed out");
				equipActive = false;
			}
			return;
		}
		var next = equipQueue.shift();
		if (next == null)
			return;
		var facade = ctx.core.facade;
		if (facade == null || facade.dbAccountInfo == null || facade.dbAccountInfo.inventoryInfo == null)
			return;
		equipActive = true;
		equipStartedAt = now;
		var slotLbl = ["J", "K", "L"][next.slot];
		ctx.log("equip: avatar=" + next.avatarId + " item=" + next.itemDbId + " slot=" + next.slot + " (" + next.weaponLabel + ")");
		try {
			facade.dbAccountInfo.inventoryInfo.equipItemOnAvatar(cast next.avatarId, cast next.itemDbId, cast next.slot, function() {
				equipActive = false;
				equipLastSuccessCount++;
				equippedCacheFrame = new Map();
				bestCacheFrame = -1;
				if (next.fromAuto) {
					showTrainToast("Auto-Equip " + next.heroName + " [" + slotLbl + "]: " + next.weaponLabel, 0x69F0AE, 4.0, false);
				} else if (equipQueue.length == 0) {
					showTrainToast(LocaleText.t("Build equipped on " + next.heroName + "! (" + equipLastSuccessCount + " swapped)",
						"Build equipada en " + next.heroName + "! (" + equipLastSuccessCount + " cambiadas)"), 0x69F0AE, 4.0, false);
					if (plannerWin != null && plannerWin.visible)
						refreshPlannerWindow();
					if (buildsWin != null && buildsWin.visible)
						refreshBuildsWindow();
				}
			}, function() {
				equipActive = false;
				ctx.log("equip rejected by server for item " + next.itemDbId);
				if (!next.fromAuto && equipQueue.length == 0) {
					showTrainToast(LocaleText.t("Server rejected weapon equip.", "El servidor rechazo el cambio de arma."), 0xEF5350, 4.0, false);
					if (plannerWin != null && plannerWin.visible)
						refreshPlannerWindow();
				}
			});
		} catch (e:Dynamic) {
			equipActive = false;
			ctx.log("equip exception: " + e);
		}
	}

	function loadAutoEquipPrefs():Void {
		autoEquipModeByHero = new Map();
		autoEquipPinsByHero = new Map();
		autoEquipCount = 0;
		var raw:Dynamic = ctx.load("auto_equip");
		if (raw == null)
			return;
		var modesObj:Dynamic = Reflect.field(raw, "modes");
		if (modesObj != null) {
			for (k in Reflect.fields(modesObj)) {
				var v = Std.string(Reflect.field(modesObj, k));
				if (v == "auto" || v == "hybrid" || v == "manual") {
					var nk = RatingsDb.normalizeKey(k);
					autoEquipModeByHero.set(nk, v);
					autoEquipCount++;
				}
			}
		}
		var pinsObj:Dynamic = Reflect.field(raw, "pins");
		if (pinsObj != null) {
			for (k in Reflect.fields(pinsObj)) {
				var arr:Dynamic = Reflect.field(pinsObj, k);
				if (arr == null || !Std.isOfType(arr, Array))
					continue;
				var list:Array<{slot:Int, itemDbId:Int, level:Int}> = [];
				var rawList:Array<Dynamic> = cast arr;
				for (p in rawList) {
					if (p == null)
						continue;
					var sl = Std.int(Reflect.field(p, "slot"));
					var id = Std.int(Reflect.field(p, "id"));
					var lv = Std.int(Reflect.field(p, "lvl"));
					if (sl >= 0 && sl < 3 && id > 0)
						list.push({slot: sl, itemDbId: id, level: lv});
				}
				if (list.length > 0)
					autoEquipPinsByHero.set(RatingsDb.normalizeKey(k), list);
			}
		}
	}

	function saveAutoEquipPrefs():Void {
		var modesObj:Dynamic = {};
		for (k in autoEquipModeByHero.keys())
			Reflect.setField(modesObj, k, autoEquipModeByHero.get(k));
		var pinsObj:Dynamic = {};
		for (k in autoEquipPinsByHero.keys()) {
			var arr:Array<Dynamic> = [];
			for (p in autoEquipPinsByHero.get(k))
				arr.push({slot: p.slot, id: p.itemDbId, lvl: p.level});
			if (arr.length > 0)
				Reflect.setField(pinsObj, k, arr);
		}
		ctx.save("auto_equip", {schema: 1, modes: modesObj, pins: pinsObj});
	}

	function setHeroAutoEquipMode(heroName:String, next:String):Void {
		var hk = RatingsDb.normalizeKey(heroName);
		if (next == null || next == "")
			autoEquipModeByHero.remove(hk);
		else
			autoEquipModeByHero.set(hk, next);
		autoEquipCount = 0;
		for (_ in autoEquipModeByHero.keys())
			autoEquipCount++;
		saveAutoEquipPrefs();
		var lbl = switch (next) {
			case "auto": LocaleText.t("Auto-Equip AUTO (0-100) enabled for " + heroName, "Auto-Equip AUTO (0-100) activado para " + heroName);
			case "hybrid": LocaleText.t("Auto-Equip PLAN + AUTO enabled for " + heroName, "Auto-Equip PLAN + AUTO activado para " + heroName);
			case "manual": LocaleText.t("Auto-Equip PIN PLAN ONLY enabled for " + heroName, "Auto-Equip SOLO PINS activado para " + heroName);
			default: LocaleText.t("Auto-Equip disabled for " + heroName, "Auto-Equip desactivado para " + heroName);
		};
		showTrainToast(lbl, next == "" ? 0x90A4AE : 0x69F0AE, 3.5, false);
		if (plannerWin != null && plannerWin.visible)
			refreshPlannerWindow();
	}

	function toggleHeroPin(heroName:String, slot:Int, itemDbId:Int, level:Int):Void {
		var hk = RatingsDb.normalizeKey(heroName);
		var list = autoEquipPinsByHero.exists(hk) ? autoEquipPinsByHero.get(hk) : [];
		var removed = false;
		var i = list.length - 1;
		while (i >= 0) {
			if (list[i].slot == slot && list[i].itemDbId == itemDbId) {
				list.splice(i, 1);
				removed = true;
			}
			i--;
		}
		if (!removed) {
			// Replace any existing pin on the same slot & exact same level
			var j = list.length - 1;
			while (j >= 0) {
				if (list[j].slot == slot && list[j].level == level)
					list.splice(j, 1);
				j--;
			}
			list.push({slot: slot, itemDbId: itemDbId, level: level});
		}
		if (list.length == 0)
			autoEquipPinsByHero.remove(hk);
		else
			autoEquipPinsByHero.set(hk, list);
		saveAutoEquipPrefs();
		if (plannerWin != null && plannerWin.visible)
			refreshPlannerWindow();
	}

	function clearHeroPins(heroName:String):Void {
		autoEquipPinsByHero.remove(RatingsDb.normalizeKey(heroName));
		saveAutoEquipPrefs();
		showTrainToast(LocaleText.t("Cleared pinned Auto-Equip plan for " + heroName, "Pins de Auto-Equip borrados para " + heroName), 0x90A4AE,
			3.0, false);
		if (plannerWin != null && plannerWin.visible)
			refreshPlannerWindow();
	}

	function tickAutoEquip():Void {
		tickEquipQueue();
		if (autoEquipCount == 0 || equipActive || equipQueue.length > 0)
			return;
		var now = haxe.Timer.stamp();
		if (now < autoEquipTickAt)
			return;
		autoEquipTickAt = now + 1.0;

		// Pause while player is manually managing Inventory or Training
		if (inventoryState != null || trainingState != null || pendingStatApply != null)
			return;

		var facade = ctx.core.facade;
		if (facade == null || facade.dbAccountInfo == null || facade.dbAccountInfo.inventoryInfo == null)
			return;

		// Refresh account info on dungeon level-up if auto-train isn't already doing it
		var activeAv = facade.dbAccountInfo.activeAvatarInfo;
		if (activeAv != null && liveDungeonHero != null && liveDungeonHero.local && liveDungeonHero.classId == activeAv.avatarType) {
			var liveLv:Int = cast liveDungeonHero.level;
			var cloutLv:Int = cast activeAv.cloutLevel;
			if (liveLv > cloutLv && now >= autoRefreshAt) {
				autoRefreshAt = now + 10.0;
				try
					facade.dbAccountInfo.getUsersFullAccountInfo()
				catch (e:Dynamic)
					logOnce("auto_eq_refresh", "cannot refresh account on level-up: " + e);
			}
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
				var hk = RatingsDb.normalizeKey(heroName);
				if (!autoEquipModeByHero.exists(hk))
					continue;
				var mode = autoEquipModeByHero.get(hk);
				var avId:Int = cast av.id;
				var curLevel:Int = cast av.cloutLevel;
				if (liveDungeonHero != null && liveDungeonHero.local && liveDungeonHero.classId == av.avatarType) {
					var dlv:Int = cast liveDungeonHero.level;
					if (dlv > curLevel)
						curLevel = dlv;
				}
				if (curLevel <= 0)
					continue;

				// Current equipped item per slot (0..2)
				var eqBySlot:Array<ItemInfo> = [null, null, null];
				for (eqIt in facade.dbAccountInfo.inventoryInfo.getEquipedItemsOnAvatar(av.id)) {
					if (eqIt == null || eqIt.gmWeaponItem == null)
						continue;
					var sl:Int = cast eqIt.avatarSlot;
					if (sl >= 0 && sl < 3)
						eqBySlot[sl] = eqIt;
				}

				// 1) Check pinned plan first ("manual" or "hybrid")
				var pinnedSlotHandled = [false, false, false];
				if ((mode == "manual" || mode == "hybrid") && autoEquipPinsByHero.exists(hk)) {
					var pins = autoEquipPinsByHero.get(hk);
					for (sl in 0...3) {
						var bestPin:{slot:Int, itemDbId:Int, level:Int} = null;
						for (p in pins) {
							if (p.slot != sl || p.level > curLevel)
								continue;
							if (bestPin == null || p.level > bestPin.level)
								bestPin = p;
						}
						if (bestPin == null)
							continue;
						pinnedSlotHandled[sl] = true;
						var curIt = eqBySlot[sl];
						if (curIt != null && (cast curIt.databaseId : Int) == bestPin.itemDbId)
							continue;
						if (curIt != null && (cast curIt.requiredLevel : Int) > bestPin.level && (cast curIt.requiredLevel : Int) <= curLevel)
							continue;
						var tgtIt = findOwnedItemByDbId(bestPin.itemDbId);
						if (tgtIt == null || tgtIt.gmWeaponItem == null)
							continue;
						var holder:Int = cast tgtIt.avatarId;
						if (holder != 0 && holder != avId)
							continue;
						if ((cast tgtIt.requiredLevel : Int) > curLevel)
							continue;
						var dKey = avId + ":" + sl + ":" + bestPin.itemDbId;
						if (autoEquipDedupe.exists(dKey) && now < autoEquipDedupe.get(dKey))
							continue;
						autoEquipDedupe.set(dKey, now + 30.0);
						var wid:Int = cast tgtIt.gmWeaponItem.Id;
						var wLbl = (familyByWeaponId.exists(wid) ? familyByWeaponId.get(wid) : ("Weapon #" + wid)) + " Nv."
							+ Std.int(tgtIt.requiredLevel);
						equipQueue.push({
							avatarId: avId,
							heroName: heroName,
							slot: sl,
							itemDbId: bestPin.itemDbId,
							weaponLabel: wLbl,
							fromAuto: true
						});
						return;
					}
				}

				// 2) Auto 0-100 Evaluator mode ("auto" or unpinned slots in "hybrid")
				if (mode == "auto" || mode == "hybrid") {
					var heroRes = allowedWeaponsForHeroName(heroName);
					var prof = curLevel < 100 ? Evaluator.PROFILE_LEVELING : activeProfile;
					var isLev = (prof == Evaluator.PROFILE_LEVELING);
					var allOwned = collectInventoryCandidates(heroRes.allowed, avId, prof, isLev);
					var eligible:Array<PlannerCandidate> = [];
					for (c in allOwned) {
						if (c.level <= curLevel)
							eligible.push(c);
					}
					if (eligible.length == 0)
						continue;
					var plans = isLev ? LoadoutPlanner.planUltimate(heroName, prof, eligible, [], db, true) : LoadoutPlanner.planUltimate(heroName,
						prof, eligible, [], db, true);
					if (plans.length == 0 || plans[0].slots.length == 0)
						continue;
					var idealSlots = plans[0].slots;
					// Track currently equipped dbIds so we don't shuffle an already-equipped weapon between slots needlessly
					var alreadyEq:Map<Int, Bool> = new Map();
					for (ei in eqBySlot)
						if (ei != null)
							alreadyEq.set(cast ei.databaseId, true);

					for (sl in 0...3) {
						if (pinnedSlotHandled[sl] || sl >= idealSlots.length)
							continue;
						var cand = idealSlots[sl];
						var candDbId = Std.parseInt(cand.uid.substr(4));
						if (candDbId == null || candDbId <= 0 || alreadyEq.exists(candDbId))
							continue;
						var curIt = eqBySlot[sl];
						var shouldUpgrade = false;
						if (curIt == null) {
							shouldUpgrade = true;
						} else {
							var curLv:Int = cast curIt.requiredLevel;
							var curPwr:Int = cast curIt.power;
							if (cand.level > curLv && (cand.power > curPwr * 1.05 || cand.eval.score >= 60))
								shouldUpgrade = true;
						}
						if (!shouldUpgrade)
							continue;
						var dKey = avId + ":" + sl + ":" + candDbId;
						if (autoEquipDedupe.exists(dKey) && now < autoEquipDedupe.get(dKey))
							continue;
						autoEquipDedupe.set(dKey, now + 30.0);
						equipQueue.push({
							avatarId: avId,
							heroName: heroName,
							slot: sl,
							itemDbId: candDbId,
							weaponLabel: cand.weaponName + " Nv." + cand.level,
							fromAuto: true
						});
						return;
					}
				}
			}
		} catch (e:Dynamic) {
			logOnce("auto_equip_tick", "auto-equip tick error: " + e);
		}
	}

	// =========================================================================
	// Shop Wishlist & Calendar Reminder Export (Clipboard + .txt + .ics)
	// =========================================================================

	function loadWishlistPrefs():Void {
		wishOfferIds = new Map();
		watchedWeaponIds = new Map();
		var raw:Dynamic = ctx.load("wishlist");
		if (raw == null)
			return;
		var oArr:Dynamic = Reflect.field(raw, "offers");
		if (oArr != null && Std.isOfType(oArr, Array)) {
			for (v in (cast oArr : Array<Dynamic>)) {
				var id = Std.int(v);
				if (id > 0)
					wishOfferIds.set(id, true);
			}
		}
		var wArr:Dynamic = Reflect.field(raw, "weapons");
		if (wArr != null && Std.isOfType(wArr, Array)) {
			for (v in (cast wArr : Array<Dynamic>)) {
				var id = Std.int(v);
				if (id > 0)
					watchedWeaponIds.set(id, true);
			}
		}
	}

	function saveWishlistPrefs():Void {
		var oArr = [for (k in wishOfferIds.keys()) k];
		var wArr = [for (k in watchedWeaponIds.keys()) k];
		ctx.save("wishlist", {schema: 1, offers: oArr, weapons: wArr});
	}

	function toggleWishOffer(offerId:Int):Void {
		if (offerId <= 0)
			return;
		var added = !wishOfferIds.exists(offerId);
		if (added)
			wishOfferIds.set(offerId, true);
		else
			wishOfferIds.remove(offerId);
		saveWishlistPrefs();
		refreshTodayAlert();
		if (calendarWin != null && calendarWin.visible)
			refreshCalendarWindow();
		if (plannerWin != null && plannerWin.visible)
			refreshPlannerWindow();
		showTrainToast(added ? LocaleText.t("Added offer to Wishlist!", "Oferta anadida a tu Wishlist!") : LocaleText.t("Removed offer from Wishlist.",
			"Oferta quitada de tu Wishlist."), added ? 0xFFD54F : 0x90A4AE, 2.5, false);
	}

	function addOffersToWishlist(offerIds:Array<Int>):Void {
		if (offerIds == null || offerIds.length == 0)
			return;
		var added = 0;
		for (oid in offerIds) {
			if (oid > 0 && !wishOfferIds.exists(oid)) {
				wishOfferIds.set(oid, true);
				added++;
			}
		}
		if (added == 0) {
			showTrainToast(LocaleText.t("All recommended shop items are already in your Wishlist.",
				"Todas las ofertas recomendadas ya estan en tu Wishlist."), 0x81C784, 3.0, false);
			return;
		}
		saveWishlistPrefs();
		refreshTodayAlert();
		if (calendarWin != null && calendarWin.visible)
			refreshCalendarWindow();
		if (plannerWin != null && plannerWin.visible)
			refreshPlannerWindow();
		showTrainToast(LocaleText.t("Added " + added + " shop offer(s) to your Wishlist!",
			"Anadidas " + added + " oferta(s) de tienda a tu Wishlist!"), 0xFFD54F, 3.5, false);
	}

	function openWishlistCalendar():Void {
		if (calendarWin == null)
			return;
		if (buildsWin != null)
			buildsWin.visible = false;
		if (plannerWin != null)
			plannerWin.visible = false;
		if (trainingWin != null)
			trainingWin.visible = false;
		calendarWin.wishlistOnly = true;
		calendarWin.todayOnly = false;
		calendarWin.selectedHero = "";
		calendarWin.filterWeaponId = 0;
		calendarWin.page = 0;
		calendarWin.visible = true;
		updateFloatingButtons();
		refreshCalendarWindow();
	}

	function toggleWatchWeapon(weaponId:Int):Void {
		if (weaponId <= 0)
			return;
		if (watchedWeaponIds.exists(weaponId))
			watchedWeaponIds.remove(weaponId);
		else
			watchedWeaponIds.set(weaponId, true);
		saveWishlistPrefs();
		refreshTodayAlert();
		if (calendarWin != null && calendarWin.visible)
			refreshCalendarWindow();
	}

	function collectAllWishlistMatches(eqScores:Map<Int, Int>, eqPowers:Map<Int, Int>):Array<ScoredOffer> {
		var out:Array<ScoredOffer> = [];
		if (shopCalendar == null)
			return out;
		for (o in shopCalendar.upcomingOffers) {
			var isBookmarked = wishOfferIds.exists(o.offerId);
			var isWatched = watchedWeaponIds.exists(o.weaponId);
			if (!isBookmarked && !isWatched)
				continue;
			var wCap = heroLevelCap(findHeroForWeapon(o.weaponId));
			var ev = evaluator.evaluate(o.weaponId, o.regularMods, o.legendaryMod, activeProfile, o.level, wCap.max, wCap.cur);
			if (!isBookmarked && ev.score < 75)
				continue;
			var sc = new ScoredOffer(o, ev);
			if (eqScores != null && eqScores.exists(o.weaponId)) {
				var diff = ev.score - eqScores.get(o.weaponId);
				if (diff > 0) {
					sc.vsEquippedLabel = "+" + diff;
					sc.isUpgradeVsEquipped = true;
				} else if (diff < 0) {
					sc.vsEquippedLabel = Std.string(diff);
				} else {
					sc.vsEquippedLabel = "=";
				}
			} else {
				sc.vsEquippedLabel = "-";
			}
			out.push(sc);
		}
		out.sort(function(a, b) return a.offer.startTimeMs < b.offer.startTimeMs ? -1 : (a.offer.startTimeMs > b.offer.startTimeMs ? 1 : b.eval.score - a.eval.score));
		return out;
	}

	function collectTodayWishlistMatches():Array<ScoredOffer> {
		var out:Array<ScoredOffer> = [];
		for (sc in collectAllWishlistMatches(null, null)) {
			if (sc.offer.isToday)
				out.push(sc);
		}
		return out;
	}

	function exportWishlistReminders():Void {
		if (shopCalendar == null)
			return;
		var heroInfo = activeHeroAllowedWeapons();
		var eqMaps = buildEquippedScoreMaps(heroInfo.avatarId);
		var list = collectAllWishlistMatches(eqMaps.scores, eqMaps.powers);
		var usedFallback = false;
		if (list.length == 0) {
			// If Wishlist is empty, copy top 15 visible offers sorted chronologically by date
			var selHero = calendarWin != null ? calendarWin.selectedHero : "";
			var allowed:Map<Int, Bool> = null;
			var cap = {cur: -1, max: 100};
			if (selHero != "") {
				var res = allowedWeaponsForHeroName(selHero);
				allowed = res.allowed;
				cap = heroLevelCap(res.avatarId);
			}
			var vis = shopCalendar.queryUpcoming(evaluator, activeProfile, allowed, calendarWin != null ? calendarWin.filterWeaponId : 0,
				calendarWin != null ? calendarWin.rarityFilter : "LEGENDARY", calendarWin != null ? calendarWin.upgradesOnly : false,
				eqMaps.scores, eqMaps.powers, cap.max, cap.cur, calendarWin != null ? calendarWin.todayOnly : false);
			var capN = vis.length > 15 ? 15 : vis.length;
			for (i in 0...capN)
				list.push(vis[i]);
			list.sort(function(a, b) return a.offer.startTimeMs < b.offer.startTimeMs ? -1 : (a.offer.startTimeMs > b.offer.startTimeMs ? 1 : 0));
			usedFallback = true;
		}
		if (list.length == 0) {
			showTrainToast(LocaleText.t("No upcoming offers to copy.", "No hay ofertas proximas para copiar."), 0xFFB74D, 3.5, false);
			return;
		}

		var txtLines:Array<String> = [];
		txtLines.push(LocaleText.t("=== DRH SHOP REMINDERS (Build & Gear Advisor · " + LocaleText.profileName(activeProfile) + ") ===",
			"=== RECORDATORIOS TIENDA DRH (Build & Gear Advisor · " + LocaleText.profileName(activeProfile) + ") ==="));
		if (usedFallback) {
			txtLines.push(LocaleText.t("(Top " + list.length + " filtered offers — click '+' on offers to build a custom Wishlist)",
				"(Top " + list.length + " ofertas filtradas — toca '+' en ofertas para armar tu Wishlist)"));
		}

		var sumGold = 0;
		var sumGems = 0;
		var seenOffer:Map<Int, Bool> = new Map();
		for (sc in list) {
			var o = sc.offer;
			var ev = sc.eval;
			var d = Date.fromTime(o.startTimeMs);
			var dd = pad2(d.getDate());
			var mm = pad2(d.getMonth() + 1);
			var yyyy = Std.string(d.getFullYear());
			var priceStr = formatPrice(o.price, o.currency);
			var modsStr = formatOfferModsPlain(o);

			if (o.offerId <= 0 || !seenOffer.exists(o.offerId)) {
				if (o.offerId > 0)
					seenOffer.set(o.offerId, true);
				if (o.currency != null && o.currency.toUpperCase() == "PREMIUM")
					sumGems += o.price;
				else
					sumGold += o.price;
			}

			txtLines.push("- " + dd + "/" + mm + "/" + yyyy + ": " + o.weaponName + " Nv." + o.level + " [" + ev.tier + " " + ev.score + "/100] · "
				+ priceStr + (modsStr != "" ? (" (" + modsStr + ")") : ""));
		}

		var playerGold:Int = (ctx.state != null && ctx.state.account != null) ? cast ctx.state.account.coins : 0;
		var diffGold = playerGold - sumGold;
		var budgetLine = LocaleText.t("TOTAL: " + sumGold + " gold" + (sumGems > 0 ? (" + " + sumGems + " gems") : "") + "  (Your gold: "
			+ playerGold + " -> " + (diffGold >= 0 ? ("+" + diffGold + " left") : ("need " + (-diffGold) + " more")) + ")",
			"TOTAL: " + sumGold + " oro" + (sumGems > 0 ? (" + " + sumGems + " gemas") : "") + "  (Tu oro: " + playerGold + " -> "
			+ (diffGold >= 0 ? ("te sobran " + diffGold) : ("te faltan " + (-diffGold))) + ")");
		txtLines.push(budgetLine);

		var txtOut = txtLines.join("\n") + "\n";
		var copied = false;
		try {
			openfl.system.System.setClipboard(txtOut);
			copied = true;
		} catch (e:Dynamic) {
			ctx.log("clipboard write failed: " + e);
		}

		var msg = copied ? LocaleText.t("Copied " + list.length + " reminders to clipboard!",
			"Copiados " + list.length + " recordatorios al portapapeles!") : LocaleText.t("Could not copy reminders to clipboard.",
			"No se pudieron copiar los recordatorios al portapapeles.");
		showTrainToast(msg, copied ? 0x69F0AE : 0xEF5350, 4.5, false);
	}

	static function formatOfferModsPlain(o:ScheduledOffer):String {
		var parts:Array<String> = [];
		for (m in o.regularMods)
			parts.push(LocaleText.modName(m.type) + " " + m.stars + "*");
		if (o.legendaryMod != null)
			parts.push(o.legendaryMod.shortLabel());
		return parts.join(" + ");
	}

	static function pad2(n:Int):String {
		return n < 10 ? ("0" + n) : Std.string(n);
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
		while (marksLayer.numChildren > 0)
			marksLayer.removeChildAt(0);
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
		tickAutoEquip();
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
			if (frameCount % MARKS_INTERVAL == 0)
				syncOpenModalHeroWithGame();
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

	function syncOpenModalHeroWithGame():Void {
		if (trainingWin != null && trainingWin.visible && trainingState != null && !trainingWin.confirmOpen && !trainingWin.dropdownOpen) {
			var curTr = getTrainingSelectedHeroName();
			if (curTr != "" && curTr != lastObservedTrainHero) {
				lastObservedTrainHero = curTr;
				if (RatingsDb.normalizeKey(trainingWin.selectedHero) != RatingsDb.normalizeKey(curTr)) {
					trainingWin.selectedHero = curTr;
					trainingWin.milestoneIdx = 0;
					refreshTrainingWindow();
				}
			}
		}
		if (inventoryState != null && ((buildsWin != null && buildsWin.visible && !buildsWin.dropdownOpen)
			|| (plannerWin != null && plannerWin.visible && !plannerWin.dropdownOpen))) {
			var heroInfo = activeHeroAllowedWeapons();
			var curInv = (heroInfo.name != "" && heroInfo.name != "All") ? heroInfo.name : "";
			if (curInv != "" && curInv != lastObservedInvHero) {
				lastObservedInvHero = curInv;
				if (buildsWin != null && buildsWin.visible
					&& RatingsDb.normalizeKey(buildsWin.selectedHero) != RatingsDb.normalizeKey(curInv)) {
					buildsWin.selectedHero = curInv;
					refreshBuildsWindow();
				}
				if (plannerWin != null && plannerWin.visible
					&& RatingsDb.normalizeKey(plannerWin.selectedHero) != RatingsDb.normalizeKey(curInv)) {
					plannerWin.selectedHero = curInv;
					plannerWin.page = 0;
					refreshPlannerWindow();
				}
			}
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
		var cap = heroLevelCap(findHeroForWeapon(id));
		var res = attachComparisons(evaluator.evaluate(id, regular, legendary, activeProfile, level, cap.max, cap.cur), id, power,
			buildModSignature(regular, legendary));
		return attachShopForecast(res, id, false, -1, cap.max, cap.cur);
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
		var modSig = buildModSignature(regular, legendary);
		logDebugItem(id, familyByWeaponId.exists(id) ? familyByWeaponId.get(id) : ("ID " + id), legendary);
		var cap = heroLevelCap(findHeroForWeapon(id));
		var res = attachComparisons(evaluator.evaluate(id, regular, legendary, activeProfile, level, cap.max, cap.cur), id, power, modSig);
		res = attachShopForecast(res, id, true, price, cap.max, cap.cur);
		var wl = matchShopOfferWishlist(offer, id, level, power, modSig, res.score);
		if (wl.inWishlist) {
			res.wishlistTag = LocaleText.t("IN YOUR WISHLIST", "EN TU WISHLIST");
		} else if (wl.isWatched) {
			res.wishlistTag = LocaleText.t("WATCHED WEAPON (BiS Alert)", "ARMA SEGUIDA (Alerta BiS)");
		}
		return res;
	}

	function readShopOfferId(offer:UIShopWeaponOffer):Int {
		if (offer == null)
			return 0;
		try {
			var gmOff:Dynamic = Reflect.field(offer, "mGMOffer");
			if (gmOff != null) {
				var oid:Dynamic = Reflect.getProperty(gmOff, "Id");
				if (oid != null) {
					var v = Std.int(oid);
					if (v > 0)
						return v;
				}
			}
			var rawId:Dynamic = Reflect.field(offer, "mOfferId");
			if (rawId != null) {
				var v = Std.int(rawId);
				if (v > 0)
					return v;
			}
		} catch (e:Dynamic) {
			logOnce("shop_offer_id", "cannot read shop offer id: " + e);
		}
		return 0;
	}

	function matchShopOfferWishlist(offer:UIShopWeaponOffer, weaponId:Int, level:Int, power:Int, modSig:String,
			evalScore:Int):{inWishlist:Bool, isWatched:Bool, offerId:Int} {
		var oid = readShopOfferId(offer);
		if (oid > 0 && wishOfferIds.exists(oid))
			return {inWishlist: true, isWatched: false, offerId: oid};

		if (shopCalendar != null) {
			var todaySameWep:Array<ScheduledOffer> = [];
			for (o in shopCalendar.upcomingOffers) {
				if (!o.isToday || !wishOfferIds.exists(o.offerId))
					continue;
				if (o.weaponId != weaponId)
					continue;
				todaySameWep.push(o);
				var oSig = buildModSignature(o.regularMods, o.legendaryMod);
				if ((level <= 0 || o.level == level) && (oSig == modSig || (power > 0 && o.power == power))) {
					return {inWishlist: true, isWatched: false, offerId: o.offerId};
				}
			}
			if (todaySameWep.length == 1 && (level <= 0 || todaySameWep[0].level == level)) {
				return {inWishlist: true, isWatched: false, offerId: todaySameWep[0].offerId};
			}
		}

		if (watchedWeaponIds.exists(weaponId) && evalScore >= 75)
			return {inWishlist: false, isWatched: true, offerId: oid};
		return {inWishlist: false, isWatched: false, offerId: oid};
	}

	function seedKnownInventoryDbIds():Void {
		try {
			var facade = ctx.core != null ? ctx.core.facade : null;
			if (facade == null || facade.dbAccountInfo == null || facade.dbAccountInfo.inventoryInfo == null
				|| facade.dbAccountInfo.inventoryInfo.items == null)
				return;
			knownInventoryDbIds = new Map();
			var it:Dynamic = facade.dbAccountInfo.inventoryInfo.items.iterator();
			while (it.hasNext()) {
				var raw:Dynamic = it.next();
				if (raw == null || !Std.isOfType(raw, ItemInfo))
					continue;
				var item:ItemInfo = raw;
				var dbId:Int = cast item.databaseId;
				if (dbId > 0)
					knownInventoryDbIds.set(dbId, true);
			}
			knownInventorySeeded = true;
		} catch (e:Dynamic) {
			logOnce("inv_seed", "cannot seed inventory ids: " + e);
		}
	}

	function checkShopWishlistPurchases():Void {
		if (shopState == null || shopCalendar == null)
			return;
		var hasAnyWish = false;
		for (_ in wishOfferIds.keys()) {
			hasAnyWish = true;
			break;
		}
		if (!hasAnyWish)
			return;
		if (!knownInventorySeeded) {
			seedKnownInventoryDbIds();
			return;
		}

		var removedNames:Array<String> = [];
		try {
			var facade = ctx.core != null ? ctx.core.facade : null;
			if (facade != null && facade.dbAccountInfo != null && facade.dbAccountInfo.inventoryInfo != null
				&& facade.dbAccountInfo.inventoryInfo.items != null) {
				var it:Dynamic = facade.dbAccountInfo.inventoryInfo.items.iterator();
				while (it.hasNext()) {
					var raw:Dynamic = it.next();
					if (raw == null || !Std.isOfType(raw, ItemInfo))
						continue;
					var item:ItemInfo = raw;
					var dbId:Int = cast item.databaseId;
					if (dbId <= 0 || knownInventoryDbIds.exists(dbId))
						continue;
					knownInventoryDbIds.set(dbId, true);
					if (item.gmWeaponItem == null)
						continue;
					var wid:Int = cast item.gmWeaponItem.Id;
					var lvl:Int = cast item.requiredLevel;
					var pwr:Int = cast item.power;
					var sig = buildModSignature(extractItemMods(item), extractItemLegendary(item));

					var matchedId = 0;
					var matchedName = "";
					var sameWepCandidates:Array<ScheduledOffer> = [];
					for (o in shopCalendar.upcomingOffers) {
						if (!o.isToday || !wishOfferIds.exists(o.offerId))
							continue;
						if (o.weaponId != wid)
							continue;
						sameWepCandidates.push(o);
						var oSig = buildModSignature(o.regularMods, o.legendaryMod);
						if ((o.level == lvl || lvl <= 0) && (oSig == sig || (pwr > 0 && o.power == pwr))) {
							matchedId = o.offerId;
							matchedName = o.weaponName;
							break;
						}
					}
					if (matchedId == 0 && sameWepCandidates.length == 1 && (sameWepCandidates[0].level == lvl || lvl <= 0)) {
						matchedId = sameWepCandidates[0].offerId;
						matchedName = sameWepCandidates[0].weaponName;
					}
					if (matchedId > 0) {
						wishOfferIds.remove(matchedId);
						removedNames.push(matchedName != "" ? matchedName : item.Name);
					}
				}
			}

			// Safety net: if a shop card explicitly shows its "already owned" label for a wishlisted offer
			for (offer in getShopOffers()) {
				var ownedLbl:DisplayObject = Reflect.field(offer, "mAlreadyOwnedLabel");
				if (ownedLbl == null || !isVisibleInStage(ownedLbl))
					continue;
				var oid = readShopOfferId(offer);
				if (oid > 0 && wishOfferIds.exists(oid)) {
					wishOfferIds.remove(oid);
					var gmItem:GMWeaponItem = Reflect.field(offer, "mGMWeaponItem");
					var wName = (gmItem != null && familyByWeaponId.exists(cast gmItem.Id)) ? familyByWeaponId.get(cast gmItem.Id) : ("#" + oid);
					removedNames.push(wName);
				}
			}
		} catch (e:Dynamic) {
			logOnce("wish_purchase_check", "cannot check wishlist purchase: " + e);
		}

		if (removedNames.length > 0) {
			saveWishlistPrefs();
			refreshTodayAlert();
			if (calendarWin != null && calendarWin.visible)
				refreshCalendarWindow();
			if (plannerWin != null && plannerWin.visible)
				refreshPlannerWindow();
			var label = removedNames.join(", ");
			showTrainToast(LocaleText.t("Purchased! Removed from Wishlist: " + label, "Comprado! Quitado de tu Wishlist: " + label), 0x69F0AE, 4.5,
				false);
		}
	}

	function attachShopForecast(res:EvalResult, weaponId:Int, isShopCard:Bool, cardPrice:Int = -1, heroMaxLevel:Int = 100,
			heroCurLevel:Int = -1):EvalResult {
		if (shopCalendar == null || !res.hasData)
			return res;
		var best = shopCalendar.bestUpcomingForWeapon(weaponId, evaluator, activeProfile, heroMaxLevel, heroCurLevel);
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
		var holder:Int = cast item.avatarId;
		var cap = heroLevelCap(holder > 0 ? holder : findHeroForWeapon(id));
		return attachComparisons(evaluator.evaluate(id, regular, legendary, activeProfile, level, cap.max, cap.cur), id, power,
			buildModSignature(regular, legendary));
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
			var cap = heroLevelCap(avatarId);
			var items:Vector<ItemInfo> = facade.dbAccountInfo.inventoryInfo.getEquipedItemsOnAvatar(avatarId);
			for (i in 0...items.length) {
				var item:ItemInfo = items[i];
				if (item == null || item.gmWeaponItem == null)
					continue;
				var id:Int = cast item.gmWeaponItem.Id;
				var regular = extractItemMods(item);
				var legendary = extractItemLegendary(item);
				var level:Int = cast item.requiredLevel;
				var ev = evaluator.evaluate(id, regular, legendary, activeProfile, level, cap.max, cap.cur);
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
				var holder:Int = cast item.avatarId;
				var cap = heroLevelCap(holder > 0 ? holder : findHeroForWeapon(id));
				var ev = evaluator.evaluate(id, extractItemMods(item), extractItemLegendary(item), activeProfile, level, cap.max, cap.cur);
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
		while (marksLayer.numChildren > 0)
			marksLayer.removeChildAt(0);
		marksDirty = false;
		if (weaponIdByLook == null || isPopupOpen())
			return;
		try {
			if (shopState != null)
				checkShopWishlistPurchases();

			if (showMarks && inventoryState != null) {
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
					var eval = evaluateShopOffer(offer);
					var titleObj = root.getChildByName("offer_title");
					var tgt:DisplayObject = titleObj != null ? titleObj : root;
					var b = tgt.getBounds(marksLayer);

					if (showMarks) {
						var upg = upgradeQuality(eval);
						if (upg > 0) {
							drawUpArrow(g, b.x + b.width + 8, b.y + b.height / 2, upg == 2 ? 0x66BB6A : 0xFFD54F);
							marksDirty = true;
						}
					}

					if (eval.wishlistTag != null && eval.wishlistTag != "") {
						var cardBounds = shopCardRect(offer, root);
						if (cardBounds != null) {
							var isExactWish = eval.wishlistTag.indexOf("WISHLIST") >= 0;
							var badgeCol = isExactWish ? 0xFFD54F : 0x4FC3F7;
							var badgeBg = isExactWish ? 0x3D2A06 : 0x102A3A;
							var badgeLbl = isExactWish ? "WISHLIST" : LocaleText.t("WATCHED", "SEGUIDA");

							// Stable golden highlight frame hugging the exact brown shop card (never expands on hover/animation!)
							g.lineStyle(2.5, badgeCol, 0.94);
							g.drawRoundRect(cardBounds.x, cardBounds.y, cardBounds.width, cardBounds.height, 9, 9);

							// Unmistakable golden ribbon pill with vector star centered on top edge of card
							var pill = new Sprite();
							pill.mouseEnabled = false;
							pill.mouseChildren = false;
							var ptf = new TextField();
							ptf.selectable = false;
							ptf.mouseEnabled = false;
							ptf.autoSize = TextFieldAutoSize.LEFT;
							ptf.defaultTextFormat = new TextFormat("_sans", 11, 0xFFF59D, true);
							ptf.text = badgeLbl;
							ptf.x = 22;
							ptf.y = 2;
							var pw = ptf.width + 29;
							var ph = ptf.height + 4;
							pill.graphics.beginFill(0x000000, 0.55);
							pill.graphics.drawRoundRect(2, 2, pw, ph, 5, 5);
							pill.graphics.endFill();
							pill.graphics.lineStyle(1.5, badgeCol, 0.98);
							pill.graphics.beginFill(badgeBg, 0.97);
							pill.graphics.drawRoundRect(0, 0, pw, ph, 5, 5);
							pill.graphics.endFill();
							drawStar(pill.graphics, 11.5, ph / 2.0, 5.5, badgeCol);
							pill.addChild(ptf);
							pill.x = Math.round(cardBounds.x + (cardBounds.width - pw) / 2.0);
							pill.y = Math.round(cardBounds.y - 8.0);
							marksLayer.addChild(pill);
							marksDirty = true;
						}
					}
				}
			}
		} catch (e:Dynamic) {
			logOnce("marks_draw", "cannot draw slot marks: " + e);
		}
	}

	function shopCardRect(offer:UIShopWeaponOffer, root:DisplayObjectContainer):Rectangle {
		var titleObj:DisplayObject = root.getChildByName("offer_title");
		var titleB = titleObj != null ? titleObj.getBounds(marksLayer) : null;
		// offer_title is a fixed-width template TextField in db_UI_screens.swf (never resizes on hover/animation)
		if (titleB != null && titleB.width > 40.0) {
			var tw = titleB.width;
			var cx = titleB.x + tw / 2.0;
			var left = cx - tw * 0.74;
			var right = cx + tw * 0.825;
			var top = titleB.y - tw * 0.048;
			var height = tw * 2.465;
			return new Rectangle(left, top, right - left, height);
		}
		return null;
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

	static function drawStar(g:Graphics, cx:Float, cy:Float, rOut:Float, color:Int):Void {
		var rIn = rOut * 0.44;
		g.lineStyle(1, 0x3E2723, 0.9);
		g.beginFill(color, 1.0);
		for (i in 0...10) {
			var ang = -Math.PI / 2.0 + i * Math.PI / 5.0;
			var r = (i % 2 == 0) ? rOut : rIn;
			var px = cx + Math.cos(ang) * r;
			var py = cy + Math.sin(ang) * r;
			if (i == 0)
				g.moveTo(px, py);
			else
				g.lineTo(px, py);
		}
		g.endFill();
	}

	static function drawSellDot(g:Graphics, x:Float, y:Float):Void {
		g.lineStyle(2, 0x4E342E, 0.9);
		g.beginFill(0xFFB300, 0.95);
		g.drawCircle(x, y, 6.0);
		g.endFill();
	}
}
