package mods.build_gear_advisor.ui;

import facade.DBFacade;
import gameMasterDictionary.GMLegendaryModifier;
import gameMasterDictionary.GMModifier;
import gameMasterDictionary.GMWeaponItem;
import mods.api.Context;
import mods.api.Dictionaries;
import mods.build_gear_advisor.RatingsDb;
import openfl.display.Bitmap;
import openfl.display.DisplayObjectContainer;
import openfl.display.MovieClip;
import openfl.display.Sprite;

/** Loads official modifier and weapon icons through API 1.8 `context.art` with zero per-frame work. */
class IconLoader {
	public static inline final MODIFIER_SWF = "Resources/Art2D/Icons/Modifier/db_icons_modifier.swf";
	public static inline final STATS_SWF = "Resources/Art2D/Icons/Stats/db_icon_stats.swf";
	public static inline final PET_SWF = "Resources/Art2D/Icons/Avatars/db_icons_pet_avatars.swf";
	public static inline final ITEMS_SWF = "Resources/Art2D/Icons/Items/db_icons_items.swf";

	static var missing:Map<String, Bool> = new Map();
	static var iconByModType:Map<String, String> = new Map();
	static var iconByLegendary:Map<String, String> = new Map();
	static var initialized:Bool = false;

	/** Builds modifier-type and legendary-constant -> official SWF IconName maps once on ready(). */
	public static function initFromGameMaster(facade:DBFacade):Void {
		if (facade == null || facade.gameMaster == null)
			return;
		var gm = facade.gameMaster;
		if (gm.Modifiers != null) {
			for (i in 0...gm.Modifiers.length) {
				var m:GMModifier = gm.Modifiers[i];
				if (m == null || m.Type == null || m.IconName == null || m.IconName == "")
					continue;
				var key = RatingsDb.normalizeMod(m.Type);
				if (!iconByModType.exists(key))
					iconByModType.set(key, m.IconName);
			}
		}
		if (gm.LegendaryModifiers != null) {
			for (i in 0...gm.LegendaryModifiers.length) {
				var lm:GMLegendaryModifier = gm.LegendaryModifiers[i];
				if (lm == null || lm.Constant == null || lm.IconName == null || lm.IconName == "")
					continue;
				var key = RatingsDb.normalizeKey(lm.Constant);
				if (!iconByLegendary.exists(key))
					iconByLegendary.set(key, lm.IconName);
			}
		}
		initialized = true;
	}

	public static function iconForModType(type:String):String {
		var key = RatingsDb.normalizeMod(type);
		if (key == "" || key == "ANY")
			return "";
		if (iconByModType.exists(key))
			return iconByModType.get(key);
		return switch (key) {
			case "ATKSPD": "icon_modifier_attackSpeed";
			case "DAMAGE": "icon_modifier_damage";
			case "CRIT_CHANCE": "icon_modifier_criticalHit_chance";
			case "CRIT_DAMAGE": "icon_modifier_criticalHit_damage";
			case "MANA_COST": "icon_modifier_manaCost";
			case "COOLDOWN_REDUC": "icon_modifier_coolDown_reduction";
			case "PIERCE": "icon_modifier_piercing";
			case "POISON": "icon_modifier_poison";
			case "BURNING": "icon_modifier_burning";
			case "STUN": "icon_modifier_stun";
			case "KNOCKBACK": "icon_modifier_knockback";
			case "CRIPPLE": "icon_modifier_cripple";
			case "CHILLING": "icon_modifier_chill";
			case "SLOW": "icon_modifier_slow";
			case "ROOT": "icon_modifier_stop";
			case "SHOCKING": "icon_modifier_shock";
			case "CHAIN": "icon_modifier_chaining";
			case "PULL": "icon_modifier_pull";
			case "INCREASE_COLLISION": "icon_modifier_collisionSize";
			case "DEATH_FOOD": "icon_modifier_spawnFood_death";
			case "SPAWN_FOOD_ON_HIT": "icon_modifier_spawnFood";
			case "BUFF_GRANT_DURATION_MULTIPLIER": "icon_modifier_chargeTime_decrease";
			case "CHARGE_DAMAGE": "icon_modifier_chargeTime_decrease";
			case "CHARGE_REDUC": "icon_modifier_chargeTime_decrease";
			case "SCALING": "icon_modifier_moreProjectiles";
			default: "";
		};
	}

