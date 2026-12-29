package mods.weapon_evaluator.ui;

import mods.api.Context;
import mods.weapon_evaluator.Evaluator;
import mods.weapon_evaluator.LocaleText;
import mods.weapon_evaluator.RatingsDb;
import mods.weapon_evaluator.ShopCalendar;
import mods.weapon_evaluator.ui.IconLoader;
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

	public var heroOnly:Bool = true;
	public var legendaryOnly:Bool = true;
	public var upgradesOnly:Bool = false;
	public var filterWeaponId:Int = 0;
	public var page:Int = 0;

	var onClose:Void->Void;
	var onFilterChanged:Void->Void;
	var onCycleProfile:Void->Void;
	var onCycleWeapon:Void->Void;
	var onOpenBuilds:Void->Void;
	var body:Sprite;

	public function new(onClose:Void->Void, onFilterChanged:Void->Void, onCycleProfile:Void->Void, onCycleWeapon:Void->Void,
			onOpenBuilds:Void->Void) {
		super();
		this.onClose = onClose;
		this.onFilterChanged = onFilterChanged;
		this.onCycleProfile = onCycleProfile;
		this.onCycleWeapon = onCycleWeapon;
		this.onOpenBuilds = onOpenBuilds;
		visible = false;

		body = new Sprite();
		addChild(body);
	}

	public function refresh(ctx:Context, allOffers:Array<ScoredOffer>, heroLabel:String, weaponLabel:String, profile:String, notableToday:Int,
			selectedRule:WeaponRule = null):Void {
		while (body.numChildren > 0)
			body.removeChildAt(0);

		var showBisBar = (filterWeaponId > 0 && selectedRule != null);
		var pageSize = showBisBar ? PAGE_SIZE_WITH_BIS : PAGE_SIZE_FULL;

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

		if (notableToday > 0) {
			var badgeTxt = LocaleText.t("TODAY: " + notableToday + " top deal(s)!", "HOY: " + notableToday + " oferta(s) top!");
			var badge = makeButton(badgeTxt, 0x1E3B25, 0x81C784, 180, 24, null);
			badge.x = title.x + title.width + 16;
			badge.y = PAD - 2;
			body.addChild(badge);
		}

		// Quick shortcut to Builds window
		var buildsBtn = makeButton(LocaleText.t("Builds", "Ver Builds"), 0x1A2E40, 0x4FC3F7, 94, 26, function() {
			visible = false;
			if (onOpenBuilds != null)
				onOpenBuilds();
		});
		buildsBtn.x = WIN_W - PAD - 134;
		buildsBtn.y = PAD - 3;
		body.addChild(buildsBtn);

		// Close button
		var closeBtn = makeButton("X", 0x3A1E24, 0xFF8A80, 30, 26, function() {
			visible = false;
			if (onClose != null)
				onClose();
		});
		closeBtn.x = WIN_W - PAD - 30;
		closeBtn.y = PAD - 3;
		body.addChild(closeBtn);

		// Filter buttons row
		var fy = PAD + 32;
		var fx = PAD;

		var heroTxt = heroOnly ? (LocaleText.t("Hero: ", "Heroe: ") + truncate(heroLabel, 15)) : LocaleText.t("Hero: All", "Heroe: Todos");
		var heroBtn = makeButton(heroTxt, heroOnly ? 0x1F3A52 : 0x252A38, 0xE1F5FE, 178, 26, function() {
			heroOnly = !heroOnly;
			filterWeaponId = 0;
			page = 0;
			if (onFilterChanged != null)
				onFilterChanged();
		});
		heroBtn.x = fx;
		heroBtn.y = fy;
		body.addChild(heroBtn);
		fx += 186;

		var wepTxt = filterWeaponId > 0 ? (LocaleText.t("Wep: ", "Arma: ") + truncate(weaponLabel, 18)) : LocaleText.t("Weapon: All", "Arma: Todas");
		var wepBtn = makeButton(wepTxt, filterWeaponId > 0 ? 0x263E42 : 0x252A38, 0x80DEEA, 210, 26, function() {
			page = 0;
			if (onCycleWeapon != null)
				onCycleWeapon();
		});
		wepBtn.x = fx;
		wepBtn.y = fy;
		body.addChild(wepBtn);
		fx += 218;

		var legTxt = legendaryOnly ? LocaleText.t("Leg Only", "Solo Leg") : LocaleText.t("All Rarity", "Todas");
		var legBtn = makeButton(legTxt, legendaryOnly ? 0x3A224A : 0x252A38, 0xE1BEE7, 96, 26, function() {
			legendaryOnly = !legendaryOnly;
			page = 0;
			if (onFilterChanged != null)
				onFilterChanged();
		});
		legBtn.x = fx;
		legBtn.y = fy;
		body.addChild(legBtn);
		fx += 104;

		var upgTxt = upgradesOnly ? LocaleText.t("Upgrades ON", "Mejoras SI") : LocaleText.t("Upgrades: All", "Mejoras: No");
		var upgBtn = makeButton(upgTxt, upgradesOnly ? 0x1D3B26 : 0x252A38, 0xA5D6A7, 122, 26, function() {
			upgradesOnly = !upgradesOnly;
			page = 0;
			if (onFilterChanged != null)
				onFilterChanged();
		});
		upgBtn.x = fx;
		upgBtn.y = fy;
		body.addChild(upgBtn);
		fx += 130;

		var profTxt = LocaleText.profileName(profile);
		var profBtn = makeButton(profTxt, 0x2A3244, 0xFFD54F, 108, 26, function() {
			if (onCycleProfile != null)
				onCycleProfile();
		});
		profBtn.x = fx;
		profBtn.y = fy;
		body.addChild(profBtn);

		var countTf = makeText(allOffers.length + LocaleText.t(" matches", " ofertas"), 11, 0x90A4AE, false);
		countTf.x = WIN_W - PAD - countTf.width;
		countTf.y = fy + 6;
		body.addChild(countTf);

		var y:Float = fy + 34;

		// BiS Reference Banner when a specific weapon is filtered
		if (showBisBar) {
			y = renderBisReferenceBar(ctx, body, selectedRule, filterWeaponId, weaponLabel, profile, y);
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

			var modsRightLimit = WIN_W - PAD - 4;
			for (idx in startIdx...endIdx) {
				var item = allOffers[idx];
				var o = item.offer;
				var ev = item.eval;
				var rowH = 44.0;

				var stripe = new Sprite();
				var bgCol = o.isToday ? 0x2B2718 : ((idx - startIdx) % 2 == 0 ? 0x1B202E : 0x141824);
				stripe.graphics.beginFill(bgCol, o.isToday ? 0.95 : 0.8);
				if (o.isToday)
					stripe.graphics.lineStyle(1, 0xFFD54F, 0.75);
				stripe.graphics.drawRoundRect(PAD - 4, y - 2, WIN_W - PAD * 2 + 8, rowH - 3, 5, 5);
				stripe.graphics.endFill();
				body.addChild(stripe);

				var tColor = Evaluator.tierColor(ev.tier);
				var priceStr = o.price >= 1000 ? (Math.round(o.price / 1000) + "k") : Std.string(o.price);
				if (o.currency != null && o.currency.toUpperCase() == "PREMIUM")
					priceStr += "g";
				var priceyWeak = (o.price >= 100000 && ev.score < 72);
				var priceColor = priceyWeak ? 0xEF9A9A : (o.price <= 50000 && ev.score >= 70 ? 0xA5D6A7 : 0xCFD8DC);
				var vsColor = item.isUpgradeVsEquipped ? 0x66BB6A : (item.vsEquippedLabel == "=" || item.vsEquippedLabel == "-" ? 0x90A4AE : 0xEF9A9A);
				var dateText = o.isToday ? LocaleText.t("TODAY", "HOY") : o.dateLabel;
				var dateColor = o.isToday ? 0xFFD54F : 0xCFD8DC;

				addCol(body, ev.tier + " " + ev.score, PAD, y + 11, tColor, true, 12);
				addCol(body, dateText, PAD + 74, y + 11, dateColor, o.isToday, 12);
				// Crisp 36x36 smoothed official weapon icon
				IconLoader.attachWeaponIcon(ctx, o.weaponId, o.level, o.isLegendaryRarity, 36.0, body, PAD + 144, y + 2);
				addCol(body, truncate(o.weaponName, 22), PAD + 188, y + 11, 0xFFFFFF, true, 12);
				addCol(body, Std.string(o.level), PAD + 382, y + 11, 0xB0BEC5, false, 12);
				addCol(body, priceStr, PAD + 428, y + 11, priceColor, priceyWeak, 12);
				addCol(body, item.vsEquippedLabel, PAD + 494, y + 11, vsColor, item.isUpgradeVsEquipped, 12);

				// Render modifier column with crisp 22x22 game icons inline
				renderModifiersCell(ctx, body, o, PAD + 560, y + 9, modsRightLimit);

				y += rowH;
			}
		}

		// Footer + Pagination controls
		var footY = WIN_H - 36;
		var foot = makeText(LocaleText.t("Sorted best-to-worst for active profile. Filter by weapon to see its BiS reference above. Esc to close.",
			"Ordenado de mejor a peor para tu perfil activo. Filtra por arma para ver su referencia BiS arriba. Esc para cerrar."), 11, 0x607D8B,
			false);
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

	static function renderBisReferenceBar(ctx:Context, parent:Sprite, rule:WeaponRule, weaponId:Int, weaponLabel:String, profile:String,
			y:Float):Float {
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
		var maxBarX = barW - 10;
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
