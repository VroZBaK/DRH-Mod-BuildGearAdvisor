package mods.build_gear_advisor.ui;

import mods.api.Context;
import mods.build_gear_advisor.Evaluator;
import mods.build_gear_advisor.LoadoutPlanner;
import mods.build_gear_advisor.LocaleText;
import mods.build_gear_advisor.RatingsDb;
import mods.build_gear_advisor.ui.DropdownMenu;
import mods.build_gear_advisor.ui.IconLoader;
import openfl.display.Sprite;
import openfl.events.MouseEvent;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;

/** On-demand personalized loadout planner window (Inventory + Upcoming Shop + Presets + Auto-Equip). Zero per-frame work. */
class PlannerWindow extends Sprite {
	public static inline final WIN_W = 1140.0;
	public static inline final WIN_H = 742.0;
	static inline final PAD = 16.0;

	public var selectedHero:String = "";
	public var invOnly:Bool = false;
	public var page:Int = 0;
	public var dropdownOpen(get, never):Bool;

	var onClose:Void->Void;
	var onBackToBuilds:Void->Void;
	var onSelectHero:String->Void;
	var onSelectProfile:String->Void;
	var onRefresh:Void->Void;
	var onEquipTrio:(String, Array<Int>) -> Void;
	var onSavePreset:(String, String) -> Void;
	var onLoadPreset:(String, String) -> Void;
	var onSetAutoEquipMode:(String, String) -> Void;
	var onTogglePin:(String, Int, Int, Int) -> Void; // heroName, slot (0..2), itemDbId, level
	var onClearPins:String->Void;
	var onToggleWishOffer:Int->Void;
	var onAddOffersToWishlist:Array<Int>->Void;
	var onOpenWishlist:Void->Void;
	var body:Sprite;
	var dropdown:DropdownMenu;

