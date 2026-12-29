package mods.weapon_evaluator;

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

class RatingsDb {
	public var weapons:Map<Int, WeaponRule> = new Map();
	public var legendaries:Map<String, LegendaryRule> = new Map();
	public var buildsByHero:Map<String, Map<String, Array<HeroBuild>>> = new Map();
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
				heroNames.sort(Reflect.compare);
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