	public static function iconForLegendary(constant:String):String {
		var key = RatingsDb.normalizeKey(constant);
		if (key == "")
			return "";
		if (iconByLegendary.exists(key))
			return iconByLegendary.get(key);
		return switch (key) {
			case "STAMINA": "icon_modifier_stamina";
			case "APTITUDE": "icon_modifier_aptitude";
			case "ACCELERATION": "icon_modifier_acceleration";
			case "BEAST_MASTER": "icon_modifier_beastMaster";
			case "ANIMAL_FURY": "icon_modifier_animalFury";
			case "ADMIRALS_WISDOM": "icon_modifier_admiralsWisdom";
			case "BUSTER_GENERATOR": "icon_modifier_busterGenerator";
			case "BRAIN_TRUST": "icon_modifier_brainTrust";
			case "MIDAS_TOUCH": "icon_modifier_midasTouch";
			case "BARRIER": "icon_modifier_barrier";
			case "COVER": "icon_modifier_cover";
			case "COMPREHENSION": "icon_modifier_comprehension";
			default: "";
		};
	}

	public static function attachModifierIcon(ctx:Context, symbol:String, size:Float, target:Sprite, x:Float, y:Float):Void {
		attachSwfSymbol(ctx, MODIFIER_SWF, symbol, size, target, x, y);
	}

	public static function attachStatIcon(ctx:Context, symbol:String, size:Float, target:Sprite, x:Float, y:Float):Void {
		attachSwfSymbol(ctx, STATS_SWF, symbol, size, target, x, y);
	}

	public static function attachPetIcon(ctx:Context, symbol:String, size:Float, target:Sprite, x:Float, y:Float):Void {
		attachSwfSymbol(ctx, PET_SWF, symbol, size, target, x, y);
	}

	public static function attachItemIcon(ctx:Context, symbol:String, size:Float, target:Sprite, x:Float, y:Float):Void {
		attachSwfSymbol(ctx, ITEMS_SWF, symbol, size, target, x, y);
	}

	/** Attaches the official hero face portrait icon, using the player's currently equipped Skin when owned. */
	public static function attachHeroIcon(ctx:Context, heroName:String, size:Float, target:Sprite, x:Float, y:Float):Void {
		if (ctx == null || target == null || heroName == null || heroName == "")
			return;
		var info = resolveEquippedSkinHeroIcon(ctx, heroName);
		if (info == null)
			info = heroIconInfo(heroName);
		if (info == null)
			return;
		var badge = new Sprite();
		badge.mouseEnabled = false;
		badge.mouseChildren = false;
		badge.x = x;
		badge.y = y;
		badge.graphics.lineStyle(1, 0xFFD54F, 0.78);
		badge.graphics.beginFill(0x161D2B, 0.95);
		badge.graphics.drawRoundRect(0, 0, size, size, 4, 4);
		badge.graphics.endFill();
		target.addChild(badge);
		attachSwfSymbol(ctx, info.swf, info.sym, size - 2.0, badge, 1.0, 1.0);
	}

	static function resolveEquippedSkinHeroIcon(ctx:Context, heroName:String):{swf:String, sym:String} {
		var account = ctx.state != null ? ctx.state.account : null;
		if (account == null || account.inventory == null || account.inventory.heroes == null)
			return null;
		var targetKey = RatingsDb.normalizeKey(heroName);
		var targetIdx = RatingsDb.heroOrderIndex(heroName);
		for (h in account.inventory.heroes) {
			if (h == null || h.className == null || h.className == "")
				continue;
			var match = RatingsDb.normalizeKey(h.className) == targetKey
				|| (targetIdx < 99 && RatingsDb.heroOrderIndex(h.className) == targetIdx);
			if (!match)
				continue;
			var skinId:Int = h.skinId;
			var info = skinIconInfo(skinId);
			if (info != null)
				return info;
			break;
		}
		return null;
	}

