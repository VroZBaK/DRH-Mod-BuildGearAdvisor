package mods.build_gear_advisor;

import haxe.Json;
import sys.FileSystem;
import sys.io.File;

class ComboRule {
	public var modA:String;
	public var modB:String;
	public var rank:Int;
	public var subRole:String;
	public var rankByProfile:Map<String, Int>;

	public function new(modA:String, modB:String, rank:Int, subRole:String, rankByProfile:Map<String, Int>) {
		this.modA = modA;
		this.modB = modB;
		this.rank = rank;
		this.subRole = subRole;
		this.rankByProfile = rankByProfile;
	}

	public function effectiveRank(profile:String):Int {
		if (rankByProfile != null && rankByProfile.exists(profile))
			return rankByProfile.get(profile);
		return rank;
	}
}

class WeaponRule {
	public var id:Int;
	public var name:String;
	public var hero:String;
	public var weaponTier:String;
	public var weaponTierByProfile:Map<String, String>;
	public var combos:Array<ComboRule>;
	public var legendarySynergy:Array<String>;

	public function new(id:Int, name:String, hero:String, weaponTier:String, weaponTierByProfile:Map<String, String>, combos:Array<ComboRule>,
			legendarySynergy:Array<String>) {
		this.id = id;
		this.name = name;
		this.hero = hero;
		this.weaponTier = weaponTier;
		this.weaponTierByProfile = weaponTierByProfile;
		this.combos = combos;
		this.legendarySynergy = legendarySynergy;
	}

	public function effectiveTier(profile:String):String {
		if (weaponTierByProfile != null && weaponTierByProfile.exists(profile))
			return weaponTierByProfile.get(profile);
		return weaponTier;
	}
}

class LegendaryRule {
	public var tier:String;
	public var tierByProfile:Map<String, String>;
	public var role:String;

	public function new(tier:String, tierByProfile:Map<String, String>, role:String) {
		this.tier = tier;
		this.tierByProfile = tierByProfile;
		this.role = role;
	}

	public function effectiveTier(profile:String):String {
		if (tierByProfile != null && tierByProfile.exists(profile))
			return tierByProfile.get(profile);
		return tier;
	}
}

class BuildSlot {
	public var weaponId:Int;
	public var roleEn:String;
	public var roleEs:String;
	public var modA:String;
	public var modB:String;
	public var legendary:String;

	public function new(weaponId:Int, roleEn:String, roleEs:String, modA:String, modB:String, legendary:String) {
		this.weaponId = weaponId;
		this.roleEn = roleEn;
		this.roleEs = roleEs;
		this.modA = modA;
		this.modB = modB;
		this.legendary = legendary;
	}
}

class HeroBuild {
	public var rank:Int;
	public var nameEn:String;
	public var nameEs:String;
	public var noteEn:String;
	public var noteEs:String;
	public var slots:Array<BuildSlot>;

	public function new(rank:Int, nameEn:String, nameEs:String, noteEn:String, noteEs:String, slots:Array<BuildSlot>) {
		this.rank = rank;
		this.nameEn = nameEn;
		this.nameEs = nameEs;
		this.noteEn = noteEn;
		this.noteEs = noteEs;
		this.slots = slots;
	}
}

class StatMeta {
	public var index:Int;
	public var constant:String;
	public var nameEn:String;
	public var nameEs:String;
	public var iconName:String;

	public function new(index:Int, constant:String, nameEn:String, nameEs:String, iconName:String) {
		this.index = index;
		this.constant = constant;
		this.nameEn = nameEn;
		this.nameEs = nameEs;
		this.iconName = iconName;
	}
}

class StatStep {
	public var statIndex:Int;
	public var cap:Int;

	public function new(statIndex:Int, cap:Int) {
		this.statIndex = statIndex;
		this.cap = cap;
	}
}

class StatProfilePlan {
	public var steps:Array<StatStep>;
	public var noteEn:String;
	public var noteEs:String;
	public var ascNoteEn:String;
	public var ascNoteEs:String;

