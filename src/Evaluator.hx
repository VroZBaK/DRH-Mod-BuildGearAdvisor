package mods.build_gear_advisor;

import mods.build_gear_advisor.RatingsDb;

class ModEntry {
	public var type:String;
	public var stars:Int;
	public var constant:String;
	public var displayName:String;
	public var iconName:String;
	public var isLegendary:Bool;

	public function new(type:String, stars:Int, constant:String, displayName:String, iconName:String, isLegendary:Bool = false) {
		this.type = isLegendary ? "LEGENDARY" : RatingsDb.normalizeMod(type);
		this.stars = stars;
		this.constant = constant != null ? constant : "";
		this.displayName = displayName != null ? displayName : "";
		this.iconName = iconName != null ? iconName : "";
		this.isLegendary = isLegendary;
	}

	public function shortLabel():String {
		if (isLegendary)
			return displayName != "" ? displayName : constant;
		return LocaleText.modName(type) + " [" + stars + "*]";
	}
}

class BisPair {
	public var modA:String;
	public var modB:String;

	public function new(modA:String, modB:String) {
		this.modA = modA;
		this.modB = modB;
	}
}

class CompareRow {
	public var slot:Int;
	public var equippedName:String;
	public var verdict:String;
	public var sameLine:Bool;
	public var isSameItem:Bool;
	public var equippedScore:Int;
	public var candidateScore:Int;
	public var equippedTier:String;
	public var candidateTier:String;
	public var equippedPower:Int;
	public var candidatePower:Int;
	public var summary:String;

	public function new(slot:Int, equippedName:String, verdict:String, sameLine:Bool, isSameItem:Bool, equippedScore:Int, candidateScore:Int,
			equippedTier:String, candidateTier:String, equippedPower:Int, candidatePower:Int, summary:String) {
		this.slot = slot;
		this.equippedName = equippedName;
		this.verdict = verdict;
		this.sameLine = sameLine;
		this.isSameItem = isSameItem;
		this.equippedScore = equippedScore;
		this.candidateScore = candidateScore;
		this.equippedTier = equippedTier;
		this.candidateTier = candidateTier;
		this.equippedPower = equippedPower;
		this.candidatePower = candidatePower;
		this.summary = summary;
	}
}

class EvalResult {
	public var weaponId:Int;
	public var profile:String;
	public var score:Int;
	public var tier:String;
	public var weaponLineTier:String;
	public var subRole:String;
	public var matchedRank:Int;
	public var comboLine:String;
	public var comboPrefix:String;
	public var comboMods:Array<ModEntry>;
	public var bisHintLine:String;
	public var bisPairs:Array<BisPair>;
	public var legendaryLine:String;
	public var legendaryConstant:String;
	public var legendaryIcon:String;
	public var breakdownLine:String;
	public var hasData:Bool;
	public var hasLegendary:Bool;
	public var iconNames:Array<String>;
	public var heroName:String = "";
	public var familyLabel:String = "";
	public var compareNote:String = "";
	public var stackWarningLine:String = "";
	public var shopForecastLine:String = "";
	public var shopForecastBest:Bool = false;
	public var wishlistTag:String = "";
	public var comparisons:Array<CompareRow> = [];

	public function new(weaponId:Int, profile:String, score:Int, tier:String, weaponLineTier:String, subRole:String, matchedRank:Int,
			comboLine:String, comboPrefix:String, comboMods:Array<ModEntry>, bisHintLine:String, bisPairs:Array<BisPair>, legendaryLine:String,
			legendaryConstant:String, legendaryIcon:String, breakdownLine:String, hasData:Bool, hasLegendary:Bool, iconNames:Array<String>) {
		this.weaponId = weaponId;
		this.profile = profile;
		this.score = score;
		this.tier = tier;
		this.weaponLineTier = weaponLineTier;
		this.subRole = subRole;
		this.matchedRank = matchedRank;
		this.comboLine = comboLine;
		this.comboPrefix = comboPrefix;
		this.comboMods = comboMods != null ? comboMods : [];
		this.bisHintLine = bisHintLine;
		this.bisPairs = bisPairs != null ? bisPairs : [];
		this.legendaryLine = legendaryLine;
		this.legendaryConstant = legendaryConstant;
		this.legendaryIcon = legendaryIcon != null ? legendaryIcon : "";
		this.breakdownLine = breakdownLine;
		this.hasData = hasData;
		this.hasLegendary = hasLegendary;
		this.iconNames = iconNames;
	}

