package mods.build_gear_advisor.ui;

import mods.api.Context;
import mods.build_gear_advisor.Evaluator;
import mods.build_gear_advisor.LocaleText;
import mods.build_gear_advisor.RatingsDb;
import mods.build_gear_advisor.ShopCalendar;
import mods.build_gear_advisor.ui.DropdownMenu;
import mods.build_gear_advisor.ui.IconLoader;
import openfl.display.Sprite;
import openfl.events.MouseEvent;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;

class CalendarWindow extends Sprite {
	public static inline final WIN_W = 1160.0;
	public static inline final WIN_H = 670.0;
	static inline final PAD = 16.0;
	static inline final PAGE_SIZE_FULL = 11;
	static inline final PAGE_SIZE_WITH_BIS = 10;

	public var selectedHero:String = ""; // "" = All heroes
	public var rarityFilter:String = "LEGENDARY"; // "ALL" | "LEGENDARY" | "RARE" | "UNCOMMON" | "COMMON"
	public var upgradesOnly:Bool = false;
	public var wishlistOnly:Bool = false;
	public var todayOnly:Bool = false;
	public var filterWeaponId:Int = 0;
	public var page:Int = 0;

	public var dropdownOpen(get, never):Bool;

	var prevRarityBeforeToday:String = "LEGENDARY";
	var prevHeroBeforeToday:String = "";
	var onClose:Void->Void;
	var onFilterChanged:Void->Void;
	var onSelectProfile:String->Void;
	var onOpenBuilds:Void->Void;
	var onToggleWishOffer:Int->Void;
	var onToggleWatchWeapon:Int->Void;
	var onExportReminders:Void->Void;
	var body:Sprite;
	var dropdown:DropdownMenu;

