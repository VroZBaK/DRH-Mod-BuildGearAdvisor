package mods.build_gear_advisor.ui;

import mods.api.Context;
import mods.build_gear_advisor.Evaluator;
import mods.build_gear_advisor.LocaleText;
import mods.build_gear_advisor.RatingsDb;
import mods.build_gear_advisor.ui.DropdownMenu;
import mods.build_gear_advisor.ui.IconLoader;
import openfl.display.Sprite;
import openfl.events.MouseEvent;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;

typedef PetEquipStatus = {
	var bestOwnedUid:Int;
	var bestOwnedName:String;
	var alreadyEquipped:Bool;
	var equippedName:String;
	var canEquip:Bool;
}

typedef ConsumableSlotStatus = {
	var gmId:Int;
	var name:String;
	var icon:String;
	var stockCount:Int;
	var equipped:Bool;
}

typedef ConsumablesEquipStatus = {
	var slots:Array<ConsumableSlotStatus>;
	var allEquipped:Bool;
	var hasMissingInStock:Bool;
	var canEquipNow:Bool;
	var heroOwned:Bool;
}

class BuildsWindow extends Sprite {
	public static inline final WIN_W = 980.0;
	public static inline final WIN_H = 740.0;
	static inline final PAD = 14.0;

	public var selectedHero:String = "";
	public var dropdownOpen(get, never):Bool;

	var onClose:Void->Void;
	var onSelectHero:String->Void;
	var onSelectProfile:String->Void;
	var onOpenPlanner:Void->Void;
	var onEquipPet:(String, Int) -> Void;
	var onEquipConsumables:(String, Array<Int>) -> Void;
	var body:Sprite;
	var dropdown:DropdownMenu;

	public function new(onClose:Void->Void, onSelectHero:String->Void, onSelectProfile:String->Void, onOpenPlanner:Void->Void,
			onEquipPet:(String, Int) -> Void, onEquipConsumables:(String, Array<Int>) -> Void) {
		super();
		this.onClose = onClose;
		this.onSelectHero = onSelectHero;
		this.onSelectProfile = onSelectProfile;
		this.onOpenPlanner = onOpenPlanner;
		this.onEquipPet = onEquipPet;
		this.onEquipConsumables = onEquipConsumables;
		visible = false;

		body = new Sprite();
		addChild(body);

		dropdown = new DropdownMenu(WIN_W, WIN_H, PAD);
		addChild(dropdown);
	}

	function get_dropdownOpen():Bool {
		return dropdown != null && dropdown.isOpen;
	}

	public function closeDropdown():Void {
		if (dropdown != null)
			dropdown.close();
	}