	public function signature():String {
		var parts = [
			Std.string(weaponId),
			profile,
			Std.string(score),
			tier,
			weaponLineTier,
			subRole,
			comboLine,
			bisHintLine,
			legendaryLine,
			legendaryIcon,
			breakdownLine,
			heroName,
			familyLabel,
			compareNote,
			stackWarningLine,
			shopForecastLine,
			shopForecastBest ? "1" : "0",
			wishlistTag,
			iconNames.join(",")
		];
		for (c in comparisons) {
			parts.push(c.slot + ":" + c.verdict + ":" + c.equippedScore + ":" + c.candidatePower + ":" + c.equippedPower);
		}
		return parts.join("|");
	}
}

class Evaluator {
	public static inline final PROFILE_ULT_DPS = "ultimate_dps";
	public static inline final PROFILE_ULT_TANK = "ultimate_tank";
	public static inline final PROFILE_LEVELING = "leveling";

	/** Weapons at or above this level are treated as endgame/max-level for XP modifiers like Brain Trust. */
	static inline final HIGH_LEVEL_THRESHOLD = 95;

	var db:RatingsDb;

	public function new(db:RatingsDb) {
		this.db = db;
	}

	public static function isNonStackingLegendary(constant:String):Bool {
		return switch (RatingsDb.normalizeKey(constant)) {
			case "BARRIER" | "COVER" | "COMPREHENSION" | "BRAIN_TRUST" | "MIDAS_TOUCH": true;
			default: false;
		};
	}

	public function hasWeaponData(weaponId:Int):Bool {
		return db.getWeapon(weaponId) != null;
	}

