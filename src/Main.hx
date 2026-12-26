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
import mods.api.MenuButton;
import mods.api.Mod;
import mods.api.settings.Choice;
import mods.api.settings.Flag;
import mods.api.settings.KeyAction;
import mods.weapon_evaluator.Evaluator;
import mods.weapon_evaluator.ShopCalendar;
import mods.weapon_evaluator.ui.CalendarWindow;
import mods.weapon_evaluator.ui.EvalPanel;
import openfl.Vector;
import openfl.display.DisplayObject;
import openfl.display.DisplayObjectContainer;
import openfl.display.Graphics;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.geom.Rectangle;
import openfl.text.TextField;
import town.InventoryTownSubState;
import town.ShopTownSubState;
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

	public function new(slot:Int, name:String, id:Int, power:Int, eval:EvalResult, modSignature:String) {
		this.slot = slot;
		this.name = name;
		this.id = id;
		this.power = power;
		this.eval = eval;
		this.modSignature = modSignature;
	}
}

class Main extends Mod {
	static inline final SCAN_INTERVAL = 4;
	static inline final MARKS_INTERVAL = 8;
	static inline final EQUIPPED_CACHE_FRAMES = 30;
	static inline final BEST_CACHE_FRAMES = 60;
	static inline final MAX_SCAN_DEPTH = 24;
	static inline final KEY_F6 = 117;
	static inline final KEY_F7 = 118;
	static inline final KEY_F9 = 120;

	var ctx:Context;
	var db:RatingsDb;
	var evaluator:Evaluator;
	var shopCalendar:ShopCalendar;
	var calendarWin:CalendarWindow;
	var menuBtn:MenuButton;

	var marksLayer:Sprite;
	var panels:Array<EvalPanel> = [];
	var frameCount:Int = 0;

	var shopState:State = null;
	var inventoryState:State = null;

	// Settings
	var compareFlag:Flag;
	var marksFlag:Flag;
	var breakdownFlag:Flag;
	var debugFlag:Flag;
	var langChoice:Choice;
	var profileChoice:Choice;
	var toggleKey:KeyAction;
	var langKey:KeyAction;
	var profileKey:KeyAction;

	var showCompare:Bool = true;
	var showMarks:Bool = true;
	var showBreakdown:Bool = true;
	var debugIds:Bool = false;
	var activeProfile:String = Evaluator.PROFILE_ULT_DPS;

	// Weapon lookup tables built on ready()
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

		marksLayer = new Sprite();
		marksLayer.mouseEnabled = false;
		marksLayer.mouseChildren = false;
		ctx.overlay.addChild(marksLayer);

		calendarWin = new CalendarWindow(null, function() refreshCalendarWindow(), function() cycleActiveProfile());
		ctx.overlay.addChild(calendarWin);

		menuBtn = ctx.menuButton(drawCalendarButtonIcon, [MenuButton.TOWN]);
		menuBtn.onPress(function() {
			toggleCalendarWindow();
		});

		ctx.onKeyDown(function(code:UInt):Bool {
			if (calendarWin != null && calendarWin.visible && code == 27) {
				calendarWin.visible = false;
				return true;
			}
			return false;
		});

		ctx.core.onStateEnter(function(_:StateMachine, state:State) {
			if (Std.isOfType(state, ShopTownSubState))
				shopState = state;
			if (Std.isOfType(state, InventoryTownSubState))
				inventoryState = state;
		});
		ctx.core.onStateExit(function(_:StateMachine, state:State) {
			if (state == shopState)
				shopState = null;
			if (state == inventoryState)
				inventoryState = null;
		});

