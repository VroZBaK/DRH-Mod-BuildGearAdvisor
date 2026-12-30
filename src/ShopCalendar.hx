package mods.build_gear_advisor;

import facade.DBFacade;
import facade.GameMasterLocale;
import gameMasterDictionary.GMLegendaryModifier;
import gameMasterDictionary.GMModifier;
import gameMasterDictionary.GMOffer;
import gameMasterDictionary.GMOfferDetail;
import haxe.Json;
import mods.api.Dictionaries;
import mods.build_gear_advisor.Evaluator;
import sys.FileSystem;
import sys.io.File;

class ScheduledOffer {
	public var offerId:Int;
	public var weaponId:Int;
	public var weaponName:String;
	public var startTimeMs:Float;
	public var endTimeMs:Float;
	public var dateLabel:String;
	public var isToday:Bool;
	public var level:Int;
	public var power:Int;
	public var price:Int;
	public var currency:String;
	public var rarity:String;
	public var isLegendaryRarity:Bool;
	public var regularMods:Array<ModEntry>;
	public var legendaryMod:ModEntry;

	public function new(offerId:Int, weaponId:Int, weaponName:String, startTimeMs:Float, endTimeMs:Float, dateLabel:String, isToday:Bool, level:Int,
			power:Int, price:Int, currency:String, rarity:String, isLegendaryRarity:Bool, regularMods:Array<ModEntry>, legendaryMod:ModEntry) {
		this.offerId = offerId;
		this.weaponId = weaponId;
		this.weaponName = weaponName;
		this.startTimeMs = startTimeMs;
		this.endTimeMs = endTimeMs;
		this.dateLabel = dateLabel;
		this.isToday = isToday;
		this.level = level;
		this.power = power;
		this.price = price;
		this.currency = currency;
		this.rarity = rarity;
		this.isLegendaryRarity = isLegendaryRarity;
		this.regularMods = regularMods;
		this.legendaryMod = legendaryMod;
	}

	public function modsSummary():String {
		var parts:Array<String> = [];
		for (m in regularMods)
			parts.push(m.shortLabel());
		if (legendaryMod != null)
			parts.push("LEG:" + legendaryMod.shortLabel());
		return parts.join(" + ");
	}
}

class WeaponFilterEntry {
	public var id:Int;
	public var name:String;
	public var hero:String;

	public function new(id:Int, name:String, hero:String) {
		this.id = id;
		this.name = name;
		this.hero = hero;
	}
}

class ScoredOffer {
	public var offer:ScheduledOffer;
	public var eval:EvalResult;
	public var vsEquippedLabel:String = "";
	public var isUpgradeVsEquipped:Bool = false;
	public var isNotableDeal:Bool = false;

	public function new(offer:ScheduledOffer, eval:EvalResult) {
		this.offer = offer;
		this.eval = eval;
	}
}

class ShopCalendar {
	public var upcomingOffers:Array<ScheduledOffer> = [];
	public var upcomingByWeapon:Map<Int, Array<ScheduledOffer>> = new Map();
	public var totalIndexed:Int = 0;

	/** Cache of best upcoming offer keyed by "<profile>:<weaponId>" for O(1) hover lookups. */
	var bestCache:Map<String, ScoredOffer> = new Map();

	/** Cache of resolved modifier constants to avoid repeated dictionary lookups across 1,400+ offers. */
	var modCache:Map<String, ModEntry> = new Map();

	public function new() {}

	public function clearCache():Void {
		bestCache = new Map();
	}