	static function skinIconInfo(skinId:Int):{swf:String, sym:String} {
		return switch (skinId) {
			case 151: {swf: "Resources/Art2D/Icons/Avatars/db_body_berserker.swf", sym: "avatar_berserker_icon"};
			case 152: {swf: "Resources/Art2D/Icons/Avatars/db_body_ranger.swf", sym: "avatar_ranger_icon"};
			case 153: {swf: "Resources/Art2D/Icons/Avatars/db_body_sorcerer.swf", sym: "avatar_sorcerer_icon"};
			case 154: {swf: "Resources/Art2D/Icons/Avatars/db_body_chef.swf", sym: "avatar_chef_icon"};
			case 155: {swf: "Resources/Art2D/Icons/Avatars/db_body_vampirehunter.swf", sym: "avatar_vampirehunter_icon"};
			case 156: {swf: "Resources/Art2D/Icons/Avatars/db_body_ghostsamurai.swf", sym: "avatar_ghostsamurai_icon"};
			case 158: {swf: "Resources/Art2D/Icons/Avatars/db_body_pyromancer.swf", sym: "avatar_pyromancer_icon"};
			case 161: {swf: "Resources/Art2D/Icons/Avatars/db_body_berserker_braveheart.swf", sym: "avatar_berserker_braveheart_icon"};
			case 165: {swf: "Resources/Art2D/Icons/Avatars/db_body_ghostsamurai_zombie.swf", sym: "avatar_ghostsamurai_zombie_icon"};
			case 168: {swf: "Resources/Art2D/Icons/Avatars/db_body_sorcerer_dark.swf", sym: "avatar_sorcerer_dark_icon"};
			case 169: {swf: "Resources/Art2D/Icons/Avatars/db_body_chef_sushi.swf", sym: "avatar_chef_sushi_icon"};
			case 170: {swf: "Resources/Art2D/Icons/Avatars/db_body_berserker_leader.swf", sym: "avatar_berserker_leader_icon"};
			case 172: {swf: "Resources/Art2D/Icons/Avatars/db_body_chef_biker.swf", sym: "avatar_chef_biker_icon"};
			case 176: {swf: "Resources/Art2D/Icons/Avatars/db_body_ranger_red.swf", sym: "avatar_ranger_red_icon"};
			case 177: {swf: "Resources/Art2D/Icons/Avatars/db_body_ranger_xmas.swf", sym: "avatar_ranger_xmas_icon"};
			case 178: {swf: "Resources/Art2D/Icons/Avatars/db_body_dragonknight.swf", sym: "avatar_dragonknight_icon"};
			case 200: {swf: "Resources/Art2D/Icons/Avatars/db_body_vampirehunter_pirate.swf", sym: "avatar_vampirehunter_pirate_icon"};
			default: null;
		};
	}

	static function heroIconInfo(heroName:String):{swf:String, sym:String} {
		return switch (RatingsDb.normalizeKey(heroName)) {
			case "BERSERKER": {swf: "Resources/Art2D/Icons/Avatars/db_body_berserker.swf", sym: "avatar_berserker_icon"};
			case "RANGER": {swf: "Resources/Art2D/Icons/Avatars/db_body_ranger.swf", sym: "avatar_ranger_icon"};
			case "SORCERER": {swf: "Resources/Art2D/Icons/Avatars/db_body_sorcerer.swf", sym: "avatar_sorcerer_icon"};
			case "BATTLE CHEF" | "BATTLE_CHEF" | "CHEF": {swf: "Resources/Art2D/Icons/Avatars/db_body_chef.swf", sym: "avatar_chef_icon"};
			case "VAMPIRE HUNTER" | "VAMPIRE_HUNTER": {
					swf: "Resources/Art2D/Icons/Avatars/db_body_vampirehunter.swf",
					sym: "avatar_vampirehunter_icon"
				};
			case "GHOST SAMURAI" | "GHOST_SAMURAI": {
					swf: "Resources/Art2D/Icons/Avatars/db_body_ghostsamurai.swf",
					sym: "avatar_ghostsamurai_icon"
				};
			case "PYROMANCER": {swf: "Resources/Art2D/Icons/Avatars/db_body_pyromancer.swf", sym: "avatar_pyromancer_icon"};
			case "DRAGON KNIGHT" | "DRAGON_KNIGHT": {
					swf: "Resources/Art2D/Icons/Avatars/db_body_dragonknight.swf",
					sym: "avatar_dragonknight_icon"
				};
			default: null;
		};
	}

