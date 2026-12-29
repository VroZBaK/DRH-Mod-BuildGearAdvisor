package mods.weapon_evaluator;

import mods.weapon_evaluator.Evaluator;
import mods.weapon_evaluator.RatingsDb;
import mods.weapon_evaluator.ShopCalendar;

class PlannerCandidate {
	public var uid:String;
	public var weaponId:Int;
	public var weaponName:String;
	public var source:String; // "EQ", "INV", "SHOP"
	public var dateLabel:String;
	public var isToday:Bool;
	public var level:Int;
	public var power:Int;
	public var price:Int;
	public var currency:String;
	public var isLegendary:Bool;
	public var rarity:String;
	public var regularMods:Array<ModEntry>;
	public var legendaryMod:ModEntry;
	public var eval:EvalResult;
	public var effectiveScore:Float;

	public function new(uid:String, weaponId:Int, weaponName:String, source:String, dateLabel:String, isToday:Bool, level:Int, power:Int,
			price:Int, currency:String, isLegendary:Bool, rarity:String, regularMods:Array<ModEntry>, legendaryMod:ModEntry, eval:EvalResult,
			effectiveScore:Float) {
		this.uid = uid;
		this.weaponId = weaponId;
		this.weaponName = weaponName;
		this.source = source;
		this.dateLabel = dateLabel;
		this.isToday = isToday;
		this.level = level;
		this.power = power;
		this.price = price;
		this.currency = currency;
		this.isLegendary = isLegendary;
		this.rarity = rarity;
		this.regularMods = regularMods;
		this.legendaryMod = legendaryMod;
		this.eval = eval;
		this.effectiveScore = effectiveScore;
	}

	public function legendaryConst():String {
		return legendaryMod != null ? RatingsDb.normalizeKey(legendaryMod.constant) : "";
	}
}

class PlannedLoadout {
	public var titleEn:String;
	public var titleEs:String;
	public var tag:String;
	public var accentColor:Int;
	public var slots:Array<PlannerCandidate>;
	public var slotRoles:Array<String>;
	public var totalGold:Int;
	public var totalGems:Int;
	public var ownedCount:Int;
	public var shopCount:Int;
	public var totalScore:Float;
	public var noteEn:String;
	public var noteEs:String;

	public function new(titleEn:String, titleEs:String, tag:String, accentColor:Int, slots:Array<PlannerCandidate>, slotRoles:Array<String>,
			noteEn:String, noteEs:String) {
		this.titleEn = titleEn;
		this.titleEs = titleEs;
		this.tag = tag;
		this.accentColor = accentColor;
		this.slots = slots;
		this.slotRoles = slotRoles;
		this.noteEn = noteEn;
		this.noteEs = noteEs;
		this.totalGold = 0;
		this.totalGems = 0;
		this.ownedCount = 0;
		this.shopCount = 0;
		this.totalScore = 0.0;
		for (c in slots) {
			if (c == null)
				continue;
			this.totalScore += c.effectiveScore;
			if (c.source == "SHOP") {
				this.shopCount++;
				if (c.currency != null && c.currency.toUpperCase() == "PREMIUM")
					this.totalGems += c.price;
				else
					this.totalGold += c.price;
			} else {
				this.ownedCount++;
			}
		}
	}
}