	public function buildFromGameMaster(facade:DBFacade, familyByWeaponId:Map<Int, String>, log:String->Void):Void {
		upcomingOffers = [];
		upcomingByWeapon = new Map();
		bestCache = new Map();
		modCache = new Map();
		totalIndexed = 0;

		if (facade == null || facade.gameMaster == null) {
			log("ShopCalendar: gameMaster not available");
			return;
		}

		var nowMs = Date.now().getTime();
		var gm = facade.gameMaster;

		// Primary source: read full future offer schedule directly from DB_GameMaster_C.json
		// (the game engine filters facade.gameMaster.Offers down to only today's active offers).
		if (tryLoadFromGameMasterJson(gm, familyByWeaponId, nowMs, log)) {
			return;
		}

		// Fallback: read active offers from facade.gameMaster.Offers
		if (gm.Offers == null) {
			log("ShopCalendar: gameMaster.Offers not available");
			return;
		}
		var offers = gm.Offers;
		try {
			for (i in 0...offers.length) {
				var offer:GMOffer = offers[i];
				if (offer == null || offer.StartDate == null || offer.Details == null)
					continue;
				var startMs = offer.StartDate.getTime();
				var endMs = offer.EndDate != null ? offer.EndDate.getTime() : (startMs + 86400000.0);
				if (endMs < nowMs)
					continue;

				var isToday = (startMs <= nowMs && endMs >= nowMs);
				var dateStr = formatDayMonth(offer.StartDate);
				var priceInt = Math.round(offer.Price);
				var curr = offer.CurrencyType != null ? offer.CurrencyType : "BASIC";

				for (j in 0...offer.Details.length) {
					var det:GMOfferDetail = offer.Details[j];
					if (det == null)
						continue;
					var wid:Int = cast det.WeaponId;
					if (wid <= 0)
						continue;
					addResolvedOffer(gm, familyByWeaponId, cast offer.Id, wid, startMs, endMs, dateStr, isToday, cast det.Level,
						cast det.WeaponPower, priceInt, curr, det.Rarity != null ? det.Rarity : offer.Rarity, det.Modifier1, det.Modifier2,
						det.Modifier3);
				}
			}
			log("ShopCalendar: indexed " + totalIndexed + " active weapon offers (from GameMaster)");
		} catch (e:Dynamic) {
			log("ShopCalendar build error: " + e);
		}
	}

	function tryLoadFromGameMasterJson(gm:Dynamic, familyByWeaponId:Map<Int, String>, nowMs:Float, log:String->Void):Bool {
		var gmPath = findGameMasterJsonPath();
		if (gmPath == null)
			return false;

		try {
			var raw = File.getContent(gmPath);
			var offersSlice = extractJsonArray(raw, "\"Offers\"");
			var detailsSlice = extractJsonArray(raw, "\"OfferDetails\"");
			if (offersSlice == null || detailsSlice == null)
				return false;

			var rawOffers:Array<Dynamic> = Json.parse(offersSlice);
			var rawDetails:Array<Dynamic> = Json.parse(detailsSlice);
			if (rawOffers == null || rawDetails == null)
				return false;

			var offerMeta:Map<Int, Dynamic> = new Map();
			for (i in 0...rawOffers.length) {
				var o = rawOffers[i];
				if (o == null)
					continue;
				var startStr:Dynamic = Reflect.field(o, "StartDate");
				var endStr:Dynamic = Reflect.field(o, "EndDate");
				if (startStr == null)
					continue;
				var startMs = parseIsoUtcMs(Std.string(startStr));
				if (startMs <= 0)
					continue;
				var endMs = endStr != null ? parseIsoUtcMs(Std.string(endStr)) : (startMs + 86400000.0);
				if (endMs < nowMs)
					continue;

				var idVal:Dynamic = Reflect.field(o, "Id");
				if (idVal == null)
					continue;
				var oid:Int = Std.int(idVal);
				offerMeta.set(oid, {
					startMs: startMs,
					endMs: endMs,
					isToday: (startMs <= nowMs && endMs >= nowMs),
					dateStr: formatDayMonth(Date.fromTime(startMs)),
					price: Reflect.field(o, "Price") != null ? Math.round(Reflect.field(o, "Price")) : 0,
					currency: Reflect.field(o, "CurrencyType") != null ? Std.string(Reflect.field(o, "CurrencyType")) : "BASIC",
					rarity: Reflect.field(o, "Rarity") != null ? Std.string(Reflect.field(o, "Rarity")) : ""
				});
			}

			for (j in 0...rawDetails.length) {
				var d = rawDetails[j];
				if (d == null)
					continue;
				var widVal:Dynamic = Reflect.field(d, "WeaponId");
				if (widVal == null)
					continue;
				var wid:Int = Std.int(widVal);
				if (wid <= 0)
					continue;

				var oidVal:Dynamic = Reflect.field(d, "OfferId");
				if (oidVal == null)
					continue;
				var oid:Int = Std.int(oidVal);
				var meta = offerMeta.get(oid);
				if (meta == null)
					continue;

				var lvlVal:Dynamic = Reflect.field(d, "Level");
				var pwrVal:Dynamic = Reflect.field(d, "WeaponPower");
				var rarVal:Dynamic = Reflect.field(d, "Rarity");
				var m1:Dynamic = Reflect.field(d, "Modifier1");
				var m2:Dynamic = Reflect.field(d, "Modifier2");
				var m3:Dynamic = Reflect.field(d, "Modifier3");

				addResolvedOffer(gm, familyByWeaponId, oid, wid, meta.startMs, meta.endMs, meta.dateStr, meta.isToday,
					lvlVal != null ? Std.int(lvlVal) : 0, pwrVal != null ? Std.int(pwrVal) : 0, meta.price, meta.currency,
					rarVal != null ? Std.string(rarVal) : meta.rarity, m1 != null ? Std.string(m1) : null, m2 != null ? Std.string(m2) : null,
					m3 != null ? Std.string(m3) : null);
			}

			if (totalIndexed > 0) {
				log("ShopCalendar: indexed " + totalIndexed + " upcoming weapon offers (from DB_GameMaster_C.json)");
				return true;
			}
		} catch (e:Dynamic) {
			log("ShopCalendar JSON fallback error: " + e);
		}
		return false;
	}

