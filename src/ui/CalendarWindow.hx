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
	static inline final WIN_W = 740.0;
	static inline final WIN_H = 470.0;
	static inline final PAD = 14.0;

	public var heroOnly:Bool = true;
	public var legendaryOnly:Bool = true;

	var onClose:Void->Void;
	var onFilterChanged:Void->Void;
	var onCycleProfile:Void->Void;
	var body:Sprite;

	public function new(onClose:Void->Void, onFilterChanged:Void->Void, onCycleProfile:Void->Void) {
		super();
		this.onClose = onClose;
		this.onFilterChanged = onFilterChanged;
		this.onCycleProfile = onCycleProfile;
		visible = false;

		body = new Sprite();
		addChild(body);
	}

	public function refresh(offers:Array<ScoredOffer>, heroLabel:String, profile:String, totalUpcoming:Int):Void {
		while (body.numChildren > 0)
			body.removeChildAt(0);

		// Background panel
		var g = graphics;
		g.clear();
		g.lineStyle(2, 0xFFD54F, 0.9);
		g.beginFill(0x12151E, 0.96);
		g.drawRoundRect(0, 0, WIN_W, WIN_H, 10, 10);
		g.endFill();

		// Header bar
		var title = makeText(LocaleText.t("Upcoming Shop Weapons", "Calendario de Tienda (Futuras Ofertas)"), 16, 0xFFD54F, true);
		title.x = PAD;
		title.y = PAD;
		body.addChild(title);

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

		var heroTxt = heroOnly ? (LocaleText.t("Hero: ", "Heroe: ") + heroLabel) : LocaleText.t("Hero: All", "Heroe: Todos");
		var heroBtn = makeButton(heroTxt, heroOnly ? 0x1F3A52 : 0x252A38, 0xE1F5FE, 165, 24, function() {
			heroOnly = !heroOnly;
			if (onFilterChanged != null)
				onFilterChanged();
		});
		heroBtn.x = fx;
		heroBtn.y = fy;
		body.addChild(heroBtn);
		fx += 173;

		var legTxt = legendaryOnly ? LocaleText.t("Rarity: Legendary", "Rareza: Legendaria") : LocaleText.t("Rarity: All", "Rareza: Todas");
		var legBtn = makeButton(legTxt, legendaryOnly ? 0x3A224A : 0x252A38, 0xE1BEE7, 150, 24, function() {
			legendaryOnly = !legendaryOnly;
			if (onFilterChanged != null)
				onFilterChanged();
		});
		legBtn.x = fx;
		legBtn.y = fy;
		body.addChild(legBtn);
		fx += 158;

		var profTxt = LocaleText.t("Profile: ", "Perfil: ") + LocaleText.profileName(profile);
		var profBtn = makeButton(profTxt, 0x2A3244, 0xFFD54F, 145, 24, function() {
			if (onCycleProfile != null)
				onCycleProfile();
		});
		profBtn.x = fx;
		profBtn.y = fy;
		body.addChild(profBtn);

		var countTf = makeText(LocaleText.t("Indexed: ", "Total: ") + totalUpcoming, 10, 0x78909C, false);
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

		addCol(body, LocaleText.t("TIER", "TIER"), PAD, y, 0x90A4AE, true);
		addCol(body, LocaleText.t("DATE", "FECHA"), PAD + 68, y, 0x90A4AE, true);
		addCol(body, LocaleText.t("WEAPON", "ARMA"), PAD + 118, y, 0x90A4AE, true);
		addCol(body, LocaleText.t("LVL", "NVL"), PAD + 266, y, 0x90A4AE, true);
		addCol(body, LocaleText.t("PRICE", "PRECIO"), PAD + 300, y, 0x90A4AE, true);
		addCol(body, LocaleText.t("MODIFIERS", "MODIFICADORES"), PAD + 356, y, 0x90A4AE, true);
		y += 22;

		if (offers.length == 0) {
			var emptyTf = makeText(LocaleText.t("No upcoming offers match these filters.", "No hay ofertas futuras con estos filtros."), 12,
				0xB0BEC5, false);
			emptyTf.x = PAD;
			emptyTf.y = y + 16;
			body.addChild(emptyTf);
			return;
		}

		for (idx in 0...offers.length) {
			var item = offers[idx];
			var o = item.offer;
			var ev = item.eval;
			var rowH = 26.0;

			if (idx % 2 == 0) {
				var stripe = new Sprite();
				stripe.graphics.beginFill(0x1B202E, 0.75);
				stripe.graphics.drawRoundRect(PAD - 4, y - 2, WIN_W - PAD * 2 + 8, rowH - 2, 4, 4);
				stripe.graphics.endFill();
				body.addChild(stripe);
			}

			var tColor = Evaluator.tierColor(ev.tier);
			var priceStr = o.price >= 1000 ? (Math.round(o.price / 1000) + "k") : Std.string(o.price);
			if (o.currency != null && o.currency.toUpperCase() == "PREMIUM")
				priceStr += "g";
			var priceyWeak = (o.price >= 100000 && ev.score < 72);
			var priceColor = priceyWeak ? 0xEF9A9A : (o.price <= 50000 && ev.score >= 70 ? 0xA5D6A7 : 0xCFD8DC);

			addCol(body, ev.tier + " " + ev.score, PAD, y + 2, tColor, true);
			addCol(body, o.dateLabel, PAD + 68, y + 2, 0xCFD8DC, false);
			addCol(body, truncate(o.weaponName, 20), PAD + 118, y + 2, 0xFFFFFF, true);
			addCol(body, Std.string(o.level), PAD + 266, y + 2, 0xB0BEC5, false);
			addCol(body, priceStr, PAD + 300, y + 2, priceColor, priceyWeak);
			addCol(body, truncate(o.modsSummary(), 52), PAD + 356, y + 2, o.legendaryMod != null ? 0xCE93D8 : 0xB0BEC5, false);

			y += rowH;
			if (y > WIN_H - 32)
				break;
		}

		var foot = makeText(LocaleText.t("Sorted best-to-worst for active profile. Press Esc to close.",
			"Ordenado de mejor a peor segun tu perfil activo. Esc para cerrar."), 10, 0x607D8B, false);
		foot.x = PAD;
		foot.y = WIN_H - 22;
		body.addChild(foot);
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
		btn.buttonMode = true;
		btn.mouseChildren = false;
		btn.graphics.lineStyle(1, fg, 0.45);
		btn.graphics.beginFill(bg, 1.0);
		btn.graphics.drawRoundRect(0, 0, w, h, 5, 5);
		btn.graphics.endFill();

		var tf = makeText(label, 11, fg, true);
		tf.x = Math.round((w - tf.width) / 2);
		tf.y = Math.round((h - tf.height) / 2);
		btn.addChild(tf);

		btn.addEventListener(MouseEvent.CLICK, function(_:MouseEvent) {
			if (onClick != null)
				onClick();
		});
		return btn;
	}
}
