package mods.weapon_evaluator.ui;

import mods.weapon_evaluator.Evaluator;
import mods.weapon_evaluator.LocaleText;
import mods.weapon_evaluator.ShopCalendar;
import openfl.display.Sprite;
import openfl.events.MouseEvent;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;

class CalendarWindow extends Sprite {
	public static inline final WIN_W = 810.0;
	public static inline final WIN_H = 515.0;
	static inline final PAD = 14.0;
	static inline final PAGE_SIZE = 12;

	public var heroOnly:Bool = true;
	public var legendaryOnly:Bool = true;
	public var upgradesOnly:Bool = false;
	public var filterWeaponId:Int = 0;
	public var page:Int = 0;

	var onClose:Void->Void;
	var onFilterChanged:Void->Void;
	var onCycleProfile:Void->Void;
	var onCycleWeapon:Void->Void;
	var body:Sprite;

	public function new(onClose:Void->Void, onFilterChanged:Void->Void, onCycleProfile:Void->Void, onCycleWeapon:Void->Void) {
		super();
		this.onClose = onClose;
		this.onFilterChanged = onFilterChanged;
		this.onCycleProfile = onCycleProfile;
		this.onCycleWeapon = onCycleWeapon;
		visible = false;

		body = new Sprite();
		addChild(body);
	}