	function addResolvedOffer(gm:Dynamic, familyByWeaponId:Map<Int, String>, offerId:Int, wid:Int, startMs:Float, endMs:Float, dateStr:String,
			isToday:Bool, level:Int, power:Int, priceInt:Int, curr:String, rarityRaw:String, mod1:String, mod2:String, mod3:String):Void {
		var regular:Array<ModEntry> = [];
		var leg:ModEntry = null;
		var rawMods = [mod1, mod2, mod3];
		for (rm in rawMods) {
			if (rm == null || rm == "")
				continue;
			var resolved = resolveModConstant(gm, rm);
			if (resolved == null)
				continue;
			if (resolved.isLegendary)
				leg = resolved;
			else
				regular.push(resolved);
		}

		var wName = familyByWeaponId.exists(wid) ? familyByWeaponId.get(wid) : ("Weapon #" + wid);
		var rarity = rarityRaw != null ? rarityRaw.toUpperCase() : "";
		var isLeg = (rarity == "LEGENDARY") || (leg != null);

		var sched = new ScheduledOffer(offerId, wid, wName, startMs, endMs, dateStr, isToday, level, power, priceInt, curr, rarity, isLeg, regular,
			leg);
		upcomingOffers.push(sched);
		if (!upcomingByWeapon.exists(wid))
			upcomingByWeapon.set(wid, []);
		upcomingByWeapon.get(wid).push(sched);
		totalIndexed++;
	}

	public function bestUpcomingForWeapon(weaponId:Int, evaluator:Evaluator, profile:String, heroMaxLevel:Int = 100,
			heroCurLevel:Int = -1):ScoredOffer {
		var key = profile + ":" + heroMaxLevel + ":" + (heroCurLevel >= heroMaxLevel ? "C" : "L") + ":" + weaponId;
		if (bestCache.exists(key))
			return bestCache.get(key);
		var list = upcomingByWeapon.get(weaponId);
		if (list == null || list.length == 0) {
			bestCache.set(key, null);
			return null;
		}
		var best:ScoredOffer = null;
		for (o in list) {
			var ev = evaluator.evaluate(o.weaponId, o.regularMods, o.legendaryMod, profile, o.level, heroMaxLevel, heroCurLevel);
			if (best == null || ev.score > best.eval.score || (ev.score == best.eval.score && o.power > best.offer.power)) {
				best = new ScoredOffer(o, ev);
			}
		}
		bestCache.set(key, best);
		return best;
	}

	public static function matchesRarity(o:ScheduledOffer, rarityFilter:String):Bool {
		if (rarityFilter == null || rarityFilter == "" || rarityFilter == "ALL")
			return true;
		var rf = rarityFilter.toUpperCase();
		if (rf == "LEGENDARY")
			return o.isLegendaryRarity;
		return o.rarity == rf;
	}

	public function weaponIdsForFilter(allowedWeaponIds:Map<Int, Bool>, rarityFilter:String, db:RatingsDb):Array<WeaponFilterEntry> {
		var seen:Map<Int, String> = new Map();
		for (o in upcomingOffers) {
			if (!matchesRarity(o, rarityFilter))
				continue;
			if (allowedWeaponIds != null && !allowedWeaponIds.exists(o.weaponId))
				continue;
			if (!seen.exists(o.weaponId))
				seen.set(o.weaponId, o.weaponName);
		}
		var out:Array<WeaponFilterEntry> = [];
		for (wid in seen.keys()) {
			var heroGrp = "Shared";
			if (db != null) {
				var rule = db.getWeapon(wid);
				if (rule != null && rule.hero != null && rule.hero != "") {
					heroGrp = rule.hero.indexOf("/") >= 0 ? "Shared" : rule.hero;
				}
			}
			out.push(new WeaponFilterEntry(wid, seen.get(wid), heroGrp));
		}
		out.sort(function(a:WeaponFilterEntry, b:WeaponFilterEntry):Int {
			var oa = a.hero == "Shared" ? 90 : RatingsDb.heroOrderIndex(a.hero);
			var ob = b.hero == "Shared" ? 90 : RatingsDb.heroOrderIndex(b.hero);
			if (oa != ob)
				return oa - ob;
			return Reflect.compare(a.name, b.name);
		});
		return out;
	}