	public function refresh(ctx:Context, heroName:String, profile:String, builds:Array<HeroBuild>, familyByWeaponId:Map<Int, String>,
			db:RatingsDb, equippedWeaponIds:Map<Int, Bool>, petStatus:PetEquipStatus = null, conStatus:ConsumablesEquipStatus = null,
			heroNames:Array<String> = null):Void {
		closeDropdown();
		while (body.numChildren > 0)
			body.removeChildAt(0);

		var g = graphics;
		g.clear();
		g.lineStyle(2, 0x4FC3F7, 0.9);
		g.beginFill(0x12151E, 0.96);
		g.drawRoundRect(0, 0, WIN_W, WIN_H, 10, 10);
		g.endFill();

		// Header bar
		var titleTxt = LocaleText.t("Recommended 3-Weapon Builds", "Builds Recomendadas (3 Armas)");
		var title = makeText(titleTxt, 16, 0x4FC3F7, true);
		title.x = PAD;
		title.y = PAD;
		body.addChild(title);

		var genBtn = makeButton(LocaleText.t("Generate Best Build (Inv + Shop)", "Generar Mejor Build (Inv + Tienda)"), 0x1B3B24, 0x81C784,
			250, 26, function() {
				visible = false;
				if (onOpenPlanner != null)
					onOpenPlanner();
			});
		genBtn.x = WIN_W - PAD - 288;
		genBtn.y = PAD - 2;
		body.addChild(genBtn);

		var closeBtn = makeButton("X", 0x3A1E24, 0xFF8A80, 28, 26, function() {
			visible = false;
			if (onClose != null)
				onClose();
		});
		closeBtn.x = WIN_W - PAD - 28;
		closeBtn.y = PAD - 2;
		body.addChild(closeBtn);

		// Controls row (Hero + Profile dropdowns with hero portraits)
		var fy = PAD + 30;
		var fx = PAD;

		var curHero = heroName != "" ? heroName : "Pyromancer";
		var heroBtnX = fx;
		var heroBtn = makeHeroButton(ctx, curHero, truncate(curHero, 15) + " v", 0x1F3A52, 0xE1F5FE, 192, 26, function() {
			var opts:Array<DropdownOption> = [];
			if (heroNames != null) {
				for (hn in heroNames) {
					var h = hn;
					opts.push(DropdownOption.hero(h, 0xE0E6ED, RatingsDb.normalizeKey(h) == RatingsDb.normalizeKey(curHero), h, function() {
						if (onSelectHero != null)
							onSelectHero(h);
					}));
				}
			}
			dropdown.show(ctx, "hero", heroBtnX, fy + 28, 210, opts);
		});
		heroBtn.x = fx;
		heroBtn.y = fy;
		body.addChild(heroBtn);
		fx += 200;

		var profBtnX = fx;
		var profBtnTxt = LocaleText.t("Profile: ", "Perfil: ") + LocaleText.profileName(profile) + " v";
		var profBtn = makeButton(profBtnTxt, 0x2A3244, 0xFFD54F, 162, 26, function() {
			var profs = [Evaluator.PROFILE_ULT_DPS, Evaluator.PROFILE_ULT_TANK, Evaluator.PROFILE_LEVELING];
			var opts:Array<DropdownOption> = [];
			for (p in profs) {
				var pf = p;
				opts.push(DropdownOption.text(LocaleText.profileName(pf), 0xFFD54F, profile == pf, function() {
					if (onSelectProfile != null)
						onSelectProfile(pf);
				}));
			}
			dropdown.show(ctx, "profile", profBtnX, fy + 28, 162, opts);
		});
		profBtn.x = fx;
		profBtn.y = fy;
		body.addChild(profBtn);
		fx += 170;

		var legendHint = makeText(LocaleText.t("Ordered best-to-alternative  |  Non-stacking legendaries never repeated",
			"Ordenadas de mejor a alternativa  |  Legendarios que no stackean sin repetir"), 10, 0x78909C, false);
		legendHint.x = fx + 6;
		legendHint.y = fy + 5;
		body.addChild(legendHint);

		var y:Float = fy + 34;
		var sep = new Sprite();
		sep.graphics.lineStyle(1, 0x2E3548, 0.9);
		sep.graphics.moveTo(PAD, y - 4);
		sep.graphics.lineTo(WIN_W - PAD, y - 4);
		body.addChild(sep);

		if (builds == null || builds.length == 0) {
			var emptyTf = makeText(LocaleText.t("No builds found for this hero/profile.", "No hay builds cargadas para este heroe/perfil."), 12,
				0xB0BEC5, false);
			emptyTf.x = PAD;
			emptyTf.y = y + 20;
			body.addChild(emptyTf);
		} else {
			var slotLabels = ["J", "K", "L"];
			var cardW = WIN_W - PAD * 2;
			var maxCards = builds.length > 3 ? 3 : builds.length;

			for (bIdx in 0...maxCards) {
				var b = builds[bIdx];
				var cardTop = y;
				var rankColor = b.rank == 1 ? 0xFFD54F : (b.rank == 2 ? 0x4FC3F7 : 0xB0BEC5);
				var rankTag = b.rank == 1 ? "#1 META" : (b.rank == 2 ? "#2 ALT" : "#3 SIT.");

				var card = new Sprite();
				card.x = PAD;
				card.y = cardTop;
				body.addChild(card);

				var cy:Float = 6.0;
				var badge = makePill(rankTag, rankColor, 0x10131A, 10, true);
				badge.x = 10;
				badge.y = cy;
				card.addChild(badge);

				var bName = LocaleText.spanish ? b.nameEs : b.nameEn;
				var nameTf = makeText(bName, 12, 0xF5F7FA, true);
				nameTf.x = 10 + badge.width + 8;
				nameTf.y = cy + 1;
				card.addChild(nameTf);
				cy += 23;

				// 3 weapon rows: [J], [K], [L]
				for (sIdx in 0...b.slots.length) {
					var sl = b.slots[sIdx];
					var rowY = cy;
					var keyLbl = sIdx < slotLabels.length ? slotLabels[sIdx] : Std.string(sIdx + 1);
					var keyPill = makePill(keyLbl, 0x232938, 0xCFD8DC, 10, true, 0x3E4B66);
					keyPill.x = 10;
					keyPill.y = rowY + 6;
					card.addChild(keyPill);

					// Crisp 30x30 official legendary weapon icon
					IconLoader.attachWeaponIcon(ctx, sl.weaponId, 100, true, 30.0, card, 38, rowY);

					var wName = familyByWeaponId != null && familyByWeaponId.exists(sl.weaponId) ? familyByWeaponId.get(sl.weaponId) : null;
					if (wName == null && db != null) {
						var wr = db.getWeapon(sl.weaponId);
						if (wr != null)
							wName = wr.name;
					}
					if (wName == null)
						wName = "Weapon #" + sl.weaponId;

					var wTf = makeText(truncate(wName, 21), 12, 0xFFFFFF, true);
					wTf.x = 76;
					wTf.y = rowY + 6;
					card.addChild(wTf);

					var afterNameX = wTf.x + wTf.width + 6;
					if (equippedWeaponIds != null && equippedWeaponIds.exists(sl.weaponId)) {
						var eqPill = makePill("EQ", 0x1D3B26, 0x81C784, 9, true, 0x4CAF50);
						eqPill.x = afterNameX;
						eqPill.y = rowY + 7;
						card.addChild(eqPill);
					}

					var roleTxt = LocaleText.spanish ? sl.roleEs : sl.roleEn;
					var roleTf = makeText(truncate(roleTxt, 19), 11, 0x80DEEA, false);
					roleTf.x = 278;
					roleTf.y = rowY + 7;
					card.addChild(roleTf);

					// BiS Regular Mods with crisp 18x18 official icons
					var mx:Float = 424;
					var symA = IconLoader.iconForModType(sl.modA);
					if (symA != "") {
						IconLoader.attachModifierIcon(ctx, symA, 18.0, card, mx, rowY + 6);
						mx += 21;
					}
					var tfA = makeText(LocaleText.modName(sl.modA), 11, 0xE0E6ED, false);
					tfA.x = mx;
					tfA.y = rowY + 7;
					card.addChild(tfA);
					mx += tfA.width;

					var plusTf = makeText(" + ", 11, 0x78909C, false);
					plusTf.x = mx;
					plusTf.y = rowY + 7;
					card.addChild(plusTf);
					mx += plusTf.width;

					var symB = IconLoader.iconForModType(sl.modB);
					if (symB != "") {
						IconLoader.attachModifierIcon(ctx, symB, 18.0, card, mx, rowY + 6);
						mx += 21;
					}
					var tfB = makeText(LocaleText.modName(sl.modB), 11, 0xE0E6ED, false);
					tfB.x = mx;
					tfB.y = rowY + 7;
					card.addChild(tfB);

					// Recommended Legendary with crisp 18x18 official icon
					var lx:Float = 738;
					if (sl.legendary != "") {
						var lSym = IconLoader.iconForLegendary(sl.legendary);
						if (lSym != "") {
							IconLoader.attachModifierIcon(ctx, lSym, 18.0, card, lx, rowY + 6);
							lx += 22;
						}
						var lTf = makeText(LocaleText.legendaryName(sl.legendary), 11, 0xCE93D8, true);
						lTf.x = lx;
						lTf.y = rowY + 7;
						card.addChild(lTf);
					}

					cy += 34;
				}

				// Strategy note line
				var noteTxt = LocaleText.spanish ? b.noteEs : b.noteEn;
				if (noteTxt != "") {
					var noteTf = makeText(noteTxt, 10, 0xB0BEC5, false);
					noteTf.multiline = true;
					noteTf.wordWrap = true;
					noteTf.width = cardW - 20;
					noteTf.x = 10;
					noteTf.y = cy + 1;
					card.addChild(noteTf);
					cy += noteTf.height + 5;
				} else {
					cy += 4;
				}

				var cg = card.graphics;
				cg.lineStyle(1, b.rank == 1 ? 0xFFD54F : 0x2E3548, b.rank == 1 ? 0.75 : 0.85);
				cg.beginFill(b.rank == 1 ? 0x1D202A : 0x161A25, 0.92);
				cg.drawRoundRect(0, 0, cardW, cy, 7, 7);
				cg.endFill();

				y += cy + 6;
			}
		}

		// Pet & Consumables Meta Card (real DB_GameMaster stats + official smoothed icons + 1-click equip)
		renderPetConsumablesCard(ctx, body, heroName, profile, y, petStatus, conStatus);

		// Footer
		var foot = makeText(LocaleText.t("Green [EQ] = you already have that weapon equipped. Press Esc to close.",
			"Verde [EQ] = ya tenes esa arma equipada. Esc para cerrar."), 10, 0x607D8B, false);
		foot.x = PAD;
		foot.y = WIN_H - 22;
		body.addChild(foot);
	}