	public function refresh(allOffers:Array<ScoredOffer>, heroLabel:String, weaponLabel:String, profile:String, notableToday:Int):Void {
		while (body.numChildren > 0)
			body.removeChildAt(0);

		var totalPages = allOffers.length == 0 ? 1 : Math.ceil(allOffers.length / PAGE_SIZE);
		if (page >= totalPages)
			page = totalPages - 1;
		if (page < 0)
			page = 0;

		var g = graphics;
		g.clear();
		g.lineStyle(2, 0xFFD54F, 0.9);
		g.beginFill(0x12151E, 0.96);
		g.drawRoundRect(0, 0, WIN_W, WIN_H, 10, 10);
		g.endFill();

		// Header bar
		var title = makeText(LocaleText.t("Upcoming Shop Calendar", "Calendario de Tienda (Futuras Ofertas)"), 16, 0xFFD54F, true);
		title.x = PAD;
		title.y = PAD;
		body.addChild(title);

		if (notableToday > 0) {
			var badgeTxt = LocaleText.t("TODAY: " + notableToday + " top deal(s)!", "HOY: " + notableToday + " oferta(s) top!");
			var badge = makeButton(badgeTxt, 0x1E3B25, 0x81C784, 165, 22, null);
			badge.x = title.x + title.width + 14;
			badge.y = PAD;
			body.addChild(badge);
		}

		// Close button
		var closeBtn = makeButton("X", 0x3A1E24, 0xFF8A80, 28, 24, function() {
			visible = false;
			if (onClose != null)
				onClose();
		});
		closeBtn.x = WIN_W - PAD - 28;
		closeBtn.y = PAD - 2;
		body.addChild(closeBtn);

		// Filter buttons row
		var fy = PAD + 30;
		var fx = PAD;

		var heroTxt = heroOnly ? (LocaleText.t("Hero: ", "Heroe: ") + truncate(heroLabel, 13)) : LocaleText.t("Hero: All", "Heroe: Todos");
		var heroBtn = makeButton(heroTxt, heroOnly ? 0x1F3A52 : 0x252A38, 0xE1F5FE, 152, 24, function() {
			heroOnly = !heroOnly;
			filterWeaponId = 0;
			page = 0;
			if (onFilterChanged != null)
				onFilterChanged();
		});
		heroBtn.x = fx;
		heroBtn.y = fy;
		body.addChild(heroBtn);
		fx += 158;

		var wepTxt = filterWeaponId > 0 ? (LocaleText.t("Wep: ", "Arma: ") + truncate(weaponLabel, 14)) : LocaleText.t("Weapon: All", "Arma: Todas");
		var wepBtn = makeButton(wepTxt, filterWeaponId > 0 ? 0x263E42 : 0x252A38, 0x80DEEA, 156, 24, function() {
			page = 0;
			if (onCycleWeapon != null)
				onCycleWeapon();
		});
		wepBtn.x = fx;
		wepBtn.y = fy;
		body.addChild(wepBtn);
		fx += 162;

		var legTxt = legendaryOnly ? LocaleText.t("Leg Only", "Solo Leg") : LocaleText.t("All Rarity", "Todas");
		var legBtn = makeButton(legTxt, legendaryOnly ? 0x3A224A : 0x252A38, 0xE1BEE7, 86, 24, function() {
			legendaryOnly = !legendaryOnly;
			page = 0;
			if (onFilterChanged != null)
				onFilterChanged();
		});
		legBtn.x = fx;
		legBtn.y = fy;
		body.addChild(legBtn);
		fx += 92;

		var upgTxt = upgradesOnly ? LocaleText.t("Upgrades ON", "Mejoras SI") : LocaleText.t("Upgrades: All", "Mejoras: No");
		var upgBtn = makeButton(upgTxt, upgradesOnly ? 0x1D3B26 : 0x252A38, 0xA5D6A7, 108, 24, function() {
			upgradesOnly = !upgradesOnly;
			page = 0;
			if (onFilterChanged != null)
				onFilterChanged();
		});
		upgBtn.x = fx;
		upgBtn.y = fy;
		body.addChild(upgBtn);
		fx += 114;

		var profTxt = LocaleText.profileName(profile);
		var profBtn = makeButton(profTxt, 0x2A3244, 0xFFD54F, 92, 24, function() {
			if (onCycleProfile != null)
				onCycleProfile();
		});
		profBtn.x = fx;
		profBtn.y = fy;
		body.addChild(profBtn);

		var countTf = makeText(allOffers.length + LocaleText.t(" matches", " ofertas"), 10, 0x78909C, false);
		countTf.x = WIN_W - PAD - countTf.width;
		countTf.y = fy + 5;
		body.addChild(countTf);

		// Table header
		var y = fy + 34;
		var sep = new Sprite();
		sep.graphics.lineStyle(1, 0x2E3548, 0.9);
		sep.graphics.moveTo(PAD, y - 4);
		sep.graphics.lineTo(WIN_W - PAD, y - 4);
		body.addChild(sep);

		addCol(body, "TIER", PAD, y, 0x90A4AE, true);
		addCol(body, LocaleText.t("DATE", "FECHA"), PAD + 66, y, 0x90A4AE, true);
		addCol(body, LocaleText.t("WEAPON", "ARMA"), PAD + 124, y, 0x90A4AE, true);
		addCol(body, LocaleText.t("LVL", "NVL"), PAD + 272, y, 0x90A4AE, true);
		addCol(body, LocaleText.t("PRICE", "PRECIO"), PAD + 306, y, 0x90A4AE, true);
		addCol(body, "VS EQ", PAD + 362, y, 0x90A4AE, true);
		addCol(body, LocaleText.t("MODIFIERS", "MODIFICADORES"), PAD + 414, y, 0x90A4AE, true);
		y += 22;

		if (allOffers.length == 0) {
			var emptyTf = makeText(LocaleText.t("No upcoming offers match these filters.", "No hay ofertas futuras con estos filtros."), 12,
				0xB0BEC5, false);
			emptyTf.x = PAD;
			emptyTf.y = y + 18;
			body.addChild(emptyTf);
		} else {
			var startIdx = page * PAGE_SIZE;
			var endIdx = startIdx + PAGE_SIZE;
			if (endIdx > allOffers.length)
				endIdx = allOffers.length;

			for (idx in startIdx...endIdx) {
				var item = allOffers[idx];
				var o = item.offer;
				var ev = item.eval;
				var rowH = 28.0;

				var stripe = new Sprite();
				var bgCol = o.isToday ? 0x2B2718 : ((idx - startIdx) % 2 == 0 ? 0x1B202E : 0x141824);
				stripe.graphics.beginFill(bgCol, o.isToday ? 0.95 : 0.78);
				if (o.isToday)
					stripe.graphics.lineStyle(1, 0xFFD54F, 0.7);
				stripe.graphics.drawRoundRect(PAD - 4, y - 2, WIN_W - PAD * 2 + 8, rowH - 2, 4, 4);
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

				addCol(body, ev.tier + " " + ev.score, PAD, y + 3, tColor, true);
				addCol(body, dateText, PAD + 66, y + 3, dateColor, o.isToday);
				addCol(body, truncate(o.weaponName, 20), PAD + 124, y + 3, 0xFFFFFF, true);
				addCol(body, Std.string(o.level), PAD + 272, y + 3, 0xB0BEC5, false);
				addCol(body, priceStr, PAD + 306, y + 3, priceColor, priceyWeak);
				addCol(body, item.vsEquippedLabel, PAD + 362, y + 3, vsColor, item.isUpgradeVsEquipped);
				addCol(body, truncate(o.modsSummary(), 52), PAD + 414, y + 3, o.legendaryMod != null ? 0xCE93D8 : 0xB0BEC5, false);

				y += rowH;
			}
		}

		// Footer + Pagination controls
		var footY = WIN_H - 34;
		var foot = makeText(LocaleText.t("Sorted best-to-worst for active profile. Esc to close.",
			"Ordenado de mejor a peor para tu perfil activo. Esc para cerrar."), 10, 0x607D8B, false);
		foot.x = PAD;
		foot.y = footY + 6;
		body.addChild(foot);

		if (totalPages > 1) {
			var prevBtn = makeButton("<", page > 0 ? 0x2A3244 : 0x1A1F2B, page > 0 ? 0xFFFFFF : 0x546E7A, 28, 22, function() {
				if (page > 0) {
					page--;
					if (onFilterChanged != null)
						onFilterChanged();
				}
			});
			prevBtn.x = WIN_W - PAD - 120;
			prevBtn.y = footY + 2;
			body.addChild(prevBtn);

			var pageTf = makeText((page + 1) + " / " + totalPages, 11, 0xCFD8DC, true);
			pageTf.x = WIN_W - PAD - 84 + Math.round((48 - pageTf.width) / 2);
			pageTf.y = footY + 5;
			body.addChild(pageTf);

			var nextBtn = makeButton(">", page < totalPages - 1 ? 0x2A3244 : 0x1A1F2B, page < totalPages - 1 ? 0xFFFFFF : 0x546E7A, 28, 22,
				function() {
					if (page < totalPages - 1) {
						page++;
						if (onFilterChanged != null)
							onFilterChanged();
					}
				});
			nextBtn.x = WIN_W - PAD - 32;
			nextBtn.y = footY + 2;
			body.addChild(nextBtn);
		}
	}

	static function addCol(parent:Sprite, text:String, x:Float, y:Float, color:Int, bold:Bool):Void {
		var tf = makeText(text, 11, color, bold);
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