	/** Unified value-for-gold rule: guarantees a TOP deal never contradicts red "too pricey" coloring. */
	public static function isNotableDeal(ev:EvalResult, o:ScheduledOffer, eqScore:Int):Bool {
		if (ev == null || !ev.hasData || o == null)
			return false;
		var goodSolo = ev.score >= 78 || (ev.score >= 70 && o.price <= 50000);
		var priceFloor = o.price >= 100000 ? 72 : 66;
		var goodUpgrade = eqScore >= 0 && ev.score >= eqScore + 10 && ev.score >= priceFloor;
		return goodSolo || goodUpgrade;
	}

	public function countNotableToday(evaluator:Evaluator, profile:String, allowedWeaponIds:Map<Int, Bool>,
			bestEquippedScoreByWeapon:Map<Int, Int>, heroMaxLevel:Int = 100, heroCurLevel:Int = -1):Int {
		var count = 0;
		for (o in upcomingOffers) {
			if (!o.isToday)
				continue;
			if (allowedWeaponIds != null && !allowedWeaponIds.exists(o.weaponId))
				continue;
			var ev = evaluator.evaluate(o.weaponId, o.regularMods, o.legendaryMod, profile, o.level, heroMaxLevel, heroCurLevel);
			var eqScore = bestEquippedScoreByWeapon != null && bestEquippedScoreByWeapon.exists(o.weaponId) ? bestEquippedScoreByWeapon.get(o.weaponId) : -1;
			if (isNotableDeal(ev, o, eqScore))
				count++;
		}
		return count;
	}

	public function queryUpcoming(evaluator:Evaluator, profile:String, allowedWeaponIds:Map<Int, Bool>, filterWeaponId:Int, rarityFilter:String,
			upgradesOnly:Bool, bestEquippedScoreByWeapon:Map<Int, Int>, bestEquippedPowerByWeapon:Map<Int, Int>, heroMaxLevel:Int = 100,
			heroCurLevel:Int = -1, todayOnly:Bool = false):Array<ScoredOffer> {
		var scored:Array<ScoredOffer> = [];
		for (o in upcomingOffers) {
			if (todayOnly && !o.isToday)
				continue;
			if (!matchesRarity(o, rarityFilter))
				continue;
			if (filterWeaponId > 0 && o.weaponId != filterWeaponId)
				continue;
			if (allowedWeaponIds != null && !allowedWeaponIds.exists(o.weaponId))
				continue;
			var ev = evaluator.evaluate(o.weaponId, o.regularMods, o.legendaryMod, profile, o.level, heroMaxLevel, heroCurLevel);
			if (!ev.hasData)
				continue;

			var item = new ScoredOffer(o, ev);
			var eqSc = (bestEquippedScoreByWeapon != null && bestEquippedScoreByWeapon.exists(o.weaponId)) ? bestEquippedScoreByWeapon.get(o.weaponId) : -1;
			item.isNotableDeal = isNotableDeal(ev, o, eqSc);
			if (eqSc >= 0) {
				var eqPwr = bestEquippedPowerByWeapon != null && bestEquippedPowerByWeapon.exists(o.weaponId) ? bestEquippedPowerByWeapon.get(o.weaponId) : 0;
				var dSc = ev.score - eqSc;
				var pwrBetter = eqPwr > 0 && o.power >= Math.round(eqPwr * 1.05);
				if (dSc >= 8 || (dSc >= 0 && pwrBetter)) {
					item.isUpgradeVsEquipped = true;
					item.vsEquippedLabel = dSc > 0 ? ("+" + dSc) : "+Pwr";
				} else if (dSc == 0) {
					item.vsEquippedLabel = "=";
				} else {
					item.vsEquippedLabel = Std.string(dSc);
				}
			} else {
				item.vsEquippedLabel = "-";
			}

			if (upgradesOnly && !item.isUpgradeVsEquipped)
				continue;
			scored.push(item);
		}
		scored.sort(function(a:ScoredOffer, b:ScoredOffer):Int {
			if (todayOnly && a.isNotableDeal != b.isNotableDeal)
				return a.isNotableDeal ? -1 : 1;
			if (b.eval.score != a.eval.score)
				return b.eval.score - a.eval.score;
			if (b.offer.power != a.offer.power)
				return b.offer.power - a.offer.power;
			return a.offer.startTimeMs < b.offer.startTimeMs ? -1 : 1;
		});
		return scored;
	}