class LoadoutPlanner {
	/** Generates personalized optimal 3-weapon builds for Ultimate DPS / Tank (on demand). */
	public static function planUltimate(heroName:String, profile:String, owned:Array<PlannerCandidate>, shop:Array<PlannerCandidate>, db:RatingsDb,
			invOnly:Bool):Array<PlannedLoadout> {
		// Filter shop items strictly by value-for-gold vs what the player already owns:
		// never recommend wasting 150k on a mediocre roll (<68) or buying a tiny sidegrade over an owned copy.
		var smartShop = invOnly ? [] : filterWorthwhileShop(owned, shop);
		var allPool = invOnly ? owned.copy() : owned.concat(smartShop);
		var plans:Array<PlannedLoadout> = [];
		var templates = db.getBuilds(heroName, profile);

		// 1. Best achievable Meta build (or freeform top trio) from active pool
		var usedKey = "";
		var bestMain = pickBestOverTemplates(templates, allPool, db, profile, "", invOnly);
		if (bestMain != null) {
			bestMain.tag = invOnly ? "SOLO INV" : "#1 MEJOR";
			bestMain.accentColor = 0xFFD54F;
			if (!invOnly) {
				bestMain.titleEn = "Best Possible Build (Inv + Shop) - " + bestMain.titleEn;
				bestMain.titleEs = "Mejor Build Posible (Inv + Tienda) - " + bestMain.titleEs;
			} else {
				bestMain.titleEn = "Best Build Available NOW (Inventory Only) - " + bestMain.titleEn;
				bestMain.titleEs = "Mejor Build HOY (Solo Inventario) - " + bestMain.titleEs;
			}
			usedKey = loadoutWeaponKey(bestMain.slots);
			plans.push(bestMain);
		}

		// 2. When using Inv + Shop, ALWAYS show "Best Available RIGHT NOW (0 gold)" as Plan #2
		if (!invOnly) {
			var bestNow = pickBestOverTemplates(templates, owned, db, profile, "", true);
			if (bestNow != null) {
				bestNow.tag = "HOY · 0 ORO";
				bestNow.accentColor = 0x66BB6A;
				bestNow.titleEn = "Best You Can Equip RIGHT NOW (Inventory Only)";
				bestNow.titleEs = "Mejor Build Que Podes Equipar HOY (Solo Inventario)";
				plans.push(bestNow);
			}
		}

		// 3. Runner-up distinct alternative (different weapon trio / template)
		var alt = pickBestOverTemplates(templates, allPool, db, profile, usedKey, invOnly);
		if (alt != null && loadoutWeaponKey(alt.slots) != usedKey) {
			alt.tag = "#2 ALT";
			alt.accentColor = 0x4FC3F7;
			alt.titleEn = "Alternative Build - " + alt.titleEn;
			alt.titleEs = "Alternativa Posible - " + alt.titleEs;
			plans.push(alt);
		}

		return plans;
	}

	/** Generates a 6-bracket Ascension / Story progression arsenal (Lv 1 to 100+) across ALL rarities. */
	public static function planLevelingLadder(heroName:String, owned:Array<PlannerCandidate>, shop:Array<PlannerCandidate>, db:RatingsDb,
			invOnly:Bool):Array<PlannedLoadout> {
		var pool = invOnly ? owned.copy() : owned.concat(shop);
		var templates = db.getBuilds(heroName, Evaluator.PROFILE_LEVELING);
		var prefTemplate = templates.length > 0 ? templates[0] : null;

		var brackets:Array<{minLvl:Int, maxLvl:Int, tag:String, en:String, es:String, color:Int}> = [
			{minLvl: 1, maxLvl: 19, tag: "NV 1-19", en: "Level 1-19 (Ascension Start)", es: "Nivel 1-19 (Inicio de Ascension)", color: 0xB0BEC5},
			{minLvl: 20, maxLvl: 34, tag: "NV 20-34", en: "Level 20-34 (Early Story)", es: "Nivel 20-34 (Historia Temprana)", color: 0x81C784},
			{minLvl: 35, maxLvl: 49, tag: "NV 35-49", en: "Level 35-49 (Uncommon / 1 Mod)", es: "Nivel 35-49 (Poco Comun / 1 Mod)", color: 0x4FC3F7},
			{minLvl: 50, maxLvl: 69, tag: "NV 50-69", en: "Level 50-69 (Rare / 2 Mods)", es: "Nivel 50-69 (Raras / 2 Mods)", color: 0xFFB74D},
			{minLvl: 70, maxLvl: 89, tag: "NV 70-89", en: "Level 70-89 (Mid Legendaries 50k)", es: "Nivel 70-89 (Legendarias 50k)", color: 0xCE93D8},
			{minLvl: 90, maxLvl: 150, tag: "NV 90-100+", en: "Level 90-100+ (Endgame Story)", es: "Nivel 90-100+ (Endgame Historia)", color: 0xFFD54F}
		];

		var out:Array<PlannedLoadout> = [];
		for (br in brackets) {
			var inBracket:Array<PlannerCandidate> = [];
			for (c in pool) {
				if (c.level >= br.minLvl && c.level <= br.maxLvl)
					inBracket.push(c);
			}
			// If a bracket has fewer than 3 distinct items (e.g. Inv Only), allow lower-level items <= maxLvl as fallback
			if (inBracket.length < 3) {
				for (c in pool) {
					if (c.level > 0 && c.level < br.minLvl && inBracket.indexOf(c) < 0)
						inBracket.push(c);
				}
			}

			var picked = pickLevelingTrio(inBracket, prefTemplate, db);
			var roles:Array<String> = [];
			for (i in 0...picked.length) {
				if (prefTemplate != null && i < prefTemplate.slots.length && picked[i] != null && picked[i].weaponId == prefTemplate.slots[i].weaponId)
					roles.push(LocaleText.spanish ? prefTemplate.slots[i].roleEs : prefTemplate.slots[i].roleEn);
				else
					roles.push(picked[i] != null && picked[i].eval.subRole != "" ? picked[i].eval.subRole : "Clear");
			}
			var noteEn = picked.length == 0 ? "No weapons found for this level range." : (invOnly ? "From your current inventory/storage." : "Best mix of your inventory + upcoming shop for this level bracket.");
			var noteEs = picked.length == 0 ? "No se encontraron armas para este rango de nivel." : (invOnly ? "Armado solo con tu inventario/baul actual." : "Mejor combinacion de tu inventario + proxima tienda para este rango de nivel.");
			out.push(new PlannedLoadout(br.en, br.es, br.tag, br.color, picked, roles, noteEn, noteEs));
		}
		return out;
	}