	public function new(onClose:Void->Void, onFilterChanged:Void->Void, onSelectProfile:String->Void, onOpenBuilds:Void->Void,
			onToggleWishOffer:Int->Void, onToggleWatchWeapon:Int->Void, onExportReminders:Void->Void) {
		super();
		this.onClose = onClose;
		this.onFilterChanged = onFilterChanged;
		this.onSelectProfile = onSelectProfile;
		this.onOpenBuilds = onOpenBuilds;
		this.onToggleWishOffer = onToggleWishOffer;
		this.onToggleWatchWeapon = onToggleWatchWeapon;
		this.onExportReminders = onExportReminders;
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

	public function refresh(ctx:Context, allOffers:Array<ScoredOffer>, activeHeroName:String, heroNames:Array<String>,
			availableWeapons:Array<WeaponFilterEntry>, weaponLabel:String, profile:String, notableToday:Int, selectedRule:WeaponRule = null,
			wishOfferIds:Map<Int, Bool> = null, watchedWeaponIds:Map<Int, Bool> = null, wishMatchCount:Int = 0, heroMaxLevel:Int = 100,
			playerGold:Int = 0, playerGems:Int = 0):Void {
		closeDropdown();
		while (body.numChildren > 0)
			body.removeChildAt(0);

		var showBisBar = (!wishlistOnly && !todayOnly && filterWeaponId > 0 && selectedRule != null);
		var showWishBar = (wishlistOnly && allOffers != null && allOffers.length > 0);
		var showTodayBar = todayOnly;
		var pageSize = (showBisBar || showWishBar || showTodayBar) ? PAGE_SIZE_WITH_BIS : PAGE_SIZE_FULL;

		var totalPages = allOffers.length == 0 ? 1 : Math.ceil(allOffers.length / pageSize);
		if (page >= totalPages)
			page = totalPages - 1;
		if (page < 0)
			page = 0;

		var g = graphics;
		g.clear();
		g.lineStyle(2, 0xFFD54F, 0.92);
		g.beginFill(0x12151E, 0.96);
		g.drawRoundRect(0, 0, WIN_W, WIN_H, 10, 10);
		g.endFill();

		// Header bar
		var title = makeText(LocaleText.t("Upcoming Shop Calendar", "Calendario de Tienda (Futuras Ofertas)"), 17, 0xFFD54F, true);
		title.x = PAD;
		title.y = PAD - 2;
		body.addChild(title);

		var hdrX = title.x + title.width + 14;
		if (notableToday > 0 || todayOnly) {
			var badgeTxt = todayOnly ? LocaleText.t("TODAY ONLY (Back)", "VIENDO HOY (Volver)") : LocaleText.t("TODAY: " + notableToday
				+ " top deal(s)!", "HOY: " + notableToday + " oferta(s) top!");
			var badgeW = todayOnly ? 170.0 : 186.0;
			var badge = makeButton(badgeTxt, todayOnly ? 0x4A3310 : 0x1E3B25, todayOnly ? 0xFFD54F : 0x81C784, badgeW, 24, function() {
				if (todayOnly) {
					todayOnly = false;
					rarityFilter = prevRarityBeforeToday;
					selectedHero = prevHeroBeforeToday;
				} else {
					prevRarityBeforeToday = rarityFilter;
					prevHeroBeforeToday = selectedHero;
					todayOnly = true;
					wishlistOnly = false;
					upgradesOnly = false;
					filterWeaponId = 0;
					rarityFilter = "ALL";
					selectedHero = "";
				}
				page = 0;
				if (onFilterChanged != null)
					onFilterChanged();
			});
			badge.x = hdrX;
			badge.y = PAD - 2;
			body.addChild(badge);
			hdrX += badgeW + 10;
		}
		if (selectedHero != "" && heroMaxLevel > 100 && profile != Evaluator.PROFILE_LEVELING) {
			var capTxt = LocaleText.t("Asc Cap Lv." + heroMaxLevel + " (Shop max 100)", "Cap Nv." + heroMaxLevel + " (Tienda max 100)");
			var capTf = makeText(capTxt, 11, 0xFFB74D, true);
			capTf.x = hdrX;
			capTf.y = PAD + 3;
			body.addChild(capTf);
		}

		// Copy Calendar Reminders to clipboard
		var expW = 160.0;
		var expBtn = makeButton(LocaleText.t("Copy Reminders", "Copiar Recordatorios"), 0x1B3B24, 0x81C784, expW, 26, function() {
			if (onExportReminders != null)
				onExportReminders();
		});
		expBtn.x = WIN_W - PAD - 134 - expW - 8;
		expBtn.y = PAD - 3;
		body.addChild(expBtn);

		// Quick shortcut to Builds window
		var buildsBtn = makeButton(LocaleText.t("Builds", "Ver Builds"), 0x1A2E40, 0x4FC3F7, 94, 26, function() {
			closeDropdown();
			visible = false;
			if (onOpenBuilds != null)
				onOpenBuilds();
		});
		buildsBtn.x = WIN_W - PAD - 134;
		buildsBtn.y = PAD - 3;
		body.addChild(buildsBtn);

		// Close button
		var closeBtn = makeButton("X", 0x3A1E24, 0xFF8A80, 30, 26, function() {
			closeDropdown();
			visible = false;
			if (onClose != null)
				onClose();
		});
		closeBtn.x = WIN_W - PAD - 30;
		closeBtn.y = PAD - 3;
		body.addChild(closeBtn);

		// Filter dropdowns & toggles row
		var fy = PAD + 32;
		var fx = PAD;

		// 1. Hero dropdown (with official hero face portraits!)
		var heroBtnX = fx;
		var heroTxt = selectedHero != "" ? (truncate(selectedHero, 14) + " v") : LocaleText.t("Hero: All v", "Heroe: Todos v");
		var heroBtn = makeHeroButton(ctx, selectedHero, heroTxt, selectedHero != "" ? 0x1F3A52 : 0x252A38, 0xE1F5FE, 186, 26, function() {
			var opts:Array<DropdownOption> = [];
			opts.push(DropdownOption.text(LocaleText.t("All Heroes", "Todos los Heroes"), 0xCFD8DC, selectedHero == "", function() {
				selectedHero = "";
				filterWeaponId = 0;
				wishlistOnly = false;
				page = 0;
				if (onFilterChanged != null)
					onFilterChanged();
			}));
			if (heroNames != null) {
				for (hn in heroNames) {
					var hName = hn;
					var isAct = activeHeroName != "" && RatingsDb.normalizeKey(activeHeroName) == RatingsDb.normalizeKey(hName);
					var isSel = selectedHero != "" && RatingsDb.normalizeKey(selectedHero) == RatingsDb.normalizeKey(hName);
					opts.push(DropdownOption.hero(hName + (isAct ? LocaleText.t(" (Active)", " (Activo)") : ""), isAct ? 0x81D4FA : 0xE0E6ED,
						isSel, hName, function() {
							selectedHero = hName;
							filterWeaponId = 0;
							wishlistOnly = false;
							page = 0;
							if (onFilterChanged != null)
								onFilterChanged();
						}));
				}
			}
			dropdown.show(ctx, "hero", heroBtnX, fy + 28, 224, opts);
		});
		heroBtn.x = fx;
		heroBtn.y = fy;
		body.addChild(heroBtn);
		fx += 194;

		// 2. Weapon dropdown (with official weapon icons!)
		var wepBtnX = fx;
		var wepTxt = filterWeaponId > 0 ? (truncate(weaponLabel, 19) + " v") : LocaleText.t("Weapon: All v", "Arma: Todas v");
		var wepBtn = makeButton(wepTxt, filterWeaponId > 0 ? 0x263E42 : 0x252A38, 0x80DEEA, 206, 26, function() {
			var opts:Array<DropdownOption> = [];
			opts.push(DropdownOption.text(LocaleText.t("All Weapons", "Todas las Armas"), 0xCFD8DC, filterWeaponId == 0, function() {
				filterWeaponId = 0;
				wishlistOnly = false;
				page = 0;
				if (onFilterChanged != null)
					onFilterChanged();
			}));
			if (availableWeapons != null) {
				var legIcon = (rarityFilter == "LEGENDARY" || rarityFilter == "ALL");
				var groupByHero = (selectedHero == "");
				var lastHero = "";
				for (w in availableWeapons) {
					if (groupByHero && w.hero != lastHero) {
						lastHero = w.hero;
						var isShared = (w.hero == "Shared");
						var hdrLbl = isShared ? LocaleText.t("SHARED (MULTI-HERO)", "COMPARTIDAS (VARIOS)") : w.hero.toUpperCase();
						opts.push(DropdownOption.header(hdrLbl, isShared ? "" : w.hero));
					}
					var wid = w.id;
					opts.push(DropdownOption.weapon(truncate(w.name, 21), 0xFFFFFF, filterWeaponId == wid, wid, legIcon, function() {
						filterWeaponId = wid;
						wishlistOnly = false;
						todayOnly = false;
						page = 0;
						if (onFilterChanged != null)
							onFilterChanged();
					}));
				}
			}
			dropdown.show(ctx, "weapon", wepBtnX, fy + 28, 228, opts);
		});
		wepBtn.x = fx;
		wepBtn.y = fy;
		body.addChild(wepBtn);
		fx += 214;

		// 3. Rarity dropdown (All / Legendary / Rare / Uncommon / Common)
		var rarBtnX = fx;
		var rarInfo = rarityDisplay(rarityFilter);
		var rarBtn = makeButton(rarInfo.label + " v", rarInfo.bg, rarInfo.fg, 122, 26, function() {
			var keys = ["ALL", "LEGENDARY", "RARE", "UNCOMMON", "COMMON"];
			var opts:Array<DropdownOption> = [];
			for (rk in keys) {
				var k = rk;
				var ri = rarityDisplay(k);
				opts.push(DropdownOption.text(ri.fullLabel, ri.fg, rarityFilter == k, function() {
					rarityFilter = k;
					wishlistOnly = false;
					page = 0;
					if (onFilterChanged != null)
						onFilterChanged();
				}));
			}
			dropdown.show(ctx, "rarity", rarBtnX, fy + 28, 168, opts);
		});
		rarBtn.x = fx;
		rarBtn.y = fy;
		body.addChild(rarBtn);
		fx += 130;

		// 4. Profile dropdown (Ult DPS / Ult Tank / Story)
		var profBtnX = fx;
		var profTxt = LocaleText.profileName(profile) + " v";
		var profBtn = makeButton(profTxt, 0x2A3244, 0xFFD54F, 112, 26, function() {
			var profs = [Evaluator.PROFILE_ULT_DPS, Evaluator.PROFILE_ULT_TANK, Evaluator.PROFILE_LEVELING];
			var opts:Array<DropdownOption> = [];
			for (p in profs) {
				var pf = p;
				opts.push(DropdownOption.text(LocaleText.profileName(pf), 0xFFD54F, profile == pf, function() {
					if (onSelectProfile != null)
						onSelectProfile(pf);
				}));
			}
			dropdown.show(ctx, "profile", profBtnX, fy + 28, 146, opts);
		});
		profBtn.x = fx;
		profBtn.y = fy;
		body.addChild(profBtn);
		fx += 120;

		// 5. Upgrades toggle
		var upgTxt = upgradesOnly ? LocaleText.t("Upgrades ON", "Mejoras SI") : LocaleText.t("Upgrades: All", "Mejoras: No");
		var upgBtn = makeButton(upgTxt, upgradesOnly ? 0x1D3B26 : 0x252A38, 0xA5D6A7, 114, 26, function() {
			upgradesOnly = !upgradesOnly;
			page = 0;
			if (onFilterChanged != null)
				onFilterChanged();
		});
		upgBtn.x = fx;
		upgBtn.y = fy;
		body.addChild(upgBtn);
		fx += 122;

		// 6. Wishlist toggle
		var wishTxt = wishlistOnly ? LocaleText.t("Wishlist ON (" + wishMatchCount + ")", "Wishlist SI (" + wishMatchCount + ")") : LocaleText.t("Wishlist ("
			+ wishMatchCount + ")", "Wishlist (" + wishMatchCount + ")");
		var wishBtn = makeButton(wishTxt, wishlistOnly ? 0x4A3310 : 0x252A38, wishlistOnly ? 0xFFD54F : 0xFFE082, 134, 26, function() {
			wishlistOnly = !wishlistOnly;
			if (wishlistOnly)
				todayOnly = false;
			page = 0;
			if (onFilterChanged != null)
				onFilterChanged();
		});
		wishBtn.x = fx;
		wishBtn.y = fy;
		body.addChild(wishBtn);

		var countTf = makeText(allOffers.length + LocaleText.t(" matches", " ofertas"), 11, 0x90A4AE, false);
		countTf.x = WIN_W - PAD - countTf.width;
		countTf.y = fy + 6;
		body.addChild(countTf);

		var y:Float = fy + 34;

		// Context Banner: BiS Reference OR Wishlist Budget OR Today Spotlight
		if (showBisBar) {
			var isWatched = watchedWeaponIds != null && watchedWeaponIds.exists(filterWeaponId);
			y = renderBisReferenceBar(ctx, body, selectedRule, filterWeaponId, weaponLabel, profile, y, isWatched, onToggleWatchWeapon);
		} else if (showWishBar) {
			y = renderWishlistBudgetBar(body, allOffers, playerGold, playerGems, y);
		} else if (showTodayBar) {
			y = renderTodayBanner(body, allOffers.length, y);
		}

		// Table header
		var sep = new Sprite();
		sep.graphics.lineStyle(1, 0x2E3548, 0.9);
		sep.graphics.moveTo(PAD, y - 4);
		sep.graphics.lineTo(WIN_W - PAD, y - 4);
		body.addChild(sep);

		addCol(body, "TIER", PAD, y, 0x90A4AE, true, 12);
		addCol(body, LocaleText.t("DATE", "FECHA"), PAD + 74, y, 0x90A4AE, true, 12);
		addCol(body, LocaleText.t("WEAPON", "ARMA"), PAD + 144, y, 0x90A4AE, true, 12);
		addCol(body, LocaleText.t("LVL", "NVL"), PAD + 382, y, 0x90A4AE, true, 12);
		addCol(body, LocaleText.t("PRICE", "PRECIO"), PAD + 428, y, 0x90A4AE, true, 12);
		addCol(body, "VS EQ", PAD + 494, y, 0x90A4AE, true, 12);
		addCol(body, LocaleText.t("MODIFIERS", "MODIFICADORES"), PAD + 560, y, 0x90A4AE, true, 12);
		y += 24;

		if (allOffers.length == 0) {
			var emptyTf = makeText(LocaleText.t("No upcoming offers match these filters.", "No hay ofertas futuras con estos filtros."), 13,
				0xB0BEC5, false);
			emptyTf.x = PAD;
			emptyTf.y = y + 20;
			body.addChild(emptyTf);
		} else {
			var startIdx = page * pageSize;
			var endIdx = startIdx + pageSize;
			if (endIdx > allOffers.length)
				endIdx = allOffers.length;

			var modsRightLimit = WIN_W - PAD - 46;
			for (idx in startIdx...endIdx) {
				var item = allOffers[idx];
				var o = item.offer;
				var ev = item.eval;
				var rowH = 44.0;
				var isBookmarked = wishOfferIds != null && wishOfferIds.exists(o.offerId);
				var isWatchedHit = watchedWeaponIds != null && watchedWeaponIds.exists(o.weaponId) && ev.score >= 75;
				var isWish = isBookmarked || isWatchedHit;

				var stripe = new Sprite();
				var bgCol = o.isToday ? 0x2B2718 : (isWish ? 0x262116 : ((idx - startIdx) % 2 == 0 ? 0x1B202E : 0x141824));
				stripe.graphics.beginFill(bgCol, o.isToday || isWish ? 0.95 : 0.8);
				if (o.isToday)
					stripe.graphics.lineStyle(1, 0xFFD54F, 0.75);
				else if (isWish)
					stripe.graphics.lineStyle(1, 0xFFB74D, 0.55);
				stripe.graphics.drawRoundRect(PAD - 4, y - 2, WIN_W - PAD * 2 + 8, rowH - 3, 5, 5);
				stripe.graphics.endFill();
				body.addChild(stripe);

				var tColor = Evaluator.tierColor(ev.tier);
				var priceStr = o.price >= 1000 ? (Math.round(o.price / 1000) + "k") : Std.string(o.price);
				if (o.currency != null && o.currency.toUpperCase() == "PREMIUM")
					priceStr += "g";
				// Price color unified with isNotableDeal: TOP deals are NEVER colored red!
				var priceyWeak = (!item.isNotableDeal && o.price >= 100000 && ev.score < 72);
				var priceColor = item.isNotableDeal ? 0x69F0AE : (priceyWeak ? 0xEF9A9A : (o.price <= 50000 && ev.score >= 70 ? 0xA5D6A7 : 0xCFD8DC));
				var vsColor = item.isUpgradeVsEquipped ? 0x66BB6A : (item.vsEquippedLabel == "=" || item.vsEquippedLabel == "-" ? 0x90A4AE : 0xEF9A9A);
				var dateText = o.isToday ? (item.isNotableDeal ? LocaleText.t("TOP HOY", "TOP HOY") : LocaleText.t("TODAY", "HOY")) : o.dateLabel;
				var dateColor = (o.isToday && item.isNotableDeal) ? 0x69F0AE : (o.isToday ? 0xFFD54F : 0xCFD8DC);

				addCol(body, ev.tier + " " + ev.score, PAD, y + 11, tColor, true, 12);
				addCol(body, dateText, PAD + 70, y + 11, dateColor, o.isToday, 12);
				// Crisp 36x36 smoothed official weapon icon
				IconLoader.attachWeaponIcon(ctx, o.weaponId, o.level, o.isLegendaryRarity, 36.0, body, PAD + 144, y + 2);
				addCol(body, truncate(o.weaponName, 22), PAD + 188, y + 11, 0xFFFFFF, true, 12);
				addCol(body, Std.string(o.level), PAD + 382, y + 11, 0xB0BEC5, false, 12);
				addCol(body, priceStr, PAD + 428, y + 11, priceColor, priceyWeak, 12);
				addCol(body, item.vsEquippedLabel, PAD + 494, y + 11, vsColor, item.isUpgradeVsEquipped, 12);

				// Render modifier column with crisp 22x22 game icons inline
				renderModifiersCell(ctx, body, o, PAD + 560, y + 9, modsRightLimit);

				// Per-row Wishlist bookmark toggle
				var oid = o.offerId;
				var starLbl = isBookmarked ? "WL" : (isWatchedHit ? "75+" : "+");
				var starBg = isBookmarked ? 0x4A3310 : (isWatchedHit ? 0x2C2816 : 0x1D2230);
				var starFg = isBookmarked ? 0xFFD54F : (isWatchedHit ? 0xFFB74D : 0x78909C);
				var starBtn = makeButton(starLbl, starBg, starFg, 36, 26, function() {
					if (onToggleWishOffer != null)
						onToggleWishOffer(oid);
				});
				starBtn.x = WIN_W - PAD - 38;
				starBtn.y = y + 7;
				body.addChild(starBtn);

				y += rowH;
			}
		}

		// Footer + Pagination controls
		var footY = WIN_H - 36;
		var foot = makeText(wishlistOnly ? LocaleText.t("Wishlist sorted by upcoming date. Click 'Copy Reminders' to copy all dates to clipboard. Esc to close.",
			"Wishlist ordenada por fecha proxima. Toca 'Copiar Recordatorios' para copiar el texto al portapapeles. Esc para cerrar.") : LocaleText.t("Click '+' on any row to add to Wishlist. Click 'Copy Reminders' to copy your reminder dates. Esc to close.",
			"Toca '+' en cualquier oferta para sumarla a tu Wishlist. Toca 'Copiar Recordatorios' para copiar las fechas al portapapeles. Esc para cerrar."),
			11, 0x607D8B, false);
		foot.x = PAD;
		foot.y = footY + 6;
		body.addChild(foot);

		if (totalPages > 1) {
			var prevBtn = makeButton("<", page > 0 ? 0x2A3244 : 0x1A1F2B, page > 0 ? 0xFFFFFF : 0x546E7A, 30, 24, function() {
				if (page > 0) {
					page--;
					if (onFilterChanged != null)
						onFilterChanged();
				}
			});
			prevBtn.x = WIN_W - PAD - 126;
			prevBtn.y = footY + 2;
			body.addChild(prevBtn);

			var pageTf = makeText((page + 1) + " / " + totalPages, 12, 0xCFD8DC, true);
			pageTf.x = WIN_W - PAD - 88 + Math.round((50 - pageTf.width) / 2);
			pageTf.y = footY + 5;
			body.addChild(pageTf);

			var nextBtn = makeButton(">", page < totalPages - 1 ? 0x2A3244 : 0x1A1F2B, page < totalPages - 1 ? 0xFFFFFF : 0x546E7A, 30, 24,
				function() {
					if (page < totalPages - 1) {
						page++;
						if (onFilterChanged != null)
							onFilterChanged();
					}
				});
			nextBtn.x = WIN_W - PAD - 34;
			nextBtn.y = footY + 2;
			body.addChild(nextBtn);
		}
	}

	static function makeHeroButton(ctx:Context, heroName:String, label:String, bg:Int, fg:Int, w:Float, h:Float, onClick:Void->Void):Sprite {
		var btn = new Sprite();
		btn.buttonMode = onClick != null;
		btn.mouseChildren = false;
		btn.graphics.lineStyle(1, fg, 0.5);
		btn.graphics.beginFill(bg, 1.0);
		btn.graphics.drawRoundRect(0, 0, w, h, 5, 5);
		btn.graphics.endFill();

		var tx = 0.0;
		var tf = makeText(label, 12, fg, true);
		if (heroName != null && heroName != "") {
			var totalW = 20 + 6 + tf.width;
			var startX = Math.max(6, Math.round((w - totalW) / 2));
			IconLoader.attachHeroIcon(ctx, heroName, 20.0, btn, startX, Math.round((h - 20) / 2));
			tx = startX + 26;
		} else {
			tx = Math.round((w - tf.width) / 2);
		}
		tf.x = tx;
		tf.y = Math.round((h - tf.height) / 2);
		btn.addChild(tf);

		if (onClick != null) {
			btn.addEventListener(MouseEvent.CLICK, function(_:MouseEvent) onClick());
		}
		return btn;
	}

	static function rarityDisplay(rarity:String):{label:String, fullLabel:String, bg:Int, fg:Int} {
		return switch (rarity != null ? rarity.toUpperCase() : "ALL") {
			case "LEGENDARY": {
					label: LocaleText.t("Legendary", "Legendaria"),
					fullLabel: LocaleText.t("Legendary (Purple)", "Legendaria (Violeta)"),
					bg: 0x3A224A,
					fg: 0xE1BEE7
				};
			case "RARE": {
					label: LocaleText.t("Rare", "Rara"),
					fullLabel: LocaleText.t("Rare (Yellow)", "Rara (Amarilla)"),
					bg: 0x3E3214,
					fg: 0xFFD54F
				};
			case "UNCOMMON": {
					label: LocaleText.t("Uncommon", "Poco Comun"),
					fullLabel: LocaleText.t("Uncommon (Blue)", "Poco Comun (Celeste)"),
					bg: 0x163342,
					fg: 0x4FC3F7
				};
			case "COMMON": {
					label: LocaleText.t("Common", "Comun"),
					fullLabel: LocaleText.t("Common (White)", "Comun (Blanca)"),
					bg: 0x2A2F3A,
					fg: 0xECEFF1
				};
			default: {
					label: LocaleText.t("All Rarity", "Todas"),
					fullLabel: LocaleText.t("All Rarities", "Todas las Rarezas"),
					bg: 0x252A38,
					fg: 0xCFD8DC
				};
		};
	}

	static function renderTodayBanner(parent:Sprite, count:Int, y:Float):Float {
		var barW = WIN_W - PAD * 2;
		var barH = 34.0;
		var bar = new Sprite();
		bar.x = PAD;
		bar.y = y;
		bar.graphics.lineStyle(1, 0xFFD54F, 0.85);
		bar.graphics.beginFill(0x282112, 0.96);
		bar.graphics.drawRoundRect(0, 0, barW, barH, 6, 6);
		bar.graphics.endFill();
		parent.addChild(bar);

		var msg = count > 0 ? LocaleText.t("TODAY's offers (" + count + "): Green 'TOP HOY' = worth buying! Red price = overpriced for its roll. Use Planner for full builds.",
			"Ofertas de HOY (" + count + "): Verde 'TOP HOY' = vale la pena comprar! Precio rojo = caro para ese roll. Usa el Planificador para builds completas.") : LocaleText.t("No offers active today match the selected hero.",
			"No hay ofertas activas hoy para el heroe seleccionado.");
		var tf = makeText(msg, 12, 0xFFE082, true);
		tf.x = 12;
		tf.y = 8;
		bar.addChild(tf);

		return y + barH + 10;
	}

	static function renderWishlistBudgetBar(parent:Sprite, allOffers:Array<ScoredOffer>, playerGold:Int, playerGems:Int, y:Float):Float {
		var totalGold = 0;
		var totalGems = 0;
		var seenOffer:Map<Int, Bool> = new Map();
		for (item in allOffers) {
			if (item == null || item.offer == null)
				continue;
			var o = item.offer;
			if (o.offerId > 0) {
				if (seenOffer.exists(o.offerId))
					continue;
				seenOffer.set(o.offerId, true);
			}
			if (o.currency != null && o.currency.toUpperCase() == "PREMIUM")
				totalGems += o.price;
			else
				totalGold += o.price;
		}

		var barW = WIN_W - PAD * 2;
		var barH = 38.0;
		var goldOk = playerGold >= totalGold;
		var gemsOk = playerGems >= totalGems;
		var allOk = goldOk && gemsOk;

		var bar = new Sprite();
		bar.x = PAD;
		bar.y = y;
		bar.graphics.lineStyle(1, allOk ? 0x66BB6A : 0xFFB74D, 0.85);
		bar.graphics.beginFill(allOk ? 0x132219 : 0x241B12, 0.96);
		bar.graphics.drawRoundRect(0, 0, barW, barH, 6, 6);
		bar.graphics.endFill();
		parent.addChild(bar);

		var costParts:Array<String> = [];
		if (totalGold > 0 || totalGems == 0)
			costParts.push(formatCoins(totalGold) + LocaleText.t(" gold", " oro"));
		if (totalGems > 0)
			costParts.push(formatCoins(totalGems) + LocaleText.t(" gems", " gemas"));

		var totalLbl = LocaleText.t("Wishlist Total (" + allOffers.length + " items): ",
			"Total Wishlist (" + allOffers.length + " ofertas): ") + costParts.join(" + ");
		var totalTf = makeText(totalLbl, 13, 0xFFD54F, true);
		totalTf.x = 12;
		totalTf.y = 10;
		bar.addChild(totalTf);

		var walletStr = LocaleText.t("Your gold: ", "Tu oro: ") + formatCoins(playerGold);
		if (totalGems > 0)
			walletStr += "  |  " + LocaleText.t("Gems: ", "Gemas: ") + formatCoins(playerGems);
		var walletTf = makeText(walletStr, 12, 0xCFD8DC, false);
		walletTf.x = totalTf.x + totalTf.width + 24;
		walletTf.y = 11;
		bar.addChild(walletTf);

		var verdictParts:Array<String> = [];
		if (goldOk) {
			var spare = playerGold - totalGold;
			verdictParts.push(LocaleText.t("ENOUGH GOLD! (+" + formatCoins(spare) + " left)",
				"TE ALCANZA! (sobran " + formatCoins(spare) + " oro)"));
		} else {
			var need = totalGold - playerGold;
			verdictParts.push(LocaleText.t("NEED " + formatCoins(need) + " MORE GOLD",
				"TE FALTAN " + formatCoins(need) + " ORO"));
		}
		if (totalGems > 0 && !gemsOk) {
			verdictParts.push(LocaleText.t("+" + formatCoins(totalGems - playerGems) + " gems",
				"+" + formatCoins(totalGems - playerGems) + " gemas"));
		}

		var vColor = allOk ? 0x69F0AE : 0xFFAB40;
		var vBg = allOk ? 0x1B3D24 : 0x3A2214;
		var vTf = makeText(verdictParts.join(" · "), 12, vColor, true);
		var pillW = vTf.width + 20;
		var pill = new Sprite();
		pill.graphics.lineStyle(1, vColor, 0.75);
		pill.graphics.beginFill(vBg, 1.0);
		pill.graphics.drawRoundRect(0, 0, pillW, 24, 5, 5);
		pill.graphics.endFill();
		vTf.x = 10;
		vTf.y = 4;
		pill.addChild(vTf);
		pill.x = barW - pillW - 10;
		pill.y = 7;
		bar.addChild(pill);

		return y + barH + 10;
	}

	static function formatCoins(n:Int):String {
		var neg = n < 0;
		var s = Std.string(neg ? -n : n);
		var sep = LocaleText.spanish ? "." : ",";
		var out = "";
		var len = s.length;
		for (i in 0...len) {
			if (i > 0 && (len - i) % 3 == 0)
				out += sep;
			out += s.charAt(i);
		}
		return (neg ? "-" : "") + out;
	}

	static function renderBisReferenceBar(ctx:Context, parent:Sprite, rule:WeaponRule, weaponId:Int, weaponLabel:String, profile:String,
			y:Float, isWatched:Bool = false, onToggleWatch:Int->Void = null):Float {
		var barH = 40.0;
		var barW = WIN_W - PAD * 2;
		var bar = new Sprite();
		bar.x = PAD;
		bar.y = y;
		bar.graphics.lineStyle(1, 0xFFD54F, 0.75);
		bar.graphics.beginFill(0x231F14, 0.92);
		bar.graphics.drawRoundRect(0, 0, barW, barH, 6, 6);
		bar.graphics.endFill();
		parent.addChild(bar);

		var watchBtnW = 148.0;
		var watchBtn = makeButton(isWatched ? LocaleText.t("Watching (75+)", "Siguiendo (75+)") : LocaleText.t("+ Watch (75+)",
			"+ Seguir (75+)"), isWatched ? 0x4A3310 : 0x262A36, isWatched ? 0xFFD54F : 0xFFE082, watchBtnW, 26, function() {
			if (onToggleWatch != null)
				onToggleWatch(weaponId);
		});
		watchBtn.x = barW - watchBtnW - 8;
		watchBtn.y = 7;
		bar.addChild(watchBtn);

		var cx:Float = 8;
		IconLoader.attachWeaponIcon(ctx, weaponId, 100, true, 32.0, bar, cx, 4);
		cx += 38;

		var wTitle = weaponLabel != "" ? weaponLabel : rule.name;
		var baseTier = rule.effectiveTier(profile);
		var titleTf = makeText(truncate(wTitle, 22) + " [" + baseTier + "]  BiS (" + LocaleText.profileName(profile) + "):", 12, 0xFFD54F, true);
		titleTf.x = cx;
		titleTf.y = 11;
		bar.addChild(titleTf);
		cx += titleTf.width + 10;

		var pairs = Evaluator.buildBisPairs(rule, profile);
		var maxBarX = barW - watchBtnW - 18;
		for (i in 0...pairs.length) {
			var p = pairs[i];
			if (i > 0) {
				var sepTf = makeText("  /  ", 12, 0xFFB74D, true);
				sepTf.x = cx;
				sepTf.y = 11;
				bar.addChild(sepTf);
				cx += sepTf.width;
			}
			var symA = IconLoader.iconForModType(p.modA);
			if (symA != "") {
				IconLoader.attachModifierIcon(ctx, symA, 20.0, bar, cx, 10);
				cx += 23;
			}
			var tfA = makeText(LocaleText.modName(p.modA), 11, 0xFFF8E1, true);
			tfA.x = cx;
			tfA.y = 12;
			bar.addChild(tfA);
			cx += tfA.width;

			var plusTf = makeText(" + ", 11, 0xFFB74D, false);
			plusTf.x = cx;
			plusTf.y = 12;
			bar.addChild(plusTf);
			cx += plusTf.width;

			var symB = IconLoader.iconForModType(p.modB);
			if (symB != "") {
				IconLoader.attachModifierIcon(ctx, symB, 20.0, bar, cx, 10);
				cx += 23;
			}
			var tfB = makeText(LocaleText.modName(p.modB), 11, 0xFFF8E1, true);
			tfB.x = cx;
			tfB.y = 12;
			bar.addChild(tfB);
			cx += tfB.width;
		}

		// Recommended synergistic legendaries (up to 2)
		if (rule.legendarySynergy != null && rule.legendarySynergy.length > 0 && cx + 90 < maxBarX) {
			var legSep = makeText("   |   Leg: ", 11, 0xCE93D8, true);
			legSep.x = cx;
			legSep.y = 12;
			bar.addChild(legSep);
			cx += legSep.width;

			var maxLegs = rule.legendarySynergy.length > 2 ? 2 : rule.legendarySynergy.length;
			for (k in 0...maxLegs) {
				var lConst = rule.legendarySynergy[k];
				if (k > 0) {
					var slTf = makeText(" / ", 11, 0xAB47BC, false);
					slTf.x = cx;
					slTf.y = 12;
					bar.addChild(slTf);
					cx += slTf.width;
				}
				var lSym = IconLoader.iconForLegendary(lConst);
				if (lSym != "" && cx + 22 < maxBarX) {
					IconLoader.attachModifierIcon(ctx, lSym, 20.0, bar, cx, 10);
					cx += 23;
				}
				var lName = LocaleText.legendaryName(lConst);
				var lTf = makeText(lName, 11, 0xE1BEE7, true);
				if (cx + lTf.width > maxBarX)
					break;
				lTf.x = cx;
				lTf.y = 12;
				bar.addChild(lTf);
				cx += lTf.width;
			}
		}

		return y + barH + 10;
	}

	static function renderModifiersCell(ctx:Context, parent:Sprite, o:ScheduledOffer, startX:Float, y:Float, maxX:Float):Void {
		var mx:Float = startX;
		var drawn = 0;

		for (i in 0...o.regularMods.length) {
			var m = o.regularMods[i];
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
			if (sym != "" && mx + 23 <= maxX) {
				IconLoader.attachModifierIcon(ctx, sym, 22.0, parent, mx, y);
				mx += 25;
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

		if (o.legendaryMod != null && mx + 28 < maxX) {
			if (drawn > 0) {
				var sepTf = makeText("+", 11, 0x7E57C2, false);
				sepTf.x = mx;
				sepTf.y = y + 2;
				parent.addChild(sepTf);
				mx += sepTf.width + 5;
			}
			var lm = o.legendaryMod;
			var lSym = lm.iconName != "" ? lm.iconName : IconLoader.iconForLegendary(lm.constant);
			if (lSym != "" && mx + 23 <= maxX) {
				IconLoader.attachModifierIcon(ctx, lSym, 22.0, parent, mx, y);
				mx += 25;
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
			addCol(parent, "-", startX, y + 2, 0x607D8B, false, 11);
		}
	}

	static function addCol(parent:Sprite, text:String, x:Float, y:Float, color:Int, bold:Bool, size:Int = 11):Void {
		var tf = makeText(text, size, color, bold);
		tf.x = x;
		tf.y = y;
		parent.addChild(tf);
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

	static function makeButton(label:String, bg:Int, fg:Int, w:Float, h:Float, onClick:Void->Void):Sprite {
		var btn = new Sprite();
		btn.buttonMode = onClick != null;
		btn.mouseChildren = false;
		btn.graphics.lineStyle(1, fg, 0.45);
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
