package mods.weapon_evaluator;

import facade.DBFacade;
import facade.GameMasterLocale;
import gameMasterDictionary.GMLegendaryModifier;
import gameMasterDictionary.GMModifier;
import gameMasterDictionary.GMOffer;
import gameMasterDictionary.GMOfferDetail;
import mods.weapon_evaluator.Evaluator;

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
	public var isLegendaryRarity:Bool;
	public var regularMods:Array<ModEntry>;
	public var legendaryMod:ModEntry;

	public function new(offerId:Int, weaponId:Int, weaponName:String, startTimeMs:Float, endTimeMs:Float, dateLabel:String, isToday:Bool, level:Int,
			power:Int, price:Int, currency:String, isLegendaryRarity:Bool, regularMods:Array<ModEntry>, legendaryMod:ModEntry) {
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

class ScoredOffer {
	public var offer:ScheduledOffer;
	public var eval:EvalResult;
	public var vsEquippedLabel:String = "";
	public var isUpgradeVsEquipped:Bool = false;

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

	public function new() {}

	public function clearCache():Void {
		bestCache = new Map();
	}

	public function buildFromGameMaster(facade:DBFacade, familyByWeaponId:Map<Int, String>, log:String->Void):Void {
		upcomingOffers = [];
		upcomingByWeapon = new Map();
		bestCache = new Map();
		totalIndexed = 0;

		if (facade == null || facade.gameMaster == null || facade.gameMaster.Offers == null) {
			log("ShopCalendar: gameMaster.Offers not available");
			return;
		}

		var nowMs = Date.now().getTime();
		var gm = facade.gameMaster;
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

					var regular:Array<ModEntry> = [];
					var leg:ModEntry = null;
					var rawMods = [det.Modifier1, det.Modifier2, det.Modifier3];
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
					var rarity = det.Rarity != null ? det.Rarity.toUpperCase() : (offer.Rarity != null ? offer.Rarity.toUpperCase() : "");
					var isLeg = (rarity == "LEGENDARY") || (leg != null);

					var sched = new ScheduledOffer(cast offer.Id, wid, wName, startMs, endMs, dateStr, isToday, cast det.Level,
						cast det.WeaponPower, priceInt, curr, isLeg, regular, leg);
					upcomingOffers.push(sched);
					if (!upcomingByWeapon.exists(wid))
						upcomingByWeapon.set(wid, []);
					upcomingByWeapon.get(wid).push(sched);
					totalIndexed++;
				}
			}
			log("ShopCalendar: indexed " + totalIndexed + " upcoming weapon offers");
		} catch (e:Dynamic) {
			log("ShopCalendar build error: " + e);
		}
	}

	public function bestUpcomingForWeapon(weaponId:Int, evaluator:Evaluator, profile:String):ScoredOffer {
		var key = profile + ":" + weaponId;
		if (bestCache.exists(key))
			return bestCache.get(key);
		var list = upcomingByWeapon.get(weaponId);
		if (list == null || list.length == 0) {
			bestCache.set(key, null);
			return null;
		}
		var best:ScoredOffer = null;
		for (o in list) {
			var ev = evaluator.evaluate(o.weaponId, o.regularMods, o.legendaryMod, profile, o.level);
			if (best == null || ev.score > best.eval.score || (ev.score == best.eval.score && o.power > best.offer.power)) {
				best = new ScoredOffer(o, ev);
			}
		}
		bestCache.set(key, best);
		return best;
	}

	public function weaponIdsForFilter(allowedWeaponIds:Map<Int, Bool>, legendaryOnly:Bool):Array<{id:Int, name:String}> {
		var seen:Map<Int, String> = new Map();
		for (o in upcomingOffers) {
			if (legendaryOnly && !o.isLegendaryRarity)
				continue;
			if (allowedWeaponIds != null && !allowedWeaponIds.exists(o.weaponId))
				continue;
			if (!seen.exists(o.weaponId))
				seen.set(o.weaponId, o.weaponName);
		}
		var out:Array<{id:Int, name:String}> = [];
		for (wid in seen.keys())
			out.push({id: wid, name: seen.get(wid)});
		out.sort(function(a, b) return Reflect.compare(a.name, b.name));
		return out;
	}

	public function countNotableToday(evaluator:Evaluator, profile:String, allowedWeaponIds:Map<Int, Bool>,
			bestEquippedScoreByWeapon:Map<Int, Int>):Int {
		var count = 0;
		for (o in upcomingOffers) {
			if (!o.isToday)
				continue;
			if (allowedWeaponIds != null && !allowedWeaponIds.exists(o.weaponId))
				continue;
			var ev = evaluator.evaluate(o.weaponId, o.regularMods, o.legendaryMod, profile, o.level);
			if (!ev.hasData)
				continue;
			var eqScore = bestEquippedScoreByWeapon != null && bestEquippedScoreByWeapon.exists(o.weaponId) ? bestEquippedScoreByWeapon.get(o.weaponId) : -1;
			var goodRoll = ev.score >= 78 || (ev.score >= 68 && o.price <= 50000);
			var strongUpgrade = eqScore >= 0 && ev.score >= eqScore + 8 && ev.score >= 68;
			if (goodRoll || strongUpgrade)
				count++;
		}
		return count;
	}

	public function queryUpcoming(evaluator:Evaluator, profile:String, allowedWeaponIds:Map<Int, Bool>, filterWeaponId:Int, legendaryOnly:Bool,
			upgradesOnly:Bool, bestEquippedScoreByWeapon:Map<Int, Int>, bestEquippedPowerByWeapon:Map<Int, Int>):Array<ScoredOffer> {
		var scored:Array<ScoredOffer> = [];
		for (o in upcomingOffers) {
			if (legendaryOnly && !o.isLegendaryRarity)
				continue;
			if (filterWeaponId > 0 && o.weaponId != filterWeaponId)
				continue;
			if (allowedWeaponIds != null && !allowedWeaponIds.exists(o.weaponId))
				continue;
			var ev = evaluator.evaluate(o.weaponId, o.regularMods, o.legendaryMod, profile, o.level);
			if (!ev.hasData)
				continue;

			var item = new ScoredOffer(o, ev);
			if (bestEquippedScoreByWeapon != null && bestEquippedScoreByWeapon.exists(o.weaponId)) {
				var eqSc = bestEquippedScoreByWeapon.get(o.weaponId);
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
			if (b.eval.score != a.eval.score)
				return b.eval.score - a.eval.score;
			if (b.offer.power != a.offer.power)
				return b.offer.power - a.offer.power;
			return a.offer.startTimeMs < b.offer.startTimeMs ? -1 : 1;
		});
		return scored;
	}

	static function resolveModConstant(gm:Dynamic, constant:String):ModEntry {
		try {
			var m:GMModifier = gm.modifiersByConstant.itemFor(constant);
			if (m != null) {
				var mName = GameMasterLocale.getGameMasterSubString("MODIFIER_NAME", m.Constant);
				return new ModEntry(m.Type, cast m.Level, m.Constant, mName, m.IconName, false);
			}
		} catch (e:Dynamic) {
			var _ = e;
		}
		try {
			var lm:GMLegendaryModifier = gm.legendaryModifiersByConstant.itemFor(constant);
			if (lm != null) {
				var lName = GameMasterLocale.getGameMasterSubString("LEGENDARY_MODIFIER_NAME", lm.Constant);
				return new ModEntry("LEGENDARY", 0, lm.Constant, lName, lm.IconName, true);
			}
		} catch (e:Dynamic) {
			var _ = e;
		}
		return null;
	}

	static function formatDayMonth(d:Date):String {
		var day = d.getDate();
		var mon = d.getMonth() + 1;
		var dd = day < 10 ? ("0" + day) : Std.string(day);
		var mm = mon < 10 ? ("0" + mon) : Std.string(mon);
		return dd + "/" + mm;
	}
}