	public function new(steps:Array<StatStep>, noteEn:String, noteEs:String, ascNoteEn:String, ascNoteEs:String) {
		this.steps = steps;
		this.noteEn = noteEn;
		this.noteEs = noteEs;
		this.ascNoteEn = ascNoteEn;
		this.ascNoteEs = ascNoteEs;
	}

	/** Allocates `totalPoints` (0..300) sequentially across the 4 stats following the priority steps (max 75 each). */
	public function allocate(totalPoints:Int):Array<Int> {
		var alloc = [0, 0, 0, 0];
		var rem = totalPoints;
		if (rem < 0)
			rem = 0;
		if (rem > 300)
			rem = 300;
		for (st in steps) {
			if (rem <= 0)
				break;
			var idx = st.statIndex;
			if (idx < 0 || idx > 3)
				continue;
			var cap = st.cap > 75 ? 75 : st.cap;
			var need = cap - alloc[idx];
			if (need <= 0)
				continue;
			var add = need < rem ? need : rem;
			alloc[idx] += add;
			rem -= add;
		}
		return alloc;
	}

	/**
	 * Spends only currently unspent points (`earned - sum(current)`) in priority order without ever lowering
	 * any already-allocated stat (safe for live auto-leveling in dungeons and town).
	 */
	public function allocateIncremental(current:Array<Int>, earned:Int):Array<Int> {
		var result = current.copy();
		if (result.length != 4)
			return result;
		var spent = result[0] + result[1] + result[2] + result[3];
		var cappedEarned = earned > 300 ? 300 : earned;
		var available = cappedEarned - spent;
		if (available <= 0)
			return result;
		for (st in steps) {
			if (available <= 0)
				break;
			var idx = st.statIndex;
			if (idx < 0 || idx > 3)
				continue;
			var cap = st.cap > 75 ? 75 : st.cap;
			if (result[idx] < cap) {
				var need = cap - result[idx];
				var give = need < available ? need : available;
				result[idx] += give;
				available -= give;
			}
		}
		for (i in 0...4) {
			if (available <= 0)
				break;
			if (result[i] < 75) {
				var need = 75 - result[i];
				var give = need < available ? need : available;
				result[i] += give;
				available -= give;
			}
		}
		return result;
	}
}

class HeroStatGuide {
	public var heroName:String;
	public var stats:Array<StatMeta>;
	public var profiles:Map<String, StatProfilePlan>;

	public function new(heroName:String, stats:Array<StatMeta>, profiles:Map<String, StatProfilePlan>) {
		this.heroName = heroName;
		this.stats = stats;
		this.profiles = profiles;
	}

	public function getProfile(profile:String):StatProfilePlan {
		if (profiles.exists(profile))
			return profiles.get(profile);
		if (profiles.exists("ultimate_dps"))
			return profiles.get("ultimate_dps");
		return null;
	}
}

class RatingsDb {
	public var weapons:Map<Int, WeaponRule> = new Map();
	public var legendaries:Map<String, LegendaryRule> = new Map();
	public var buildsByHero:Map<String, Map<String, Array<HeroBuild>>> = new Map();
	public var statGuidesByHero:Map<String, HeroStatGuide> = new Map();
	public var heroNames:Array<String> = [];
	public var defaultLegendaryTier:String = "B";
	public var loadedCount:Int = 0;
	public var loadedBuildsCount:Int = 0;

	public function new() {}

	public static function normalizeMod(raw:String):String {
		if (raw == null)
			return "";
		var s = StringTools.trim(raw.toUpperCase());
		if (StringTools.startsWith(s, "MODIFIER_"))
			s = s.substr(9);
		if (StringTools.endsWith(s, "_MODIFIER"))
			s = s.substr(0, s.length - 9);
		return switch (s) {
			case "ATTACK_SPEED" | "ATK_SPEED" | "ATK_SPD": "ATKSPD";
			case "COOLDOWN" | "COOLDOWN_REDUCTION" | "CDR": "COOLDOWN_REDUC";
			case "MANA" | "MANA_COST_REDUCTION" | "MANA_REDUC": "MANA_COST";
			case "PIERCING": "PIERCE";
			case "BURN": "BURNING";
			case "CHILL": "CHILLING";
			case "SHOCK": "SHOCKING";
			case "CHARGE_TIME_REDUCTION": "CHARGE_REDUC";
			default: s;
		};
	}