	public function evaluate(weaponId:Int, regularMods:Array<ModEntry>, legendary:ModEntry, profile:String = PROFILE_ULT_DPS,
			weaponLevel:Int = -1, heroMaxLevel:Int = 100, heroCurLevel:Int = -1):EvalResult {
		var icons:Array<String> = [];
		for (m in regularMods) {
			if (m != null && m.iconName != "")
				icons.push(m.iconName);
		}
		var legIcon = legendary != null ? legendary.iconName : "";
		if (legIcon != "")
			icons.push(legIcon);

		var legConst = legendary != null ? RatingsDb.normalizeKey(legendary.constant) : "";
		var rule = db.getWeapon(weaponId);
		var hasLeg = legendary != null;
		var cap = heroMaxLevel < 100 ? 100 : (heroMaxLevel > 150 ? 150 : heroMaxLevel);
		if (rule == null) {
			var legEval = scoreLegendary(legendary, null, profile, weaponLevel, cap, heroCurLevel);
			var unratedLine = LocaleText.t("Not in ratings.json yet", "Sin datos en ratings.json");
			return new EvalResult(weaponId, profile, 0, "?", "?", "", 0, unratedLine, unratedLine, [], "", [], legEval.text, legConst, legIcon,
				hasLeg ? ("Leg +" + legEval.points) : "", false, hasLeg, icons);
		}

		// 1. Regular modifier combo score (up to 70 pts)
		var comboPts = 5;
		var matchedRank = 0;
		var subRole = "";
		var comboLine = LocaleText.t("No synergy combo", "Sin combo recomendado");
		var comboPrefix = "";
		var comboMods:Array<ModEntry> = [];

		var bestCombo:ComboRule = null;
		var bestEffRank = 99;
		var bestPairA:ModEntry = null;
		var bestPairB:ModEntry = null;

		if (regularMods.length >= 2) {
			for (c in rule.combos) {
				var pair = matchPair(c, regularMods);
				if (pair != null) {
					var effRank = c.effectiveRank(profile);
					if (bestCombo == null || effRank < bestEffRank) {
						bestCombo = c;
						bestEffRank = effRank;
						bestPairA = pair.a;
						bestPairB = pair.b;
					}
				}
			}
		}

		if (bestCombo != null) {
			matchedRank = bestEffRank;
			subRole = bestCombo.subRole;
			var rankBase = rankPoints(bestEffRank);
			var avgStars = (clampStars(bestPairA.stars) + clampStars(bestPairB.stars)) / 2.0;
			var starPts = Math.round(((avgStars - 1.0) / 4.0) * 28.0);
			comboPts = rankBase + starPts;
			var tag = bestEffRank == 1 ? "#1 BiS" : ("#" + bestEffRank);
			comboPrefix = tag + ": ";
			comboMods = [bestPairA, bestPairB];
			comboLine = comboPrefix + bestPairA.shortLabel() + " + " + bestPairB.shortLabel();
		} else if (regularMods.length > 0) {
			var bestSingle:ModEntry = null;
			var bestSingleRank = 99;
			var singleRole = "";
			for (m in regularMods) {
				for (c in rule.combos) {
					if (c.modA == m.type || c.modB == m.type) {
						var effRank = c.effectiveRank(profile);
						if (effRank < bestSingleRank || (effRank == bestSingleRank && (bestSingle == null || m.stars > bestSingle.stars))) {
							bestSingleRank = effRank;
							bestSingle = m;
							singleRole = c.subRole;
						}
					}
				}
			}
			if (bestSingle != null) {
				var singleBase = bestSingleRank == 1 ? 18 : (bestSingleRank <= 3 ? 14 : 10);
				var singleStars = Math.round(((clampStars(bestSingle.stars) - 1.0) / 4.0) * 14.0);
				comboPts = singleBase + singleStars;
				subRole = singleRole;
				comboPrefix = LocaleText.t("1/2 useful: ", "1/2 util: ");
				comboMods = [bestSingle];
				comboLine = comboPrefix + bestSingle.shortLabel();
			} else {
				var names = [for (m in regularMods) m.shortLabel()];
				comboPrefix = LocaleText.t("Off-meta: ", "Fuera de meta: ");
				comboMods = regularMods.copy();
				comboLine = comboPrefix + names.join(" + ");
			}
		} else {
			comboLine = LocaleText.t("No modifiers", "Sin modificadores");
			comboPrefix = comboLine;
		}

		// Target BiS hint when weapon is not already a #1 combo
		var bisPairs = matchedRank == 1 ? [] : buildBisPairs(rule, profile);
		var bisHint = bisPairs.length == 0 ? "" : formatBisHint(bisPairs);

		// 2. Weapon line tier score (up to 15 pts), profile-aware
		var effLineTier = rule.effectiveTier(profile);
		var linePts = weaponTierPoints(effLineTier);

		// 3. Legendary score (up to 15 pts), profile & hero-cap aware
		var legEval = scoreLegendary(legendary, rule, profile, weaponLevel, cap, heroCurLevel);
		var legPts = legEval.points;

		// 4. Ascension / Max-Level scaling penalty for Ultimate profiles (DRH Power scales as Level^1.5)
		var lvlPenalty = 0;
		if (profile != PROFILE_LEVELING && weaponLevel > 0 && weaponLevel < cap) {
			var powerRatio = Math.pow(weaponLevel / cap, 1.5);
			lvlPenalty = Math.round((1.0 - powerRatio) * 40.0);
			if (lvlPenalty > 28)
				lvlPenalty = 28;
		}

		var total = comboPts + linePts + legPts - lvlPenalty;
		if (total > 100)
			total = 100;
		if (total < 0)
			total = 0;

		var tier = tierFromScore(total);
		var breakdown = "Roll " + comboPts + "/70  |  Base " + linePts + "/15  |  Leg " + legPts + "/15";
		if (lvlPenalty > 0)
			breakdown += "  |  " + LocaleText.t("Lv ", "Nv ") + weaponLevel + "/" + cap + " (-" + lvlPenalty + ")";

		return new EvalResult(weaponId, profile, total, tier, effLineTier, subRole, matchedRank, comboLine, comboPrefix, comboMods, bisHint,
			bisPairs, legEval.text, legConst, legIcon, breakdown, true, hasLeg, icons);
	}

