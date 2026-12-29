package mods.weapon_evaluator.ui;

import mods.api.Context;
import mods.weapon_evaluator.LocaleText;
import mods.weapon_evaluator.RatingsDb;
import mods.weapon_evaluator.ui.IconLoader;
import openfl.display.Sprite;
import openfl.events.MouseEvent;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;

class BuildsWindow extends Sprite {
	public static inline final WIN_W = 980.0;
	public static inline final WIN_H = 655.0;
	static inline final PAD = 14.0;

	public var selectedHero:String = "";

	var onClose:Void->Void;
	var onCycleHero:Void->Void;
	var onCycleProfile:Void->Void;
	var onOpenPlanner:Void->Void;
	var body:Sprite;

	public function new(onClose:Void->Void, onCycleHero:Void->Void, onCycleProfile:Void->Void, onOpenPlanner:Void->Void) {
		super();
		this.onClose = onClose;
		this.onCycleHero = onCycleHero;
		this.onCycleProfile = onCycleProfile;
		this.onOpenPlanner = onOpenPlanner;
		visible = false;

		body = new Sprite();
		addChild(body);
	}

	public function refresh(ctx:Context, heroName:String, profile:String, builds:Array<HeroBuild>, familyByWeaponId:Map<Int, String>,
			db:RatingsDb, equippedWeaponIds:Map<Int, Bool>):Void {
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

		// Controls row
		var fy = PAD + 30;
		var fx = PAD;

		var heroBtnTxt = LocaleText.t("Hero: ", "Heroe: ") + (heroName != "" ? heroName : "Pyromancer");
		var heroBtn = makeButton(heroBtnTxt, 0x1F3A52, 0xE1F5FE, 180, 24, function() {
			if (onCycleHero != null)
				onCycleHero();
		});
		heroBtn.x = fx;
		heroBtn.y = fy;
		body.addChild(heroBtn);
		fx += 188;

		var profBtnTxt = LocaleText.t("Profile: ", "Perfil: ") + LocaleText.profileName(profile);
		var profBtn = makeButton(profBtnTxt, 0x2A3244, 0xFFD54F, 150, 24, function() {
			if (onCycleProfile != null)
				onCycleProfile();
		});
		profBtn.x = fx;
		profBtn.y = fy;
		body.addChild(profBtn);
		fx += 158;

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

		// Footer
		var foot = makeText(LocaleText.t("Green [EQ] = you already have that weapon equipped. Press Esc to close.",
			"Verde [EQ] = ya tenes esa arma equipada. Esc para cerrar."), 10, 0x607D8B, false);
		foot.x = PAD;
		foot.y = WIN_H - 26;
		body.addChild(foot);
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