	function renderPetConsumablesCard(ctx:Context, parent:Sprite, heroName:String, profile:String, y:Float, petStatus:PetEquipStatus,
			conStatus:ConsumablesEquipStatus):Void {
		var cardW = WIN_W - PAD * 2;
		var cardH = 84.0;
		var card = new Sprite();
		card.x = PAD;
		card.y = y + 2;
		card.graphics.lineStyle(1, 0x26A69A, 0.78);
		card.graphics.beginFill(0x111C22, 0.94);
		card.graphics.drawRoundRect(0, 0, cardW, cardH, 7, 7);
		card.graphics.endFill();
		parent.addChild(card);

		var hk = RatingsDb.normalizeKey(heroName);
		var isManaHeavy = (hk == "PYROMANCER" || hk == "SORCERER" || hk == "GHOST SAMURAI" || hk == "GHOST_SAMURAI" || hk == "DRAGON KNIGHT"
			|| hk == "DRAGON_KNIGHT" || hk == "RANGER");

		var pet1Icon = "avatar_killer_bunny";
		var pet1Name = "Vorpal Bunny / Furfball";
		var pet2Icon = "avatar_rhino";
		var pet2Name = "War Rhino";
		var petNote = "";

		var c1Icon = "db_itemsCon_mana";
		var c1Name = "Mana Potion / Keg";
		var c2Icon = "db_itemsCon_attackPower";
		var c2Name = "Attack Power (+100%)";

		if (profile == Evaluator.PROFILE_LEVELING) {
			pet1Icon = "avatar_nightwolf";
			pet1Name = "Night Wolf / Shadow Wolf";
			pet2Icon = "avatar_dragon";
			pet2Name = "Flame / Venom Dragon";
			petNote = LocaleText.t("Wolves auto-collect XP & Gold stars (700 spd)!", "Lobos juntan estrellas XP y Oro solos (vel. 700)!");
			c1Icon = "db_itemsCon_health_shot";
			c1Name = "Health Shot / Pot";
			c2Icon = isManaHeavy ? "db_itemsCon_mana_shot" : "db_itemsCon_speed";
			c2Name = isManaHeavy ? "Mana Shot / Pot" : "Move Speed-Up";
		} else if (profile == Evaluator.PROFILE_ULT_TANK) {
			pet1Icon = "avatar_killer_bunny";
			pet1Name = "Vorpal Bunny / Furfball";
			pet2Icon = "avatar_rhino";
			pet2Name = "War Rhino (50% DEF)";
			petNote = LocaleText.t("Bunny: 1000 HP + 10s respawn | Rhino: 50% DEF + CC.", "Bunny: 1000 HP + 10s respawn | Rhino: 50% DEF + CC.");
			c1Icon = "db_itemsCon_health_party";
			c1Name = "Health Keg / Pot";
			c2Icon = "db_itemsCon_defense";
			c2Name = "Defense-Up (60s)";
		} else {
			pet1Icon = "avatar_killer_bunny";
			pet1Name = "Vorpal Bunny / Furfball";
			pet2Icon = "avatar_greenDragon";
			pet2Name = "Venom Dragon / Rhino";
			petNote = LocaleText.t("Bunny survives high UR (1000 HP, 10s respawn, Stun immune).", "Bunny aguanta UR alto (1000 HP, 10s respawn, inmune Stun).");
			c1Icon = isManaHeavy ? "db_itemsCon_mana" : "db_itemsCon_attackPower";
			c1Name = isManaHeavy ? "Mana Keg / Potion" : "Attack Power (+100%)";
			c2Icon = isManaHeavy ? "db_itemsCon_attackPower" : "db_itemsCon_DBuster";
			c2Name = isManaHeavy ? "Attack Power (+100%)" : "Buster / Health Pot";
		}

		// Left half: Pet guide + 1-click Equip Pet
		var divX = 486.0;
		var petHdr = makeText(LocaleText.t("PET (" + LocaleText.profileName(profile) + ")", "MASCOTA (" + LocaleText.profileName(profile) + ")"),
			10, 0x80CBC4, true);
		petHdr.x = 12;
		petHdr.y = 8;
		card.addChild(petHdr);

		if (petStatus != null) {
			if (petStatus.alreadyEquipped) {
				var eqLbl = "EQ: " + truncate(petStatus.equippedName, 16);
				var eqPill = makePill(eqLbl, 0x1D3B26, 0x81C784, 10, true, 0x4CAF50);
				eqPill.x = divX - eqPill.width - 10;
				eqPill.y = 6;
				card.addChild(eqPill);
			} else if (petStatus.canEquip && petStatus.bestOwnedUid > 0) {
				var pUid = petStatus.bestOwnedUid;
				var btnLbl = LocaleText.t("Equip ", "Equipar ") + truncate(petStatus.bestOwnedName, 14);
				var pBtn = makeButton(btnLbl, 0x1B4628, 0x69F0AE, 152, 22, function() {
					if (onEquipPet != null)
						onEquipPet(heroName, pUid);
				});
				pBtn.x = divX - 152 - 10;
				pBtn.y = 5;
				card.addChild(pBtn);
			} else if (petStatus.bestOwnedUid == 0) {
				var missPill = makePill(LocaleText.t("Not owned", "No tenes pet meta"), 0x1C222D, 0x78909C, 9, false, 0x37474F);
				missPill.x = divX - missPill.width - 10;
				missPill.y = 7;
				card.addChild(missPill);
			}
		}

		IconLoader.attachPetIcon(ctx, pet1Icon, 28.0, card, 12, 30);
		var p1Tf = makeText("#1 " + pet1Name, 11, 0xFFD54F, true);
		p1Tf.x = 44;
		p1Tf.y = 32;
		card.addChild(p1Tf);

		IconLoader.attachPetIcon(ctx, pet2Icon, 24.0, card, p1Tf.x + p1Tf.width + 10, 32);
		var p2Tf = makeText("Alt: " + truncate(pet2Name, 18), 10, 0xCFD8DC, false);
		p2Tf.x = p1Tf.x + p1Tf.width + 38;
		p2Tf.y = 35;
		card.addChild(p2Tf);

		var pNoteTf = makeText(petNote, 10, 0x90A4AE, false);
		pNoteTf.x = 12;
		pNoteTf.y = 63;
		card.addChild(pNoteTf);

		// Vertical divider
		card.graphics.lineStyle(1, 0x26444A, 0.85);
		card.graphics.moveTo(divX, 8);
		card.graphics.lineTo(divX, cardH - 8);

		// Right half: Equippable Consumables (Slots [1] & [2] — bombs are always available)
		var conHdr = makeText(LocaleText.t("EQUIPPABLE POTIONS [1] & [2]", "POCIONES EQUIPABLES [1] Y [2]"), 10, 0x80CBC4, true);
		conHdr.x = divX + 12;
		conHdr.y = 8;
		card.addChild(conHdr);

		if (conStatus != null && conStatus.heroOwned) {
			if (conStatus.allEquipped) {
				var cEq = makePill("EQ (2/2)", 0x1D3B26, 0x81C784, 10, true, 0x4CAF50);
				cEq.x = cardW - cEq.width - 10;
				cEq.y = 6;
				card.addChild(cEq);
			} else if (conStatus.hasMissingInStock) {
				var idsToEquip = [for (s in conStatus.slots) s.gmId];
				var cBtnLbl = conStatus.canEquipNow ? LocaleText.t("Equip Potions", "Equipar Pociones") : LocaleText.t("Open Inventory",
					"Abri Inventario");
				var cBtn = makeButton(cBtnLbl, conStatus.canEquipNow ? 0x1B4628 : 0x222938, conStatus.canEquipNow ? 0x69F0AE : 0xB0BEC5, 132, 22,
					function() {
						if (onEquipConsumables != null)
							onEquipConsumables(heroName, idsToEquip);
					});
				cBtn.x = cardW - 132 - 10;
				cBtn.y = 5;
				card.addChild(cBtn);
			} else {
				var noStock = makePill(LocaleText.t("No stock", "Sin stock"), 0x1C222D, 0x78909C, 9, false, 0x37474F);
				noStock.x = cardW - noStock.width - 10;
				noStock.y = 7;
				card.addChild(noStock);
			}
		}

		var cx = divX + 12;
		if (conStatus != null && conStatus.slots != null && conStatus.slots.length > 0) {
			for (i in 0...conStatus.slots.length) {
				var st = conStatus.slots[i];
				var slPill = makePill(Std.string(i + 1), 0x232938, 0xCFD8DC, 10, true, 0x3E4B66);
				slPill.x = cx;
				slPill.y = 35;
				card.addChild(slPill);
				cx += slPill.width + 4;

				IconLoader.attachItemIcon(ctx, st.icon, 26.0, card, cx, 30);
				cx += 29;

				var lbl = truncate(st.name, 16) + (st.stockCount > 0 ? (" x" + st.stockCount) : "");
				var cTf = makeText(lbl, 10, st.equipped ? 0x81C784 : (st.stockCount > 0 ? 0xFFFFFF : 0x78909C), true);
				cTf.x = cx;
				cTf.y = 35;
				card.addChild(cTf);
				cx += cTf.width + 6;

				if (st.equipped) {
					var eqP = makePill("EQ", 0x1D3B26, 0x81C784, 9, true, 0x4CAF50);
					eqP.x = cx;
					eqP.y = 36;
					card.addChild(eqP);
					cx += eqP.width + 8;
				} else {
					cx += 8;
				}
			}
		} else {
			var fallbackItems = [
				{slot: "1", icon: c1Icon, name: c1Name},
				{slot: "2", icon: c2Icon, name: c2Name}
			];
			for (it in fallbackItems) {
				var slPill = makePill(it.slot, 0x232938, 0xCFD8DC, 10, true, 0x3E4B66);
				slPill.x = cx;
				slPill.y = 35;
				card.addChild(slPill);
				cx += slPill.width + 4;
				IconLoader.attachItemIcon(ctx, it.icon, 26.0, card, cx, 30);
				var cTf = makeText(it.name, 10, 0xFFFFFF, true);
				cTf.x = cx + 29;
				cTf.y = 35;
				card.addChild(cTf);
				cx = cTf.x + cTf.width + 14;
			}
		}

		var bombNote = makeText(LocaleText.t("Health / Party Bombs don't need equipping (always available).",
			"Las bombas (Health / Party Bomb) no se equipan, estan siempre disponibles."), 10, 0x90A4AE, false);
		bombNote.x = divX + 12;
		bombNote.y = 63;
		card.addChild(bombNote);
	}