	public static function heroOrderIndex(name:String):Int {
		return switch (normalizeKey(name)) {
			case "BERSERKER": 0;
			case "RANGER": 1;
			case "SORCERER": 2;
			case "BATTLE CHEF" | "BATTLE_CHEF" | "CHEF": 3;
			case "VAMPIRE HUNTER" | "VAMPIRE_HUNTER": 4;
			case "GHOST SAMURAI" | "GHOST_SAMURAI": 5;
			case "PYROMANCER": 6;
			case "DRAGON KNIGHT" | "DRAGON_KNIGHT": 7;
			default: 99;
		};
	}

	public static function normalizeKey(raw:String):String {
		if (raw == null)
			return "";
		return StringTools.trim(raw.toUpperCase());
	}

	public function loadFromResources(resourcesDir:String, log:String->Void):Void {
		var path = resourcesDir + "/ratings.json";
		if (!FileSystem.exists(path)) {
			log("ratings.json not found at " + path);
			return;
		}
		try {
			var parsed:Dynamic = Json.parse(File.getContent(path));
			if (parsed == null)
				return;

			var legBlock:Dynamic = Reflect.field(parsed, "legendaries");
			if (legBlock != null) {
				var defTier:Dynamic = Reflect.field(legBlock, "defaultTier");
				if (defTier != null)
					defaultLegendaryTier = Std.string(defTier).toUpperCase();
				var entries:Dynamic = Reflect.field(legBlock, "entries");
				if (entries != null) {
					for (key in Reflect.fields(entries)) {
						var entry:Dynamic = Reflect.field(entries, key);
						if (entry == null)
							continue;
						var tier = Reflect.field(entry, "tier");
						var role = Reflect.field(entry, "role");
						var byProf:Map<String, String> = new Map();
						var rawProf:Dynamic = Reflect.field(entry, "profiles");
						if (rawProf != null) {
							for (pk in Reflect.fields(rawProf)) {
								var pv = Reflect.field(rawProf, pk);
								if (pv != null)
									byProf.set(pk, Std.string(pv).toUpperCase());
							}
						}
						legendaries.set(normalizeKey(key), new LegendaryRule(tier != null ? Std.string(tier).toUpperCase() : defaultLegendaryTier,
							byProf, role != null ? Std.string(role) : "Effect"));
					}
				}
			}

			var wepBlock:Dynamic = Reflect.field(parsed, "weapons");
			if (wepBlock != null) {
				for (idStr in Reflect.fields(wepBlock)) {
					var id = Std.parseInt(idStr);
					if (id == null)
						continue;
					var w:Dynamic = Reflect.field(wepBlock, idStr);
					if (w == null)
						continue;
					var name:String = Reflect.field(w, "name") != null ? Std.string(Reflect.field(w, "name")) : ("Weapon " + id);
					var hero:String = Reflect.field(w, "hero") != null ? Std.string(Reflect.field(w, "hero")) : "";
					var wTier:String = Reflect.field(w, "weaponTier") != null ? Std.string(Reflect.field(w, "weaponTier")).toUpperCase() : "B";
					var wTierByProf:Map<String, String> = new Map();
					var rawWTierProf:Dynamic = Reflect.field(w, "weaponTierByProfile");
					if (rawWTierProf != null) {
						for (pk in Reflect.fields(rawWTierProf)) {
							var pv = Reflect.field(rawWTierProf, pk);
							if (pv != null)
								wTierByProf.set(pk, Std.string(pv).toUpperCase());
						}
					}
					var combos:Array<ComboRule> = [];
					var rawCombos:Array<Dynamic> = Reflect.field(w, "combos");
					if (rawCombos != null) {
						for (c in rawCombos) {
							if (c == null)
								continue;
							var mods:Array<Dynamic> = Reflect.field(c, "mods");
							if (mods == null || mods.length < 2)
								continue;
							var r:Dynamic = Reflect.field(c, "rank");
							var rankVal:Int = r != null ? Std.int(r) : 3;
							var sr:Dynamic = Reflect.field(c, "subRole");
							var subRoleVal:String = sr != null ? Std.string(sr) : "DPS";
							var rProf:Map<String, Int> = new Map();
							var rawRProf:Dynamic = Reflect.field(c, "rankByProfile");
							if (rawRProf != null) {
								for (pk in Reflect.fields(rawRProf)) {
									var pv = Reflect.field(rawRProf, pk);
									if (pv != null)
										rProf.set(pk, Std.int(pv));
								}
							}
							combos.push(new ComboRule(normalizeMod(Std.string(mods[0])), normalizeMod(Std.string(mods[1])), rankVal, subRoleVal, rProf));
						}
					}
					var syn:Array<String> = [];
					var rawSyn:Array<Dynamic> = Reflect.field(w, "legendarySynergy");
					if (rawSyn != null) {
						for (s in rawSyn) {
							if (s != null)
								syn.push(normalizeKey(Std.string(s)));
						}
					}
					weapons.set(id, new WeaponRule(id, name, hero, wTier, wTierByProf, combos, syn));
					loadedCount++;
				}
			}

			var buildsBlock:Dynamic = Reflect.field(parsed, "builds");
			if (buildsBlock != null) {
				for (heroKey in Reflect.fields(buildsBlock)) {
					var profObj:Dynamic = Reflect.field(buildsBlock, heroKey);
					if (profObj == null)
						continue;
					var profMap:Map<String, Array<HeroBuild>> = new Map();
					for (pk in Reflect.fields(profObj)) {
						var arr:Array<Dynamic> = Reflect.field(profObj, pk);
						if (arr == null)
							continue;
						var list:Array<HeroBuild> = [];
						for (item in arr) {
							if (item == null)
								continue;
							var rk:Dynamic = Reflect.field(item, "rank");
							var nEn:Dynamic = Reflect.field(item, "nameEn");
							var nEs:Dynamic = Reflect.field(item, "nameEs");
							var ntEn:Dynamic = Reflect.field(item, "noteEn");
							var ntEs:Dynamic = Reflect.field(item, "noteEs");
							var rawSlots:Array<Dynamic> = Reflect.field(item, "slots");
							var slots:Array<BuildSlot> = [];
							if (rawSlots != null) {
								for (sl in rawSlots) {
									if (sl == null)
										continue;
									var wid:Dynamic = Reflect.field(sl, "weaponId");
									var mods:Array<Dynamic> = Reflect.field(sl, "mods");
									if (wid == null || mods == null || mods.length < 2)
										continue;
									var rEn:Dynamic = Reflect.field(sl, "roleEn");
									var rEs:Dynamic = Reflect.field(sl, "roleEs");
									var leg:Dynamic = Reflect.field(sl, "legendary");
									slots.push(new BuildSlot(Std.int(wid), rEn != null ? Std.string(rEn) : "", rEs != null ? Std.string(rEs) : "",
										normalizeMod(Std.string(mods[0])), normalizeMod(Std.string(mods[1])),
										leg != null ? normalizeKey(Std.string(leg)) : ""));
								}
							}
							if (slots.length > 0) {
								list.push(new HeroBuild(rk != null ? Std.int(rk) : 1, nEn != null ? Std.string(nEn) : "",
									nEs != null ? Std.string(nEs) : "", ntEn != null ? Std.string(ntEn) : "", ntEs != null ? Std.string(ntEs) : "",
									slots));
								loadedBuildsCount++;
							}
						}
						list.sort(function(a:HeroBuild, b:HeroBuild) return a.rank - b.rank);
						profMap.set(pk, list);
					}
					buildsByHero.set(normalizeKey(heroKey), profMap);
					heroNames.push(heroKey);
				}
				heroNames.sort(function(a:String, b:String):Int {
					return heroOrderIndex(a) - heroOrderIndex(b);
				});
			}

			var statBlock:Dynamic = Reflect.field(parsed, "statBuilds");
			if (statBlock != null) {
				for (heroKey in Reflect.fields(statBlock)) {
					var hObj:Dynamic = Reflect.field(statBlock, heroKey);
					if (hObj == null)
						continue;
					var rawStats:Array<Dynamic> = Reflect.field(hObj, "stats");
					var statsArr:Array<StatMeta> = [];
					if (rawStats != null) {
						for (s in rawStats) {
							if (s == null)
								continue;
							var sIdx:Dynamic = Reflect.field(s, "index");
							var sConst:Dynamic = Reflect.field(s, "constant");
							var sEn:Dynamic = Reflect.field(s, "nameEn");
							var sEs:Dynamic = Reflect.field(s, "nameEs");
							var sIcon:Dynamic = Reflect.field(s, "iconName");
							statsArr.push(new StatMeta(sIdx != null ? Std.int(sIdx) : statsArr.length, sConst != null ? Std.string(sConst) : "",
								sEn != null ? Std.string(sEn) : "", sEs != null ? Std.string(sEs) : "", sIcon != null ? Std.string(sIcon) : ""));
						}
					}
					var profMap:Map<String, StatProfilePlan> = new Map();
					var rawProfs:Dynamic = Reflect.field(hObj, "profiles");
					if (rawProfs != null) {
						for (pk in Reflect.fields(rawProfs)) {
							var pObj:Dynamic = Reflect.field(rawProfs, pk);
							if (pObj == null)
								continue;
							var rawSteps:Array<Dynamic> = Reflect.field(pObj, "steps");
							var stepsArr:Array<StatStep> = [];
							if (rawSteps != null) {
								for (st in rawSteps) {
									if (st == null)
										continue;
									var stIdx:Dynamic = Reflect.field(st, "stat");
									var stCap:Dynamic = Reflect.field(st, "cap");
									if (stIdx != null && stCap != null)
										stepsArr.push(new StatStep(Std.int(stIdx), Std.int(stCap)));
								}
							}
							var nEn:Dynamic = Reflect.field(pObj, "noteEn");
							var nEs:Dynamic = Reflect.field(pObj, "noteEs");
							var aEn:Dynamic = Reflect.field(pObj, "ascNoteEn");
							var aEs:Dynamic = Reflect.field(pObj, "ascNoteEs");
							profMap.set(pk, new StatProfilePlan(stepsArr, nEn != null ? Std.string(nEn) : "", nEs != null ? Std.string(nEs) : "",
								aEn != null ? Std.string(aEn) : "", aEs != null ? Std.string(aEs) : ""));
						}
					}
					if (statsArr.length == 4)
						statGuidesByHero.set(normalizeKey(heroKey), new HeroStatGuide(heroKey, statsArr, profMap));
				}
			}

			log("loaded " + loadedCount + " weapons & " + loadedBuildsCount + " builds from ratings.json");
		} catch (e:Dynamic) {
			log("failed to parse ratings.json: " + e);
		}
	}