	/**
	 * Keeps only Ultimate shop offers that are genuinely worth their gold price and a meaningful
	 * upgrade over whatever the player already owns for that same weapon line.
	 */
	static function filterWorthwhileShop(owned:Array<PlannerCandidate>, shop:Array<PlannerCandidate>):Array<PlannerCandidate> {
		// Track best owned copy per weaponId
		var bestOwnedByWeapon:Map<Int, PlannerCandidate> = new Map();
		for (c in owned) {
			var prev = bestOwnedByWeapon.get(c.weaponId);
			if (prev == null || c.eval.score > prev.eval.score || (c.eval.score == prev.eval.score && c.power > prev.power))
				bestOwnedByWeapon.set(c.weaponId, c);
		}

		var kept:Array<PlannerCandidate> = [];
		for (s in shop) {
			if (!s.eval.hasData)
				continue;
			// Absolute quality floor by price: never suggest burning 100k-150k on a B/C/D roll (<68),
			// nor 50k on a mediocre roll (<64).
			var minScore = s.price >= 100000 ? 68 : (s.price >= 40000 ? 64 : 58);
			if (s.eval.score < minScore)
				continue;

			// Compare against best owned copy of the exact same weapon
			var mine = bestOwnedByWeapon.get(s.weaponId);
			if (mine != null && mine.eval.hasData) {
				var scoreGain = s.eval.score - mine.eval.score;
				var powerGainPct = mine.power > 0 ? ((s.power - mine.power) * 100.0 / mine.power) : 0.0;
				var meaningfulScoreUpgrade = scoreGain >= 10;
				var hugePowerUpgrade = (powerGainPct >= 35.0 && s.eval.score >= mine.eval.score && s.eval.score >= 68);
				if (!meaningfulScoreUpgrade && !hugePowerUpgrade)
					continue;
			}
			kept.push(s);
		}
		return kept;
	}

	/** Scores a candidate for Ultimate (endgame power + roll + legendary priority). */
	public static function ultimateEffectiveScore(eval:EvalResult, level:Int, power:Int, isLegendary:Bool, isOwned:Bool, price:Int):Float {
		var s:Float = eval.hasData ? eval.score : 20.0;
		if (!isLegendary)
			s -= 10.0;
		// Moderate endgame level/power weighting (balanced so roll quality still leads)
		if (level >= 95)
			s += 10.0;
		else if (level >= 85)
			s += 6.0;
		else if (level >= 70)
			s += 2.0;
		else if (level > 0)
			s -= 12.0;

		// Prefer owned items on close calls so you don't spend gold unnecessarily
		if (isOwned)
			s += 3.0;
		else if (price >= 150000 && eval.score < 74)
			s -= 3.0;

		s += Math.min(3.0, power / 2000.0);
		return s;
	}

	/** Scores a candidate for Story / Ascension leveling brackets across all rarities. */
	public static function levelingEffectiveScore(eval:EvalResult, db:RatingsDb, weaponId:Int, level:Int, power:Int, isLegendary:Bool,
			isOwned:Bool):Float {
		var s:Float = 0.0;
		if (eval.hasData) {
			// Common weapons have 0 modifiers (Roll=5), so base line tier & power matter more at low level
			var rule = db.getWeapon(weaponId);
			var baseTier = rule != null ? rule.effectiveTier(Evaluator.PROFILE_LEVELING) : "B";
			var baseBonus:Float = switch (baseTier) {
				case "S": 24.0;
				case "A": 16.0;
				case "B": 8.0;
				default: 2.0;
			};
			s = eval.score + baseBonus;
		} else {
			s = 15.0;
		}
		if (isLegendary)
			s += 6.0;
		if (isOwned)
			s += 4.0;
		// Power/level tie-breaking inside the bracket
		s += (level * 0.25) + Math.min(8.0, power / 250.0);
		return s;
	}

