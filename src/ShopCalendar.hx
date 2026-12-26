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
	public var level:Int;
	public var power:Int;
	public var price:Int;
	public var currency:String;
	public var isLegendaryRarity:Bool;
	public var regularMods:Array<ModEntry>;
	public var legendaryMod:ModEntry;

	public function new(offerId:Int, weaponId:Int, weaponName:String, startTimeMs:Float, endTimeMs:Float, dateLabel:String, level:Int, power:Int,
			price:Int, currency:String, isLegendaryRarity:Bool, regularMods:Array<ModEntry>, legendaryMod:ModEntry) {
		this.offerId = offerId;
		this.weaponId = weaponId;
		this.weaponName = weaponName;
		this.startTimeMs = startTimeMs;
		this.endTimeMs = endTimeMs;
		this.dateLabel = dateLabel;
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

	public function new(offer:ScheduledOffer, eval:EvalResult) {
		this.offer = offer;
		this.eval = eval;
	}
}

class ShopCalendar {
	public var upcomingOffers:Array<ScheduledOffer> = [];
	public var upcomingByWeapon:Map<Int, Array<ScheduledOffer>> = new Map();
	public var totalIndexed:Int = 0;

	public function new() {}

	public function buildFromGameMaster(facade:DBFacade, familyByWeaponId:Map<Int, String>, log:String->Void):Void {
		upcomingOffers = [];
		upcomingByWeapon = new Map();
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
				var startMs = dateTimeMs(offer.StartDate);
				var endMs = offer.EndDate != null ? dateTimeMs(offer.EndDate) : (startMs + 86400000.0);
				// Keep offers that haven't ended yet (today + future)
				if (endMs < nowMs)
					continue;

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

					var sched = new ScheduledOffer(cast offer.Id, wid, wName, startMs, endMs, dateStr, cast det.Level, cast det.WeaponPower,
						priceInt, curr, isLeg, regular, leg);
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
		var list = upcomingByWeapon.get(weaponId);
		if (list == null || list.length == 0)
			return null;
		var best:ScoredOffer = null;
		for (o in list) {
			var ev = evaluator.evaluate(o.weaponId, o.regularMods, o.legendaryMod, profile, o.level);
			if (best == null || ev.score > best.eval.score || (ev.score == best.eval.score && o.power > best.offer.power)) {
				best = new ScoredOffer(o, ev);
			}
		}
		return best;
	}

	public function topUpcoming(evaluator:Evaluator, profile:String, allowedWeaponIds:Map<Int, Bool>, legendaryOnly:Bool, limit:Int):Array<ScoredOffer> {
		var scored:Array<ScoredOffer> = [];
		for (o in upcomingOffers) {
			if (legendaryOnly && !o.isLegendaryRarity)
				continue;
			if (allowedWeaponIds != null && !allowedWeaponIds.exists(o.weaponId))
				continue;
			var ev = evaluator.evaluate(o.weaponId, o.regularMods, o.legendaryMod, profile, o.level);
			if (!ev.hasData)
				continue;
			scored.push(new ScoredOffer(o, ev));
		}
		scored.sort(function(a:ScoredOffer, b:ScoredOffer):Int {
			if (b.eval.score != a.eval.score)
				return b.eval.score - a.eval.score;
			if (b.offer.power != a.offer.power)
				return b.offer.power - a.offer.power;
			return a.offer.startTimeMs < b.offer.startTimeMs ? -1 : 1;
		});
		if (scored.length > limit)
			return scored.slice(0, limit);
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
			// Fallback to legendary lookup below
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

	static function dateTimeMs(d:Date):Float {
		return d.getTime();
	}

	static function formatDayMonth(d:Date):String {
		var day = d.getDate();
		var mon = d.getMonth() + 1;
		var dd = day < 10 ? ("0" + day) : Std.string(day);
		var mm = mon < 10 ? ("0" + mon) : Std.string(mon);
		return dd + "/" + mm;
	}
}