	function resolveModConstant(gm:Dynamic, constant:String):ModEntry {
		if (modCache.exists(constant))
			return modCache.get(constant);
		var result:ModEntry = null;
		try {
			var m:GMModifier = Dictionaries.get(gm.modifiersByConstant, constant);
			if (m != null && m.Constant != null) {
				var mName = GameMasterLocale.getGameMasterSubString("MODIFIER_NAME", m.Constant);
				result = new ModEntry(m.Type, cast m.Level, m.Constant, mName, m.IconName, false);
			}
		} catch (e:Dynamic) {
			var _ = e;
		}
		if (result == null) {
			try {
				var lm:GMLegendaryModifier = Dictionaries.get(gm.legendaryModifiersByConstant, constant);
				if (lm != null && lm.Constant != null) {
					var lName = GameMasterLocale.getGameMasterSubString("LEGENDARY_MODIFIER_NAME", lm.Constant);
					result = new ModEntry("LEGENDARY", 0, lm.Constant, lName, lm.IconName, true);
				}
			} catch (e:Dynamic) {
				var _ = e;
			}
		}
		modCache.set(constant, result);
		return result;
	}

	static function findGameMasterJsonPath():String {
		var candidates = ["Resources/Levels/DB_GameMaster_C.json", "./Resources/Levels/DB_GameMaster_C.json"];
		for (p in candidates) {
			if (FileSystem.exists(p))
				return p;
		}
		return null;
	}

	/** Extracts a top-level JSON array slice `[...]` following `keyToken` without parsing the entire 6MB file. */
	static function extractJsonArray(raw:String, keyToken:String):String {
		var keyPos = raw.indexOf(keyToken);
		if (keyPos < 0)
			return null;
		var start = raw.indexOf("[", keyPos + keyToken.length);
		if (start < 0)
			return null;
		var depth = 0;
		var inStr = false;
		var esc = false;
		var len = raw.length;
		var i = start;
		while (i < len) {
			var ch = StringTools.fastCodeAt(raw, i);
			if (inStr) {
				if (esc) {
					esc = false;
				} else if (ch == 92) { // '\'
					esc = true;
				} else if (ch == 34) { // '"'
					inStr = false;
				}
			} else {
				if (ch == 34) {
					inStr = true;
				} else if (ch == 91) { // '['
					depth++;
				} else if (ch == 93) { // ']'
					depth--;
					if (depth == 0)
						return raw.substring(start, i + 1);
				}
			}
			i++;
		}
		return null;
	}

	static function parseIsoUtcMs(iso:String):Float {
		if (iso == null || iso.length < 19)
			return 0.0;
		var y = Std.parseInt(iso.substr(0, 4));
		var m = Std.parseInt(iso.substr(5, 2));
		var d = Std.parseInt(iso.substr(8, 2));
		var hh = Std.parseInt(iso.substr(11, 2));
		var mm = Std.parseInt(iso.substr(14, 2));
		var ss = Std.parseInt(iso.substr(17, 2));
		if (y == null || m == null || d == null)
			return 0.0;
		var yr = m <= 2 ? (y - 1) : y;
		var era = Math.floor(yr / 400);
		var yoe = yr - era * 400;
		var doy = Math.floor((153 * (m + (m > 2 ? -3 : 9)) + 2) / 5) + d - 1;
		var doe = yoe * 365 + Math.floor(yoe / 4) - Math.floor(yoe / 100) + doy;
		var days:Float = era * 146097.0 + doe - 719468.0;
		var h:Float = hh != null ? hh : 0;
		var mi:Float = mm != null ? mm : 0;
		var s:Float = ss != null ? ss : 0;
		return (((days * 24.0 + h) * 60.0 + mi) * 60.0 + s) * 1000.0;
	}

	static function formatDayMonth(d:Date):String {
		var day = d.getDate();
		var mon = d.getMonth() + 1;
		var dd = day < 10 ? ("0" + day) : Std.string(day);
		var mm = mon < 10 ? ("0" + mon) : Std.string(mon);
		return dd + "/" + mm;
	}
}