	public static function buildBisPairs(rule:WeaponRule, profile:String):Array<BisPair> {
		var out:Array<BisPair> = [];
		if (rule == null || rule.combos.length == 0)
			return out;
		var bestRank = 99;
		for (c in rule.combos) {
			var r = c.effectiveRank(profile);
			if (r < bestRank)
				bestRank = r;
		}
		for (c in rule.combos) {
			if (c.effectiveRank(profile) == bestRank) {
				out.push(new BisPair(c.modA, c.modB));
				if (out.length >= 2)
					break;
			}
		}
		return out;
	}

	static function formatBisHint(pairs:Array<BisPair>):String {
		var topPairs:Array<String> = [];
		for (p in pairs)
			topPairs.push(LocaleText.modName(p.modA) + " + " + LocaleText.modName(p.modB));
		return LocaleText.t("Target BiS: ", "Buscar BiS: ") + topPairs.join("  /  ");
	}

	public static function compareAgainst(slot:Int, eqName:String, eqEval:EvalResult, eqPower:Int, candEval:EvalResult, candPower:Int,
			sameLine:Bool, isSameItem:Bool):CompareRow {
		if (isSameItem) {
			return new CompareRow(slot, eqName, "EQUIPPED", sameLine, true, eqEval.score, candEval.score, eqEval.tier, candEval.tier, eqPower,
				candPower, LocaleText.t("Currently equipped", "Equipada actualmente"));
		}

		var deltaScore = candEval.score - eqEval.score;
		var hasPower = eqPower > 0 && candPower > 0;
		var powerPct = hasPower ? ((candPower - eqPower) * 100.0 / eqPower) : 0.0;
		var bothRated = eqEval.hasData && candEval.hasData;

		var verdict = "EQUAL";
		var reason = "";

		if (!bothRated) {
			if (powerPct >= 5.0) {
				verdict = "UPGRADE";
				reason = LocaleText.t("Higher power (unrated roll)", "Mas poder (roll sin datos)");
			} else if (powerPct <= -5.0) {
				verdict = "DOWNGRADE";
				reason = LocaleText.t("Lower power (unrated roll)", "Menor poder (roll sin datos)");
			} else {
				verdict = "EQUAL";
				reason = LocaleText.t("Similar power (unrated)", "Poder similar (sin datos)");
			}
		} else {
			if (deltaScore >= 8) {
				if (powerPct <= -18.0) {
					verdict = "SIDEGRADE";
					reason = LocaleText.t("Much better roll, lower power", "Mejor roll, pero menos poder");
				} else {
					verdict = "UPGRADE";
					reason = LocaleText.t("Better roll", "Mejor roll") + (powerPct >= 5.0 ? LocaleText.t(" & power", " y poder") : "");
				}
			} else if (deltaScore <= -8) {
				if (powerPct >= 18.0) {
					verdict = "SIDEGRADE";
					reason = LocaleText.t("Higher power, weaker roll", "Mas poder, pero peor roll");
				} else {
					verdict = "DOWNGRADE";
					reason = LocaleText.t("Weaker roll", "Peor roll");
				}
			} else {
				if (powerPct >= 5.0) {
					verdict = "UPGRADE";
					reason = LocaleText.t("Similar roll, higher power", "Roll similar, mas poder");
				} else if (powerPct <= -5.0) {
					verdict = "DOWNGRADE";
					reason = LocaleText.t("Similar roll, lower power", "Roll similar, menos poder");
				} else if (deltaScore > 0) {
					verdict = "UPGRADE";
					reason = LocaleText.t("Slightly better roll", "Roll ligeramente mejor");
				} else if (deltaScore < 0) {
					verdict = "DOWNGRADE";
					reason = LocaleText.t("Slightly weaker roll", "Roll ligeramente peor");
				} else {
					verdict = "EQUAL";
					reason = LocaleText.t("Equivalent weapon", "Arma equivalente");
				}
			}
		}

		if (!sameLine && verdict == "UPGRADE") {
			reason += LocaleText.t(" (other line)", " (otra rama)");
		}

		return new CompareRow(slot, eqName, verdict, sameLine, false, eqEval.score, candEval.score, eqEval.tier, candEval.tier, eqPower, candPower,
			reason);
	}