	static function pickBestOverTemplates(templates:Array<HeroBuild>, pool:Array<PlannerCandidate>, db:RatingsDb, profile:String,
			excludeWeaponKey:String, invOnly:Bool):PlannedLoadout {
		if (pool == null || pool.length == 0)
			return null;

		var bestPlan:PlannedLoadout = null;
		var bestMetric:Float = -999999.0;

		// Evaluate each official recommended 3-weapon template against the real pool
		for (t in templates) {
			if (t.slots.length < 3)
				continue;
			var c0 = topForWeapon(pool, t.slots[0].weaponId, 8);
			var c1 = topForWeapon(pool, t.slots[1].weaponId, 8);
			var c2 = topForWeapon(pool, t.slots[2].weaponId, 8);

			// Allow fallback to best general weapons only if one template slot is completely unavailable
			var filled = 0;
			if (c0.length > 0)
				filled++;
			if (c1.length > 0)
				filled++;
			if (c2.length > 0)
				filled++;
			if (filled == 0)
				continue;

			var fallback = topGeneral(pool, 12);
			var list0 = c0.length > 0 ? c0 : fallback;
			var list1 = c1.length > 0 ? c1 : fallback;
			var list2 = c2.length > 0 ? c2 : fallback;

			var trio = solveNonConflictingTrio(list0, list1, list2, false);
			if (trio.length == 0)
				continue;
			if (excludeWeaponKey != "" && loadoutWeaponKey(trio) == excludeWeaponKey)
				continue;

			// Bonus for matching higher-ranked meta templates cleanly
			var metaBonus:Float = (t.rank == 1 ? 18.0 : (t.rank == 2 ? 10.0 : 4.0)) - ((3 - filled) * 14.0);
			var metric = sumScore(trio) + metaBonus;
			if (metric > bestMetric) {
				bestMetric = metric;
				var roles = [
					LocaleText.spanish ? t.slots[0].roleEs : t.slots[0].roleEn,
					LocaleText.spanish ? t.slots[1].roleEs : t.slots[1].roleEn,
					LocaleText.spanish ? t.slots[2].roleEs : t.slots[2].roleEn
				];
				var missingNoteEn = filled < 3 ? " (filled missing slot with your best available weapon)" : "";
				var missingNoteEs = filled < 3 ? " (slot faltante cubierto con tu mejor arma disponible)" : "";
				bestPlan = new PlannedLoadout(t.nameEn, t.nameEs, "", 0xFFD54F, trio, roles,
					(invOnly ? "Best match from your inventory" : "Best match from inventory + upcoming shop") + missingNoteEn + ".",
					(invOnly ? "Mejor armado posible con tu inventario actual" : "Mejor armado posible con tu inventario + proxima tienda")
					+ missingNoteEs + ".");
			}
		}

		// Also check freeform best 3 distinct weapons (in case player has god rolls outside the 3 templates)
		var freeTop = topGeneral(pool, 14);
		var freeTrio = solveNonConflictingTrio(freeTop, freeTop, freeTop, true);
		if (freeTrio.length > 0 && (excludeWeaponKey == "" || loadoutWeaponKey(freeTrio) != excludeWeaponKey)) {
			var freeMetric = sumScore(freeTrio);
			if (bestPlan == null || freeMetric > bestMetric + 14.0) {
				var roles = [for (c in freeTrio) c.eval.subRole != "" ? c.eval.subRole : "DPS"];
				bestPlan = new PlannedLoadout("Highest Raw Score Trio", "Trio de Mayor Puntaje Disponible", "", 0xFFD54F, freeTrio, roles,
					"Highest-scoring combination of 3 distinct weapons available without repeating non-stacking legendaries.",
					"Combinacion de 3 armas distintas con mayor puntaje real disponible, sin repetir legendarios que no stackean.");
			}
		}

		return bestPlan;
	}

	static function pickLevelingTrio(candidates:Array<PlannerCandidate>, prefTemplate:HeroBuild, db:RatingsDb):Array<PlannerCandidate> {
		if (candidates == null || candidates.length == 0)
			return [];
		var ranked = candidates.copy();
		// Prefer weapons from the hero's #1 leveling template via small bonus, while keeping distinct weapons
		var prefIds:Map<Int, Bool> = new Map();
		if (prefTemplate != null) {
			for (s in prefTemplate.slots)
				prefIds.set(s.weaponId, true);
		}
		ranked.sort(function(a:PlannerCandidate, b:PlannerCandidate):Int {
			var sa = a.effectiveScore + (prefIds.exists(a.weaponId) ? 10.0 : 0.0);
			var sb = b.effectiveScore + (prefIds.exists(b.weaponId) ? 10.0 : 0.0);
			if (sb > sa)
				return 1;
			if (sb < sa)
				return -1;
			return b.power - a.power;
		});

		// Keep top 2 candidates per weaponId (max 14 total) for fast non-conflicting solve
		var trimmed:Array<PlannerCandidate> = [];
		var perWeapon:Map<Int, Int> = new Map();
		for (c in ranked) {
			var cnt = perWeapon.exists(c.weaponId) ? perWeapon.get(c.weaponId) : 0;
			if (cnt >= 2)
				continue;
			perWeapon.set(c.weaponId, cnt + 1);
			trimmed.push(c);
			if (trimmed.length >= 14)
				break;
		}
		return solveNonConflictingTrio(trimmed, trimmed, trimmed, true);
	}