		ctx.overlay.addEventListener(Event.ENTER_FRAME, onEnterFrame);
		ctx.log("initialized (" + db.loadedCount + " weapons rated)");
	}

	override public function ready(context:Context):Void {
		buildWeaponIndex();
		shopCalendar.buildFromGameMaster(ctx.core.facade, familyByWeaponId, function(msg:String) ctx.log(msg));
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
		breakdownFlag = ctx.settings.flag("breakdown", "Show score breakdown", "Show Roll / Base / Legendary point breakdown.", true);
		langChoice = ctx.settings.choice("language", "Panel language", "Language of the Weapon Evaluator panel.",
			[{value: "es", label: "Espa\u00f1ol"}, {value: "en", label: "English"}], "es");
		debugFlag = ctx.settings.flag("debug_ids", "Debug IDs in log",
			"Log weapon IDs and legendary constants to console when hovering items.", false);

		toggleKey = ctx.keys.action("toggle_compare", "Toggle comparison & marks", "Show or hide comparisons and slot marks.", KEY_F6);
		langKey = ctx.keys.action("toggle_language", "Switch panel language", "Switch between Spanish and English.", KEY_F7);
		profileKey = ctx.keys.action("cycle_profile", "Cycle evaluation profile", "Switch between Ultimate DPS, Ultimate Tank, and Leveling.", KEY_F9);

		activeProfile = profileChoice.value;
		showCompare = compareFlag.value;
		showMarks = marksFlag.value;
		showBreakdown = breakdownFlag.value;
		debugIds = debugFlag.value;
		LocaleText.spanish = langChoice.value == "es";

		profileChoice.onChange(function(v:String) {
			activeProfile = v;
			equippedCacheFrame = new Map();
			bestCacheFrame = -1;
			if (calendarWin != null && calendarWin.visible)
				refreshCalendarWindow();
		});
		compareFlag.onChange(function(v:Bool) showCompare = v);
		marksFlag.onChange(function(v:Bool) showMarks = v);
		breakdownFlag.onChange(function(v:Bool) showBreakdown = v);
		debugFlag.onChange(function(v:Bool) debugIds = v);
		langChoice.onChange(function(v:String) {
			LocaleText.spanish = v == "es";
			if (calendarWin != null && calendarWin.visible)
				refreshCalendarWindow();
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

	function toggleCalendarWindow():Void {
		if (calendarWin == null)
			return;
		calendarWin.visible = !calendarWin.visible;
		if (calendarWin.visible)
			refreshCalendarWindow();
	}

	function refreshCalendarWindow():Void {
		if (calendarWin == null || shopCalendar == null)
			return;
		var heroInfo = activeHeroAllowedWeapons();
		var allowed = calendarWin.heroOnly ? heroInfo.allowed : null;
		var top = shopCalendar.topUpcoming(evaluator, activeProfile, allowed, calendarWin.legendaryOnly, 13);
		calendarWin.refresh(top, heroInfo.name, activeProfile, shopCalendar.totalIndexed);
		var vw = ctx.viewWidth > 0 ? ctx.viewWidth : 1920.0;
		var vh = ctx.viewHeight > 0 ? ctx.viewHeight : 1080.0;
		calendarWin.x = Math.round((vw - 740.0) / 2);
		calendarWin.y = Math.round((vh - 470.0) / 2);
	}

	function activeHeroAllowedWeapons():{name:String, allowed:Map<Int, Bool>} {
		var facade = ctx.core.facade;
		var activeId:Int = (ctx.state.account != null && ctx.state.account.hasActiveAvatar) ? cast ctx.state.account.activeAvatarId : 0;
		if (facade == null || facade.dbAccountInfo == null || activeId == 0)
			return {name: "All", allowed: null};
		try {
			var it:Dynamic = facade.dbAccountInfo.inventoryInfo.avatars.iterator();
			while (it.hasNext()) {
				var av:AvatarInfo = it.next();
				if (av == null || (cast av.id : Int) != activeId)
					continue;
				var hero:GMHero = facade.gameMaster.heroById.itemFor(av.avatarType);
				if (hero == null || hero.AllowedWeapons == null)
					break;
				var allowed:Map<Int, Bool> = new Map();
				for (wid in masterTypeByWeaponId.keys()) {
					var mt = masterTypeByWeaponId.get(wid);
					if (mt != null && hero.AllowedWeapons.itemFor(mt) == true)
						allowed.set(wid, true);
				}
				return {name: hero.Name, allowed: allowed};
			}
		} catch (e:Dynamic) {
			logOnce("active_hero_weapons", "cannot read active hero allowed weapons: " + e);
		}
		return {name: "All", allowed: null};
	}

	static function drawCalendarButtonIcon(s:Sprite):Void {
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
	}

	function logOnce(key:String, msg:String):Void {
		if (!loggedErrorOnce.exists(key)) {
			loggedErrorOnce.set(key, true);
			ctx.log(msg);
		}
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
			var item = items[i];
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
		if (frameCount % SCAN_INTERVAL != 0)
			return;

		LocaleText.toggleKeyLabel = toggleKey != null ? toggleKey.label : "";
		LocaleText.langKeyLabel = langKey != null ? langKey.label : "";
		LocaleText.profileKeyLabel = profileKey != null ? profileKey.label : "";

		var stage = ctx.overlay.stage;
		var tooltips:Array<UIWeaponTooltip> = [];
		if (stage != null)
			findTooltips(stage, 0, tooltips);

		var used = 0;
		for (tip in tooltips) {
			var eval = evaluateTooltip(tip);
			positionPanel(panelAt(used++), eval, tip);
		}

		if (stage != null) {
			for (offer in getShopOffers()) {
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

		if (frameCount % MARKS_INTERVAL == 0)
			redrawSlotMarks();
	}

	function findTooltips(node:DisplayObjectContainer, depth:Int, out:Array<UIWeaponTooltip>):Void {
		if (depth > MAX_SCAN_DEPTH || node == ctx.overlay)
			return;
		for (i in 0...node.numChildren) {
			var child = node.getChildAt(i);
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
		var p = panels[idx];
		p.visible = true;
		return p;
	}

	function positionPanel(panel:EvalPanel, eval:EvalResult, target:DisplayObject):Void {
		panel.render(eval, showCompare, showBreakdown);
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
		if (id < 0)
			return new EvalResult(-1, activeProfile, 0, "?", "?", "", 0, LocaleText.t("Weapon not recognised", "Arma no reconocida"), "", "", false,
				false);

		var modList:Vector<UIModifier> = Reflect.field(tooltip, "mModifiersList");
		var regular = extractRegularMods(modList);
		var legendary = extractLegendaryMod(modList);
		var power = parseIntFromField(Reflect.field(tooltip, "mPowerLabel"));
		var level = parseIntFromField(Reflect.field(tooltip, "mLevelLabel"));
		logDebugItem(id, titleText, legendary);
		var res = attachComparisons(evaluator.evaluate(id, regular, legendary, activeProfile, level), id, power, buildModSignature(regular, legendary));
		return attachShopForecast(res, id, false);
	}

	function evaluateShopOffer(offer:UIShopWeaponOffer):EvalResult {
		var gmItem:GMWeaponItem = Reflect.field(offer, "mGMWeaponItem");
		if (gmItem == null)
			return new EvalResult(-1, activeProfile, 0, "?", "?", "", 0, LocaleText.t("Weapon not recognised", "Arma no reconocida"), "", "", false,
				false);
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
				res.shopForecastLine = LocaleText.t("Shop: BEST UPCOMING (worth buying!)", "Tienda: MEJOR FUTURA (vale la pena!)");
			} else if (res.score >= 68 && !expensive) {
				res.shopForecastBest = true;
				res.shopForecastLine = LocaleText.t("Shop: Best upcoming (good value)", "Tienda: Mejor futura (buen precio/roll)");
			} else if (res.score >= 68) {
				res.shopForecastBest = false;
				res.shopForecastLine = LocaleText.t("Shop: Best upcoming, but pricey for ", "Tienda: Mejor futura, pero cara para ") + res.score
					+ "/100";
			} else {
				res.shopForecastBest = false;
				res.shopForecastLine = LocaleText.t("Shop: Best upcoming, but weak roll (skip)", "Tienda: Mejor futura, pero roll flojo (saltar)");
			}
		} else if (best.eval.score > res.score) {
			res.shopForecastBest = false;
			if (best.eval.score >= 74) {
				res.shopForecastLine = LocaleText.t("Upcoming: Better ", "Tienda futura: Mejor ") + best.eval.score + "/100 [" + best.eval.tier
					+ "] on " + best.offer.dateLabel + " (" + bestPriceStr + ")";
			} else {
				res.shopForecastLine = LocaleText.t("Upcoming: Best is only ", "Tienda futura: Mejor es solo ") + best.eval.score + "/100 ["
					+ best.eval.tier + "] (" + best.offer.dateLabel + ", " + bestPriceStr + ")";
			}
		} else {
			res.shopForecastBest = false;
			res.shopForecastLine = LocaleText.t("Upcoming: Best ", "Tienda futura: Mejor ") + best.eval.score + "/100 [" + best.eval.tier + "] ("
				+ best.offer.dateLabel + ", " + bestPriceStr + ")";
		}
		return res;
	}

	public static function formatPrice(price:Int, currency:String):String {
		if (price <= 0)
			return "-";
		var suffix = (currency != null && currency.toUpperCase() == "PREMIUM") ? "g" : "c";
		if (price >= 1000)
			return Math.round(price / 1000) + "k" + (suffix == "g" ? " gems" : "");
		return Std.string(price) + (suffix == "g" ? " gems" : "");
	}

	function evaluateItemInfo(item:ItemInfo):EvalResult {
		var id:Int = cast item.gmWeaponItem.Id;
		var regular = extractItemMods(item);
		var legendary = extractItemLegendary(item);
		var power:Int = cast item.power;
		var lvl:Dynamic = Reflect.field(item, "level");
		var level:Int = lvl != null ? Std.int(lvl) : -1;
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
			var uiMod = list[i];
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
			var gmLeg:GMLegendaryModifier = ctx.core.facade.gameMaster.legendaryModifiersById.itemFor(legId);
			return gmLeg != null ? modFromLegendary(gmLeg) : null;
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
				var hero:GMHero = facade.gameMaster.heroById.itemFor(av.avatarType);
				if (hero == null || hero.AllowedWeapons == null || hero.AllowedWeapons.itemFor(mType) != true)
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
				var item = items[i];
				if (item == null || item.gmWeaponItem == null)
					continue;
				var id:Int = cast item.gmWeaponItem.Id;
				var regular = extractItemMods(item);
				var legendary = extractItemLegendary(item);
				var lvl:Dynamic = Reflect.field(item, "level");
				var level:Int = lvl != null ? Std.int(lvl) : -1;
				var ev = evaluator.evaluate(id, regular, legendary, activeProfile, level);
				list.push(new EquippedWeapon(cast item.avatarSlot, item.Name, id, cast item.power, ev, buildModSignature(regular, legendary)));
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
				var lvl:Dynamic = Reflect.field(item, "level");
				var level:Int = lvl != null ? Std.int(lvl) : -1;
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
		if (!showMarks || weaponIdByLook == null || isPopupOpen())
			return;
		try {
			if (bestCacheFrame < 0 || frameCount - bestCacheFrame >= BEST_CACHE_FRAMES)
				refreshBestByFamily();

			var inv:Dynamic = inventoryState != null ? Reflect.field(inventoryState, "mUIInventory") : null;
			var items:Vector<UIInventoryItem> = inv != null ? Reflect.field(inv, "mItems") : null;
			if (items != null) {
				var tipRects = activeTooltipRects(items);
				for (i in 0...items.length) {
					var slotItem = items[i];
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

					if (upg > 0 && !overlapsAny(tipRects, rx, ty))
						drawUpArrow(g, rx, ty, upg == 2 ? 0x66BB6A : 0xFFD54F);

					if (!overlapsAny(tipRects, lx, ty)) {
						var fam = familyByWeaponId.get(cast item.gmWeaponItem.Id);
						if (fam != null && bestByFamily.get(fam) == item) {
							drawCrown(g, lx, ty);
						} else if (upg == 0 && isSafeToSell(eval)) {
							drawSellDot(g, lx, ty);
						}
					}
				}
			}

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