	/** Attaches the official weapon icon (matching level and legendary look) inside a subtle framed badge. */
	public static function attachWeaponIcon(ctx:Context, weaponId:Int, level:Int, isLegendary:Bool, size:Float, target:Sprite, x:Float,
			y:Float):Void {
		if (ctx == null || target == null || weaponId <= 0)
			return;
		var facade = ctx.core != null ? ctx.core.facade : null;
		if (facade == null || facade.gameMaster == null || facade.gameMaster.weaponItemById == null)
			return;

		var badge = new Sprite();
		badge.mouseEnabled = false;
		badge.mouseChildren = false;
		badge.x = x;
		badge.y = y;
		badge.graphics.lineStyle(1, isLegendary ? 0xAB47BC : 0x455A64, isLegendary ? 0.9 : 0.7);
		badge.graphics.beginFill(isLegendary ? 0x261630 : 0x1A202E, 0.95);
		badge.graphics.drawRoundRect(0, 0, size, size, 4, 4);
		badge.graphics.endFill();
		target.addChild(badge);

		try {
			var item:GMWeaponItem = Dictionaries.get(facade.gameMaster.weaponItemById, weaponId);
			if (item == null)
				return;
			var reqLvl:Int = level > 0 ? level : 100;
			var aest = item.getWeaponAesthetic(reqLvl, isLegendary);
			if (aest == null && isLegendary)
				aest = item.getWeaponAesthetic(reqLvl, false);
			if (aest == null || aest.IconSwf == null || aest.IconName == null)
				return;
			attachSwfSymbol(ctx, aest.IconSwf, aest.IconName, size - 3.0, badge, 1.5, 1.5);
		} catch (e:Dynamic) {
			var _ = e;
		}
	}

	static function attachSwfSymbol(ctx:Context, swf:String, symbol:String, size:Float, target:Sprite, x:Float, y:Float):Void {
		if (ctx == null || swf == null || swf == "" || symbol == null || symbol == "" || target == null)
			return;
		var cacheKey = swf + ":" + symbol;
		if (missing.exists(cacheKey))
			return;

		var holder = new Sprite();
		holder.mouseEnabled = false;
		holder.mouseChildren = false;
		holder.x = x;
		holder.y = y;
		target.addChild(holder);

		ctx.art(swf, symbol, function(clip:Null<MovieClip>) {
			if (clip == null) {
				missing.set(cacheKey, true);
				return;
			}
			// Guard in case the panel/window was already cleared before async art returned
			if (holder.parent == null)
				return;
			clip.stop();
			enableSmoothing(clip);
			var b = clip.getBounds(clip);
			var maxDim = Math.max(b.width, b.height);
			var scale = maxDim > 0 ? (size / maxDim) : 1.0;
			clip.scaleX = scale;
			clip.scaleY = scale;
			clip.x = (size - b.width * scale) / 2.0 - b.x * scale;
			clip.y = (size - b.height * scale) / 2.0 - b.y * scale;
			holder.addChild(clip);
		});
	}

	/** Enables bilinear smoothing on scaled SWF bitmaps so weapon & modifier icons stay crisp. */
	static function enableSmoothing(container:DisplayObjectContainer):Void {
		if (container == null)
			return;
		var n = container.numChildren;
		for (i in 0...n) {
			var ch = container.getChildAt(i);
			if (Std.isOfType(ch, Bitmap)) {
				var bmp:Bitmap = cast ch;
				bmp.smoothing = true;
			} else if (Std.isOfType(ch, DisplayObjectContainer)) {
				enableSmoothing(cast ch);
			}
		}
	}
}