	public function new(onClose:Void->Void, onBackToBuilds:Void->Void, onSelectHero:String->Void, onSelectProfile:String->Void, onRefresh:Void->Void,
			onEquipTrio:(String, Array<Int>) -> Void, onSavePreset:(String, String) -> Void, onLoadPreset:(String, String) -> Void,
			onSetAutoEquipMode:(String, String) -> Void, onTogglePin:(String, Int, Int, Int) -> Void, onClearPins:String->Void,
			onToggleWishOffer:Int->Void, onAddOffersToWishlist:Array<Int>->Void, onOpenWishlist:Void->Void) {
		super();
		this.onClose = onClose;
		this.onBackToBuilds = onBackToBuilds;
		this.onSelectHero = onSelectHero;
		this.onSelectProfile = onSelectProfile;
		this.onRefresh = onRefresh;
		this.onEquipTrio = onEquipTrio;
		this.onSavePreset = onSavePreset;
		this.onLoadPreset = onLoadPreset;
		this.onSetAutoEquipMode = onSetAutoEquipMode;
		this.onTogglePin = onTogglePin;
		this.onClearPins = onClearPins;
		this.onToggleWishOffer = onToggleWishOffer;
		this.onAddOffersToWishlist = onAddOffersToWishlist;
		this.onOpenWishlist = onOpenWishlist;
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

	public function refresh(ctx:Context, heroName:String, profile:String, plans:Array<PlannedLoadout>, invScanned:Int, shopScanned:Int,
			heroOwned:Bool = false, heroLevel:Int = 0, presetCount:Int = 0, autoEquipMode:String = "", pinnedKeys:Map<String, Bool> = null,
			pinCount:Int = 0, wishOfferIds:Map<Int, Bool> = null, wishCount:Int = 0, heroNames:Array<String> = null):Void {
		closeDropdown();
		while (body.numChildren > 0)
			body.removeChildAt(0);

		var isLeveling = (profile == Evaluator.PROFILE_LEVELING);
		var perPage = isLeveling ? 2 : 3;
		var totalPages = plans.length == 0 ? 1 : Math.ceil(plans.length / perPage);
		if (page >= totalPages)
			page = totalPages - 1;
		if (page < 0)
			page = 0;

		var g = graphics;
		g.clear();
		g.lineStyle(2, 0x66BB6A, 0.92);
		g.beginFill(0x12151E, 0.97);
		g.drawRoundRect(0, 0, WIN_W, WIN_H, 10, 10);
		g.endFill();

		// Header bar
		var titleTxt = isLeveling ? LocaleText.t("Ascension Leveling Arsenal (Inv + Shop)",
			"Escalera de Ascension / Historia (Inv + Tienda)") : LocaleText.t("My Best Possible Builds (Inv + Upcoming Shop)",
			"Mis Mejores Builds Posibles (Inventario + Proxima Tienda)");
		var title = makeText(titleTxt, 17, 0x81C784, true);
		title.x = PAD;
		title.y = PAD - 2;
		body.addChild(title);

		var wishNavBtn = makeButton("Wishlist (" + wishCount + ")", wishCount > 0 ? 0x3B2F12 : 0x222736, wishCount > 0 ? 0xFFD54F : 0xB0BEC5, 118,
			26, function() {
				visible = false;
				if (onOpenWishlist != null)
					onOpenWishlist();
			});
		wishNavBtn.x = WIN_W - PAD - 282;
		wishNavBtn.y = PAD - 3;
		body.addChild(wishNavBtn);

		var backBtn = makeButton(LocaleText.t("Ideal Builds", "Builds Ideales"), 0x1A2E40, 0x4FC3F7, 118, 26, function() {
			visible = false;
			if (onBackToBuilds != null)
				onBackToBuilds();
		});
		backBtn.x = WIN_W - PAD - 156;
		backBtn.y = PAD - 3;
		body.addChild(backBtn);

		var closeBtn = makeButton("X", 0x3A1E24, 0xFF8A80, 30, 26, function() {
			visible = false;
			if (onClose != null)
				onClose();
		});
		closeBtn.x = WIN_W - PAD - 30;
		closeBtn.y = PAD - 3;
		body.addChild(closeBtn);

		// Controls row (Hero + Profile dropdowns with hero portraits)
		var fy = PAD + 32;
		var fx = PAD;

		var heroBtnX = fx;
		var heroBtn = makeHeroButton(ctx, heroName, truncate(heroName, 15) + " v", 0x1F3A52, 0xE1F5FE, 198, 26, function() {
			var opts:Array<DropdownOption> = [];
			if (heroNames != null) {
				for (hn in heroNames) {
					var h = hn;
					opts.push(DropdownOption.hero(h, 0xE0E6ED, RatingsDb.normalizeKey(h) == RatingsDb.normalizeKey(heroName), h, function() {
						page = 0;
						if (onSelectHero != null)
							onSelectHero(h);
					}));
				}
			}
			dropdown.show(ctx, "hero", heroBtnX, fy + 28, 212, opts);
		});
		heroBtn.x = fx;
		heroBtn.y = fy;
		body.addChild(heroBtn);
		fx += 206;

		var profBtnX = fx;
		var profBtn = makeButton(LocaleText.t("Profile: ", "Perfil: ") + LocaleText.profileName(profile) + " v", 0x2A3244, 0xFFD54F, 168, 26,
			function() {
				var profs = [Evaluator.PROFILE_ULT_DPS, Evaluator.PROFILE_ULT_TANK, Evaluator.PROFILE_LEVELING];
				var opts:Array<DropdownOption> = [];
				for (p in profs) {
					var pf = p;
					opts.push(DropdownOption.text(LocaleText.profileName(pf), 0xFFD54F, profile == pf, function() {
						page = 0;
						if (onSelectProfile != null)
							onSelectProfile(pf);
					}));
				}
				dropdown.show(ctx, "profile", profBtnX, fy + 28, 168, opts);
			});
		profBtn.x = fx;
		profBtn.y = fy;
		body.addChild(profBtn);
		fx += 176;

		var srcTxt = invOnly ? LocaleText.t("Source: Inventory Only", "Fuente: Solo Inventario") : LocaleText.t("Source: Inv + Shop",
			"Fuente: Inv + Tienda");
		var srcBtn = makeButton(srcTxt, invOnly ? 0x1D3B26 : 0x312645, invOnly ? 0xA5D6A7 : 0xE1BEE7, 190, 26, function() {
			invOnly = !invOnly;
			page = 0;
			if (onRefresh != null)
				onRefresh();
		});
		srcBtn.x = fx;
		srcBtn.y = fy;
		body.addChild(srcBtn);
		fx += 198;

		var statsTxt = LocaleText.t("Analyzed: " + invScanned + " owned + " + shopScanned + " shop offers",
			"Analizado: " + invScanned + " en inventario + " + shopScanned + " ofertas futuras");
		var statsTf = makeText(statsTxt, 11, 0x90A4AE, false);
		statsTf.x = WIN_W - PAD - statsTf.width;
		statsTf.y = fy + 6;
		body.addChild(statsTf);

		var y:Float = fy + 34;

		// Presets & Auto-Equip strip (1-click saved loadouts + Auto / Plan+Auto / Manual Auto-Equip)
		var barW = WIN_W - PAD * 2;
		var barH = 36.0;
		var strip = new Sprite();
		strip.x = PAD;
		strip.y = y;
		strip.graphics.lineStyle(1, 0x2E3548, 0.9);
		strip.graphics.beginFill(0x141A26, 0.95);
		strip.graphics.drawRoundRect(0, 0, barW, barH, 6, 6);
		strip.graphics.endFill();
		body.addChild(strip);

		var sx:Float = 8;
		var pLbl = makeText(LocaleText.t("PRESETS:", "PRESETS:"), 10, 0x90A4AE, true);
		pLbl.x = sx;
		pLbl.y = 11;
		strip.addChild(pLbl);
		sx += pLbl.width + 8;

		var savePreBtn = makeButton(LocaleText.t("Save Equipped -> " + LocaleText.profileName(profile),
			"Guardar Equipado -> " + LocaleText.profileName(profile)), heroOwned ? 0x1F3A52 : 0x1C202B, heroOwned ? 0x81D4FA : 0x546E7A, 224,
			24, heroOwned ? function() {
				if (onSavePreset != null)
					onSavePreset(heroName, profile);
			} : null);
		savePreBtn.x = sx;
		savePreBtn.y = 6;
		strip.addChild(savePreBtn);
		sx += 232;

		var hasPre = heroOwned && presetCount > 0;
		var loadPreTxt = hasPre ? LocaleText.t("Equip Preset (" + presetCount + "/3)", "Equipar Preset (" + presetCount + "/3)") : LocaleText.t("No Preset Saved",
			"Sin Preset");
		var loadPreBtn = makeButton(loadPreTxt, hasPre ? 0x1B3D24 : 0x1C202B, hasPre ? 0x69F0AE : 0x546E7A, 166, 24, hasPre ? function() {
			if (onLoadPreset != null)
				onLoadPreset(heroName, profile);
		} : null);
		loadPreBtn.x = sx;
		loadPreBtn.y = 6;
		strip.addChild(loadPreBtn);
		sx += 178;

		// Auto-Equip Mode selector (right side)
		var aeModeLabel = switch (autoEquipMode) {
			case "auto": LocaleText.t("Auto-Equip: AUTO (0-100)", "Auto-Equip: AUTO (0-100)");
			case "hybrid": LocaleText.t("Auto-Equip: PLAN + AUTO", "Auto-Equip: PLAN + AUTO");
			case "manual": LocaleText.t("Auto-Equip: PIN PLAN ONLY", "Auto-Equip: SOLO PINS");
			default: LocaleText.t("Auto-Equip: OFF", "Auto-Equip: OFF");
		};
		var aeBg = switch (autoEquipMode) {
			case "auto": 0x163A28;
			case "hybrid": 0x12363A;
			case "manual": 0x3D2E14;
			default: 0x222736;
		};
		var aeFg = switch (autoEquipMode) {
			case "auto": 0x69F0AE;
			case "hybrid": 0x4DD0E1;
			case "manual": 0xFFD54F;
			default: 0x90A4AE;
		};

		var rightX = barW - 8;
		if (heroOwned && pinCount > 0) {
			var clrW = 112.0;
			var clrBtn = makeButton(LocaleText.t("Clear Pins (" + pinCount + ")", "Borrar Pins (" + pinCount + ")"), 0x3A1E24, 0xFF8A80, clrW,
				24, function() {
					if (onClearPins != null)
						onClearPins(heroName);
				});
			clrBtn.x = rightX - clrW;
			clrBtn.y = 6;
			strip.addChild(clrBtn);
			rightX -= (clrW + 8);
		}

		var aeW = 224.0;
		var aeBtnX = PAD + (rightX - aeW);
		var aeBtnY = y + 6;
		var aeBtn = makeButton(aeModeLabel + " v", heroOwned ? aeBg : 0x1C202B, heroOwned ? aeFg : 0x546E7A, aeW, 24, heroOwned ? function() {
			var modes = [
				{key: "", label: LocaleText.t("OFF (Disabled)", "OFF (Desactivado)"), col: 0x90A4AE},
				{key: "auto", label: LocaleText.t("AUTO (0-100 Evaluator)", "AUTO (0-100 Evaluador)"), col: 0x69F0AE},
				{key: "hybrid", label: LocaleText.t("PLAN + AUTO (Pins + Auto)", "PLAN + AUTO (Pins + Auto)"), col: 0x4DD0E1},
				{key: "manual", label: LocaleText.t("PIN PLAN ONLY (Manual)", "SOLO PINS (Manual)"), col: 0xFFD54F}
			];
			var opts:Array<DropdownOption> = [];
			for (m in modes) {
				var mk = m.key;
				opts.push(DropdownOption.text(m.label, m.col, autoEquipMode == mk, function() {
					if (onSetAutoEquipMode != null)
						onSetAutoEquipMode(heroName, mk);
				}));
			}
			dropdown.show(ctx, "auto_equip", aeBtnX, aeBtnY + 26, 224, opts);
		} : null);
		aeBtn.x = rightX - aeW;
		aeBtn.y = 6;
		strip.addChild(aeBtn);

		y += barH + 10;
		var sep = new Sprite();
		sep.graphics.lineStyle(1, 0x2E3548, 0.9);
		sep.graphics.moveTo(PAD, y - 4);
		sep.graphics.lineTo(WIN_W - PAD, y - 4);
		body.addChild(sep);

		if (plans == null || plans.length == 0) {
			var emptyTf = makeText(LocaleText.t("No usable weapons found in inventory or upcoming shop for this hero.",
				"No se encontraron armas utilizables en tu inventario ni en la proxima tienda para este heroe."), 13, 0xB0BEC5, false);
			emptyTf.x = PAD;
			emptyTf.y = y + 24;
			body.addChild(emptyTf);
		} else {
			var startIdx = page * perPage;
			var endIdx = startIdx + perPage;
			if (endIdx > plans.length)
				endIdx = plans.length;

			var slotLabels = ["J", "K", "L"];
			var cardW = WIN_W - PAD * 2;

			for (pIdx in startIdx...endIdx) {
				var plan = plans[pIdx];
				var card = new Sprite();
				card.x = PAD;
				card.y = y;
				body.addChild(card);

				var cy:Float = 8.0;
				var badge = makePill(plan.tag, plan.accentColor, 0x10131A, 11, true);
				badge.x = 12;
				badge.y = cy;
				card.addChild(badge);

				var pTitle = LocaleText.spanish ? plan.titleEs : plan.titleEn;

				// Collect owned equippable IDs + recommended shop offer IDs for header buttons
				var equipIds:Array<Int> = [];
				var eligibleOwned = 0;
				var needSwap = false;
				var allShopOfferIds:Array<Int> = [];
				var missingShopOfferIds:Array<Int> = [];
				for (sIdx in 0...plan.slots.length) {
					var sl = plan.slots[sIdx];
					var dbId = parseOwnedDbId(sl);
					if (dbId > 0 && heroOwned && (heroLevel <= 0 || sl.level <= heroLevel)) {
						equipIds.push(dbId);
						eligibleOwned++;
						if (sl.source != "EQ")
							needSwap = true;
					} else {
						equipIds.push(0);
					}
					var sOfferId = parseShopOfferId(sl);
					if (sOfferId > 0 && allShopOfferIds.indexOf(sOfferId) < 0) {
						allShopOfferIds.push(sOfferId);
						if (wishOfferIds == null || !wishOfferIds.exists(sOfferId))
							missingShopOfferIds.push(sOfferId);
					}
				}

				var headerRightX = cardW - 12;
				var showEquipBtn = heroOwned && eligibleOwned > 0 && needSwap;
				if (showEquipBtn) {
					var eqLbl = eligibleOwned == plan.slots.length ? LocaleText.t("Equip Trio", "Equipar Trio") : LocaleText.t("Equip Owned ("
						+ eligibleOwned + ")", "Equipar (" + eligibleOwned + ")");
					var eqW = 112.0;
					var eqBtn = makeButton(eqLbl, 0x1B4628, 0x69F0AE, eqW, 22, function() {
						if (onEquipTrio != null)
							onEquipTrio(heroName, equipIds.copy());
					});
					eqBtn.x = headerRightX - eqW;
					eqBtn.y = cy - 1;
					card.addChild(eqBtn);
					headerRightX -= (eqW + 8);
				}

				if (allShopOfferIds.length > 0) {
					var hasMissing = missingShopOfferIds.length > 0;
					var wlLbl = hasMissing ? LocaleText.t("+ Wishlist (" + missingShopOfferIds.length + ")",
						"+ Wishlist (" + missingShopOfferIds.length + ")") : LocaleText.t("In Wishlist", "En Wishlist");
					var wlW = hasMissing ? 116.0 : 94.0;
					var idsToAdd = missingShopOfferIds.copy();
					var wlBtn = makeButton(wlLbl, hasMissing ? 0x3B2F12 : 0x1D2822, hasMissing ? 0xFFD54F : 0x81C784, wlW, 22, hasMissing ? function() {
						if (onAddOffersToWishlist != null)
							onAddOffersToWishlist(idsToAdd);
					} : null);
					wlBtn.x = headerRightX - wlW;
					wlBtn.y = cy - 1;
					card.addChild(wlBtn);
					headerRightX -= (wlW + 10);
				}

				var costSummary = formatCostSummary(plan);
				var costColor = plan.shopCount == 0 ? 0x81C784 : 0xFFD54F;
				var costTf = makeText(costSummary, 11, costColor, true);
				costTf.x = headerRightX - costTf.width;
				costTf.y = cy + 2;
				card.addChild(costTf);

				var titleStartX = 12 + badge.width + 10;
				var availTitleW = costTf.x - titleStartX - 12;
				var maxTitleChars = availTitleW > 80 ? Math.floor(availTitleW / 7.2) : 12;
				if (maxTitleChars > 64)
					maxTitleChars = 64;
				var nameTf = makeText(truncate(pTitle, maxTitleChars), 13, 0xF5F7FA, true);
				nameTf.x = titleStartX;
				nameTf.y = cy + 1;
				card.addChild(nameTf);
				cy += 28;

				if (plan.slots.length == 0) {
					var noneTf = makeText(LocaleText.t("No items available in this bracket.", "Sin armas disponibles en este rango."), 11,
						0x78909C, false);
					noneTf.x = 14;
					noneTf.y = cy + 6;
					card.addChild(noneTf);
					cy += 34;
				} else {
					for (sIdx in 0...plan.slots.length) {
						var c = plan.slots[sIdx];
						var rowY = cy;
						var keyLbl = sIdx < slotLabels.length ? slotLabels[sIdx] : Std.string(sIdx + 1);
						var keyPill = makePill(keyLbl, 0x232938, 0xCFD8DC, 11, true, 0x3E4B66);
						keyPill.x = 12;
						keyPill.y = rowY + 8;
						card.addChild(keyPill);

						// Crisp 34x34 smoothed official weapon icon
						IconLoader.attachWeaponIcon(ctx, c.weaponId, c.level, c.isLegendary, 34.0, card, 42, rowY + 1);

						// Tier + Score
						var tCol = Evaluator.tierColor(c.eval.tier);
						var scStr = c.eval.hasData ? (c.eval.tier + " " + c.eval.score) : "--";
						var scTf = makeText(scStr, 12, tCol, true);
						scTf.x = 84;
						scTf.y = rowY + 9;
						card.addChild(scTf);

						// Weapon name + level + power
						var wLine = truncate(c.weaponName, 19);
						var wTf = makeText(wLine, 12, 0xFFFFFF, true);
						wTf.x = 144;
						wTf.y = rowY + 3;
						card.addChild(wTf);

						var metaLine = "Nv." + c.level + (c.power > 0 ? ("  ·  Pwr " + c.power) : "");
						var metaTf = makeText(metaLine, 10, 0x90A4AE, false);
						metaTf.x = 144;
						metaTf.y = rowY + 19;
						card.addChild(metaTf);

						// Source pill: [EQ], [INV], or [TIENDA dd/mm · 150k]
						var srcInfo = buildSourcePill(c);
						srcInfo.x = 342;
						srcInfo.y = rowY + 8;
						card.addChild(srcInfo);

						// Actual rolled modifiers with crisp 20x20 icons!
						var ownedDbId = parseOwnedDbId(c);
						var shopOfferId = parseShopOfferId(c);
						var hasRowBtn = (heroOwned && ownedDbId > 0) || shopOfferId > 0;
						var modsMaxX = hasRowBtn ? (cardW - 86) : (cardW - 12);
						renderCandidateMods(ctx, card, c, 526, rowY + 7, modsMaxX);

						// Per-row Pin toggle (owned) or Wishlist toggle (shop)
						if (heroOwned && ownedDbId > 0) {
							var pKey = sIdx + ":" + ownedDbId;
							var isPinned = pinnedKeys != null && pinnedKeys.exists(pKey);
							var pinLbl = isPinned ? ("PIN [" + keyLbl + "]") : "+Pin";
							var pinSlot = sIdx;
							var pinDbId = ownedDbId;
							var pinLvl = c.level;
							var pinBtn = makeButton(pinLbl, isPinned ? 0x3D2E14 : 0x1E2432, isPinned ? 0xFFD54F : 0x78909C, 68, 22, function() {
								if (onTogglePin != null)
									onTogglePin(heroName, pinSlot, pinDbId, pinLvl);
							});
							pinBtn.x = cardW - 78;
							pinBtn.y = rowY + 7;
							card.addChild(pinBtn);
						} else if (shopOfferId > 0) {
							var inWl = wishOfferIds != null && wishOfferIds.exists(shopOfferId);
							var wlOfferId = shopOfferId;
							var rowWlBtn = makeButton(inWl ? "WL" : "+WL", inWl ? 0x3B2F12 : 0x1E2432, inWl ? 0xFFD54F : 0xB0BEC5, 68, 22,
								function() {
									if (onToggleWishOffer != null)
										onToggleWishOffer(wlOfferId);
								});
							rowWlBtn.x = cardW - 78;
							rowWlBtn.y = rowY + 7;
							card.addChild(rowWlBtn);
						}

						cy += 38;
					}
				}

				var noteTxt = LocaleText.spanish ? plan.noteEs : plan.noteEn;
				if (noteTxt != "") {
					var noteTf = makeText(noteTxt, 10, 0x90A4AE, false);
					noteTf.x = 12;
					noteTf.y = cy + 1;
					card.addChild(noteTf);
					cy += noteTf.height + 6;
				} else {
					cy += 5;
				}

				var cg = card.graphics;
				cg.lineStyle(1, plan.accentColor, 0.75);
				cg.beginFill(0x171B26, 0.94);
				cg.drawRoundRect(0, 0, cardW, cy, 7, 7);
				cg.endFill();

				y += cy + 8;
			}
		}

		// Footer + Pagination
		var footY = WIN_H - 36;
		var footTxt = isLeveling ? LocaleText.t("Use < > to browse all 6 Ascension level brackets (Lv 1 to 100+). Esc to close.",
			"Usa < > para recorrer los 6 tramos de Ascension (Nv 1 a 100+). Esc para cerrar.") : LocaleText.t("Only suggests buying from shop when the roll is worth its gold (68+ for 150k, 64+ for 50k) and beats your owned gear. Esc to close.",
			"Solo recomienda comprar en tienda si el roll vale su oro (68+ para 150k, 64+ para 50k) y supera realmente lo que ya tenes. Esc para cerrar.");
		var foot = makeText(footTxt, 11, 0x607D8B, false);
		foot.x = PAD;
		foot.y = footY + 6;
		body.addChild(foot);

		if (totalPages > 1) {
			var prevBtn = makeButton("<", page > 0 ? 0x2A3244 : 0x1A1F2B, page > 0 ? 0xFFFFFF : 0x546E7A, 32, 24, function() {
				if (page > 0) {
					page--;
					if (onRefresh != null)
						onRefresh();
				}
			});
			prevBtn.x = WIN_W - PAD - 130;
			prevBtn.y = footY + 2;
			body.addChild(prevBtn);

			var pageTf = makeText((page + 1) + " / " + totalPages, 12, 0xCFD8DC, true);
			pageTf.x = WIN_W - PAD - 90 + Math.round((50 - pageTf.width) / 2);
			pageTf.y = footY + 5;
			body.addChild(pageTf);

			var nextBtn = makeButton(">", page < totalPages - 1 ? 0x2A3244 : 0x1A1F2B, page < totalPages - 1 ? 0xFFFFFF : 0x546E7A, 32, 24,
				function() {
					if (page < totalPages - 1) {
						page++;
						if (onRefresh != null)
							onRefresh();
					}
				});
			nextBtn.x = WIN_W - PAD - 34;
			nextBtn.y = footY + 2;
			body.addChild(nextBtn);
		}
	}

	static function parseOwnedDbId(c:PlannerCandidate):Int {
		if (c == null || (c.source != "EQ" && c.source != "INV") || c.uid == null)
			return 0;
		if (StringTools.startsWith(c.uid, "inv:")) {
			var v = Std.parseInt(c.uid.substr(4));
			return v != null ? v : 0;
		}
		return 0;
	}

	static function parseShopOfferId(c:PlannerCandidate):Int {
		if (c == null || c.source != "SHOP" || c.uid == null || !StringTools.startsWith(c.uid, "shop:"))
			return 0;
		var parts = c.uid.split(":");
		if (parts.length < 2)
			return 0;
		var v = Std.parseInt(parts[1]);
		return v != null ? v : 0;
	}

	static function buildSourcePill(c:PlannerCandidate):Sprite {
		if (c.source == "EQ") {
			return makePill(LocaleText.t("EQUIPPED", "EQUIPADA"), 0x1B3B24, 0x81C784, 10, true, 0x4CAF50);
		}
		if (c.source == "INV") {
			return makePill(LocaleText.t("INVENTORY", "INVENTARIO"), 0x19314A, 0x81D4FA, 10, true, 0x29B6F6);
		}
		var priceStr = c.price >= 1000 ? (Math.round(c.price / 1000) + "k") : Std.string(c.price);
		if (c.currency != null && c.currency.toUpperCase() == "PREMIUM")
			priceStr += "g";
		var when = c.isToday ? LocaleText.t("TODAY", "HOY") : c.dateLabel;
		var txt = LocaleText.t("SHOP ", "TIENDA ") + when + " (" + priceStr + ")";
		return makePill(txt, c.isToday ? 0x3B2F12 : 0x2F233D, c.isToday ? 0xFFD54F : 0xE1BEE7, 10, true, c.isToday ? 0xFFD54F : 0xAB47BC);
	}

	static function formatCostSummary(plan:PlannedLoadout):String {
		if (plan.slots.length == 0)
			return "";
		if (plan.shopCount == 0)
			return LocaleText.t("0 gold (all owned!)", "0 oro (ya tenes todas!)");
		var parts:Array<String> = [];
		if (plan.totalGold > 0)
			parts.push(Math.round(plan.totalGold / 1000) + "k " + LocaleText.t("gold", "oro"));
		if (plan.totalGems > 0)
			parts.push(plan.totalGems + " gems");
		var cost = parts.length > 0 ? parts.join(" + ") : "0";
		return LocaleText.t("Shop cost: " + cost + "  (" + plan.ownedCount + " owned, " + plan.shopCount + " to buy)",
			"Costo tienda: " + cost + "  (" + plan.ownedCount + " tuyas, " + plan.shopCount + " en tienda)");
	}

	static function renderCandidateMods(ctx:Context, parent:Sprite, c:PlannerCandidate, startX:Float, y:Float, maxX:Float):Void {
		var mx:Float = startX;
		var drawn = 0;

		for (m in c.regularMods) {
			if (m == null)
				continue;
			if (drawn > 0) {
				var sepTf = makeText("+", 11, 0x607D8B, false);
				sepTf.x = mx;
				sepTf.y = y + 2;
				parent.addChild(sepTf);
				mx += sepTf.width + 5;
			}
			var sym = m.iconName != "" ? m.iconName : IconLoader.iconForModType(m.type);
			if (sym != "" && mx + 22 <= maxX) {
				IconLoader.attachModifierIcon(ctx, sym, 20.0, parent, mx, y);
				mx += 23;
			}
			var lbl = LocaleText.modName(m.type) + " " + m.stars + "*";
			var tf = makeText(lbl, 11, 0xCFD8DC, false);
			if (mx + tf.width > maxX) {
				var fit = Math.floor((maxX - mx) / 6.8);
				if (fit < 4)
					break;
				tf.text = truncate(lbl, fit);
			}
			tf.x = mx;
			tf.y = y + 2;
			parent.addChild(tf);
			mx += tf.width + 6;
			drawn++;
		}

		if (c.legendaryMod != null && mx + 28 < maxX) {
			if (drawn > 0) {
				var sepTf = makeText("+", 11, 0x7E57C2, false);
				sepTf.x = mx;
				sepTf.y = y + 2;
				parent.addChild(sepTf);
				mx += sepTf.width + 5;
			}
			var lm = c.legendaryMod;
			var lSym = lm.iconName != "" ? lm.iconName : IconLoader.iconForLegendary(lm.constant);
			if (lSym != "" && mx + 22 <= maxX) {
				IconLoader.attachModifierIcon(ctx, lSym, 20.0, parent, mx, y);
				mx += 23;
			}
			var lLbl = lm.shortLabel();
			var lTf = makeText(lLbl, 11, 0xCE93D8, true);
			if (mx + lTf.width > maxX) {
				var fit = Math.floor((maxX - mx) / 7.0);
				if (fit >= 4)
					lTf.text = truncate(lLbl, fit);
				else
					lTf.text = "";
			}
			if (lTf.text != "") {
				lTf.x = mx;
				lTf.y = y + 2;
				parent.addChild(lTf);
			}
			drawn++;
		}

		if (drawn == 0) {
			var noModTxt = c.rarity != "" ? (LocaleText.t("No mods (", "Sin mods (") + c.rarity + ")  Pwr " + c.power) : ("Pwr " + c.power);
			var tf = makeText(noModTxt, 11, 0x78909C, false);
			tf.x = startX;
			tf.y = y + 2;
			parent.addChild(tf);
		}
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
		tf.x = 6;
		tf.y = 1;
		var w = tf.width + 12;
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

		var tf = makeText(label, 12, fg, true);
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

		var tf = makeText(label, 12, fg, true);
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