	static function truncate(s:String, maxLen:Int):String {
		if (s == null)
			return "";
		return s.length > maxLen ? (s.substr(0, maxLen - 2) + "..") : s;
	}

	static function makeText(text:String, size:Int, color:Int, bold:Bool):TextField {
		var tf = new TextField();
		tf.selectable = false;
		tf.mouseEnabled = false;
		tf.autoSize = TextFieldAutoSize.LEFT;
		tf.defaultTextFormat = new TextFormat("_sans", size, color, bold);
		tf.text = text;
		return tf;
	}

	static function makePill(text:String, bg:Int, fg:Int, size:Int, bold:Bool, border:Int = -1):Sprite {
		var s = new Sprite();
		s.mouseEnabled = false;
		s.mouseChildren = false;
		var tf = makeText(text, size, fg, bold);
		tf.x = 5;
		tf.y = 1;
		var w = tf.width + 10;
		var h = tf.height + 2;
		if (border >= 0)
			s.graphics.lineStyle(1, border, 0.85);
		s.graphics.beginFill(bg, 1.0);
		s.graphics.drawRoundRect(0, 0, w, h, 4, 4);
		s.graphics.endFill();
		s.addChild(tf);
		return s;
	}

	static function makeHeroButton(ctx:Context, heroName:String, label:String, bg:Int, fg:Int, w:Float, h:Float, onClick:Void->Void):Sprite {
		var btn = new Sprite();
		btn.buttonMode = onClick != null;
		btn.mouseChildren = false;
		btn.graphics.lineStyle(1, fg, 0.5);
		btn.graphics.beginFill(bg, 1.0);
		btn.graphics.drawRoundRect(0, 0, w, h, 5, 5);
		btn.graphics.endFill();

		var tf = makeText(label, 11, fg, true);
		var totalW = 20 + 6 + tf.width;
		var startX = Math.max(6, Math.round((w - totalW) / 2));
		IconLoader.attachHeroIcon(ctx, heroName, 20.0, btn, startX, Math.round((h - 20) / 2));
		tf.x = startX + 26;
		tf.y = Math.round((h - tf.height) / 2);
		btn.addChild(tf);

		if (onClick != null)
			btn.addEventListener(MouseEvent.CLICK, function(_:MouseEvent) onClick());
		return btn;
	}

	static function makeButton(label:String, bg:Int, fg:Int, w:Float, h:Float, onClick:Void->Void):Sprite {
		var btn = new Sprite();
		btn.buttonMode = onClick != null;
		btn.mouseChildren = false;
		btn.graphics.lineStyle(1, fg, 0.5);
		btn.graphics.beginFill(bg, 1.0);
		btn.graphics.drawRoundRect(0, 0, w, h, 5, 5);
		btn.graphics.endFill();

		var tf = makeText(label, 11, fg, true);
		tf.x = Math.round((w - tf.width) / 2);
		tf.y = Math.round((h - tf.height) / 2);
		btn.addChild(tf);

		if (onClick != null) {
			btn.addEventListener(MouseEvent.CLICK, function(_:MouseEvent) {
				onClick();
			});
		}
		return btn;
	}
}