	function scoreLegendary(legendary:ModEntry, rule:WeaponRule, profile:String, weaponLevel:Int, heroMaxLevel:Int,
			heroCurLevel:Int):{points:Int, text:String} {
		if (legendary == null)
			return {points: 0, text: ""};
		var lr = db.getLegendary(legendary.constant, legendary.displayName);
		var effTier = lr.effectiveTier(profile);
		var note = "";

		var cKey = RatingsDb.normalizeKey(legendary.constant);
		var atCap = (heroCurLevel > 0 && heroCurLevel >= heroMaxLevel)
			|| (heroCurLevel <= 0 && weaponLevel >= HIGH_LEVEL_THRESHOLD && heroMaxLevel <= 100);
		if (cKey == "BRAIN_TRUST" && atCap && profile != PROFILE_LEVELING) {
			effTier = "D";
			note = " (Max Lvl)";
		}

		var pts = switch (effTier) {
			case "S": 12;
			case "A": 9;
			case "B": 6;
			case "C": 3;
			case "D": 1;
			default: 6;
		};
		var hasSynergy = false;
		if (rule != null && rule.legendarySynergy.length > 0 && effTier != "D") {
			var dKey = RatingsDb.normalizeKey(legendary.displayName);
			for (s in rule.legendarySynergy) {
				if ((cKey != "" && cKey.indexOf(s) >= 0) || (dKey != "" && dKey.indexOf(s) >= 0)) {
					hasSynergy = true;
					break;
				}
			}
		}
		if (hasSynergy)
			pts += 3;
		var label = legendary.shortLabel() + " [" + effTier + (hasSynergy ? " +Syn" : "") + "]" + note;
		return {points: pts, text: label};
	}

	static function matchPair(rule:ComboRule, mods:Array<ModEntry>):{a:ModEntry, b:ModEntry} {
		for (i in 0...mods.length) {
			for (j in (i + 1)...mods.length) {
				var a = mods[i];
				var b = mods[j];
				var direct = (rule.modA == "ANY" || rule.modA == a.type) && (rule.modB == "ANY" || rule.modB == b.type);
				var swapped = (rule.modA == "ANY" || rule.modA == b.type) && (rule.modB == "ANY" || rule.modB == a.type);
				if (direct || swapped)
					return {a: a, b: b};
			}
		}
		return null;
	}

	static function rankPoints(rank:Int):Int {
		return switch (rank) {
			case 1: 42;
			case 2: 36;
			case 3: 31;
			case 4: 26;
			default: 22;
		};
	}

	static function weaponTierPoints(tier:String):Int {
		return switch (tier) {
			case "S": 15;
			case "A": 11;
			case "B": 7;
			case "C": 3;
			default: 7;
		};
	}

	public static function tierFromScore(score:Int):String {
		if (score >= 90)
			return "S+";
		if (score >= 78)
			return "S";
		if (score >= 64)
			return "A";
		if (score >= 48)
			return "B";
		if (score >= 30)
			return "C";
		return "D";
	}

	public static function tierColor(tier:String):Int {
		return switch (tier) {
			case "S+": 0xFFD54F;
			case "S": 0xFFA726;
			case "A": 0x66BB6A;
			case "B": 0x4FC3F7;
			case "C": 0xBDBDBD;
			case "D": 0xEF5350;
			default: 0x90A4AE;
		};
	}

	static function clampStars(stars:Int):Int {
		if (stars < 1)
			return 1;
		if (stars > 5)
			return 5;
		return stars;
	}
}