	/** Picks up to 3 candidates maximizing score with unique uids and no duplicate non-stacking legendaries. */
	static function solveNonConflictingTrio(l0:Array<PlannerCandidate>, l1:Array<PlannerCandidate>, l2:Array<PlannerCandidate>,
			preferDistinctWeaponIds:Bool):Array<PlannerCandidate> {
		if (l0.length == 0)
			return [];

		var bestTrio:Array<PlannerCandidate> = null;
		var bestScore:Float = -999999.0;

		var n0 = l0.length;
		var n1 = l1.length;
		var n2 = l2.length;

		for (i in 0...n0) {
			var a = l0[i];
			var legA = a.legendaryConst();
			var nsA = legA != "" && Evaluator.isNonStackingLegendary(legA);

			for (j in 0...n1) {
				var b = l1[j];
				if (b.uid == a.uid)
					continue;
				var legB = b.legendaryConst();
				if (nsA && legB == legA)
					continue;
				var nsB = legB != "" && Evaluator.isNonStackingLegendary(legB);

				for (k in 0...n2) {
					var c = l2[k];
					if (c.uid == a.uid || c.uid == b.uid)
						continue;
					var legC = c.legendaryConst();
					if ((nsA && legC == legA) || (nsB && legC == legB))
						continue;

					var sc = a.effectiveScore + b.effectiveScore + c.effectiveScore;
					if (preferDistinctWeaponIds) {
						if (a.weaponId == b.weaponId)
							sc -= 18.0;
						if (a.weaponId == c.weaponId)
							sc -= 18.0;
						if (b.weaponId == c.weaponId)
							sc -= 18.0;
					}
					if (sc > bestScore) {
						bestScore = sc;
						bestTrio = [a, b, c];
					}
				}
			}
		}

		if (bestTrio != null)
			return bestTrio;

		// Fallback if fewer than 3 unique items exist in the pool
		var out:Array<PlannerCandidate> = [];
		var usedUids:Map<String, Bool> = new Map();
		for (list in [l0, l1, l2]) {
			for (c in list) {
				if (!usedUids.exists(c.uid)) {
					usedUids.set(c.uid, true);
					out.push(c);
					break;
				}
			}
		}
		return out;
	}

	static function topForWeapon(pool:Array<PlannerCandidate>, weaponId:Int, limit:Int):Array<PlannerCandidate> {
		var out:Array<PlannerCandidate> = [];
		for (c in pool) {
			if (c.weaponId == weaponId)
				out.push(c);
		}
		out.sort(compareCandidates);
		return out.length > limit ? out.slice(0, limit) : out;
	}

	static function topGeneral(pool:Array<PlannerCandidate>, limit:Int):Array<PlannerCandidate> {
		var sorted = pool.copy();
		sorted.sort(compareCandidates);
		var out:Array<PlannerCandidate> = [];
		var perWeapon:Map<Int, Int> = new Map();
		for (c in sorted) {
			var cnt = perWeapon.exists(c.weaponId) ? perWeapon.get(c.weaponId) : 0;
			if (cnt >= 2)
				continue;
			perWeapon.set(c.weaponId, cnt + 1);
			out.push(c);
			if (out.length >= limit)
				break;
		}
		return out;
	}

	static function compareCandidates(a:PlannerCandidate, b:PlannerCandidate):Int {
		if (b.effectiveScore > a.effectiveScore)
			return 1;
		if (b.effectiveScore < a.effectiveScore)
			return -1;
		return b.power - a.power;
	}

	static function sumScore(list:Array<PlannerCandidate>):Float {
		var s = 0.0;
		for (c in list)
			s += c.effectiveScore;
		return s;
	}

	static function loadoutWeaponKey(slots:Array<PlannerCandidate>):String {
		var ids = [for (c in slots) c.weaponId];
		ids.sort(function(a, b) return a - b);
		return ids.join(",");
	}
}