	public function getWeapon(id:Int):WeaponRule {
		return weapons.get(id);
	}

	public function getBuilds(heroName:String, profile:String):Array<HeroBuild> {
		var hk = normalizeKey(heroName);
		if (!buildsByHero.exists(hk))
			return [];
		var pm = buildsByHero.get(hk);
		if (pm.exists(profile))
			return pm.get(profile);
		if (pm.exists("ultimate_dps"))
			return pm.get("ultimate_dps");
		return [];
	}

	public function getStatGuide(heroName:String):HeroStatGuide {
		var hk = normalizeKey(heroName);
		return statGuidesByHero.exists(hk) ? statGuidesByHero.get(hk) : null;
	}

	public function getLegendary(constant:String, displayName:String):LegendaryRule {
		var k1 = normalizeKey(constant);
		if (k1 != "" && legendaries.exists(k1))
			return legendaries.get(k1);
		var k2 = normalizeKey(displayName);
		if (k2 != "" && legendaries.exists(k2))
			return legendaries.get(k2);
		for (key in legendaries.keys()) {
			if ((k1 != "" && k1.indexOf(key) >= 0) || (k2 != "" && k2.indexOf(key) >= 0))
				return legendaries.get(key);
		}
		return new LegendaryRule(defaultLegendaryTier, new Map(), "Legendary");
	}
}
