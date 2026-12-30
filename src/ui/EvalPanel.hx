package mods.build_gear_advisor.ui;

import mods.api.Context;
import mods.build_gear_advisor.Evaluator;
import mods.build_gear_advisor.LocaleText;
import mods.build_gear_advisor.ui.IconLoader;
import openfl.display.Sprite;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;

class EvalPanel extends Sprite {
	static inline final MIN_WIDTH = 296.0;
	static inline final MAX_WIDTH = 420.0;
	static inline final PAD = 10.0;

	public var panelWidth:Float = MIN_WIDTH;
	public var panelHeight:Float = 60.0;

	var lastSignature:String = "";
	var content:Sprite;

	public function new() {
		super();
		mouseEnabled = false;
		mouseChildren = false;
		content = new Sprite();
		content.mouseEnabled = false;
		content.mouseChildren = false;
		addChild(content);
	}

	public function render(ctx:Context, res:EvalResult, showCompare:Bool, showBreakdown:Bool, showBis:Bool):Void {
		var sig = res.signature() + "|" + (showCompare ? "1" : "0") + "|" + (showBreakdown ? "1" : "0") + "|" + (showBis ? "1" : "0") + "|"
			+ (LocaleText.spanish ? "es" : "en") + "|" + LocaleText.toggleKeyLabel + "|" + LocaleText.langKeyLabel + "|"
			+ LocaleText.profileKeyLabel;
		if (sig == lastSignature)
			return;
		lastSignature = sig;

		while (content.numChildren > 0)
			content.removeChildAt(0);

		var isWishlist = res.wishlistTag != null && res.wishlistTag != "";
		var accent = isWishlist ? 0xFFD54F : Evaluator.tierColor(res.tier);
		var y:Float = PAD;
		var maxW:Float = MIN_WIDTH - PAD * 2;
		var innerMaxX = MAX_WIDTH - PAD;

		// Prominent golden Wishlist banner right at the top of the tooltip!
		if (isWishlist) {
			var wishPill = makeWishlistBanner(res.wishlistTag);
			wishPill.x = PAD;
			wishPill.y = y;
			content.addChild(wishPill);
			if (wishPill.width > maxW)
				maxW = wishPill.width;
			y += wishPill.height + 6;
		}

		// Header: [Tier] Score/100 RollLabel
		var tierColor = Evaluator.tierColor(res.tier);
		var tierPill = makePill(res.tier, tierColor, 0x10131A, 13, true);
		tierPill.x = PAD;
		tierPill.y = y;
		content.addChild(tierPill);

		var scoreTxt = res.hasData ? (res.score + "/100") : "--";
		var titleText = scoreTxt + "  " + LocaleText.rollLabel(res.tier);
		var titleTf = makeText(titleText, 13, 0xF5F7FA, true);
		titleTf.x = PAD + tierPill.width + 7;
		titleTf.y = y + 1;
		content.addChild(titleTf);

		var headerRight = titleTf.x + titleTf.width;
		if (headerRight - PAD > maxW)
			maxW = headerRight - PAD;

		// Pills row: Profile + Base Line Tier + Sub-Role + Rank
		var tagRowX = PAD;
		y += Math.max(tierPill.height, titleTf.height) + 5;

		var profPill = makePill(LocaleText.profileName(res.profile), 0x262C3D, 0xB3E5FC, 10, true, 0x3E4B66);
		profPill.x = tagRowX;
		profPill.y = y;
		content.addChild(profPill);
		tagRowX += profPill.width + 5;

		if (res.hasData) {
			var lineLabel = "Base: " + res.weaponLineTier;
			var lineColor = Evaluator.tierColor(res.weaponLineTier);
			var linePill = makePill(lineLabel, 0x232938, lineColor, 10, true, lineColor);
			linePill.x = tagRowX;
			linePill.y = y;
			content.addChild(linePill);
			tagRowX += linePill.width + 5;

			if (res.subRole != "") {
				var rolePill = makePill(res.subRole, 0x1E2A38, 0x80DEEA, 10, true, 0x2F4B63);
				rolePill.x = tagRowX;
				rolePill.y = y;
				content.addChild(rolePill);
				tagRowX += rolePill.width + 5;
			}
			if (res.matchedRank > 0) {
				var rkLabel = res.matchedRank == 1 ? "#1 BiS" : ("#" + res.matchedRank + " Combo");
				var rkColor = res.matchedRank == 1 ? 0xFFD54F : 0xB0BEC5;
				var rkPill = makePill(rkLabel, 0x26231B, rkColor, 10, true, rkColor);
				rkPill.x = tagRowX;
				rkPill.y = y;
				content.addChild(rkPill);
				tagRowX += rkPill.width + 5;
			}
		}
		if (tagRowX - PAD > maxW)
			maxW = tagRowX - PAD;
		y += 22;

		// Combo details line with inline modifier icons
		if (res.comboMods != null && res.comboMods.length > 0) {
			var cx:Float = PAD;
			if (res.comboPrefix != "") {
				var prefTf = makeText(res.comboPrefix, 11, 0xE0E6ED, res.matchedRank == 1);
				prefTf.x = cx;
				prefTf.y = y;
				content.addChild(prefTf);
				cx += prefTf.width + 2;
			}
			for (i in 0...res.comboMods.length) {
				var m = res.comboMods[i];
				if (i > 0) {
					var plusTf = makeText(" + ", 11, 0x90A4AE, false);
					plusTf.x = cx;
					plusTf.y = y;
					content.addChild(plusTf);
					cx += plusTf.width;
				}
				var sym = m.iconName != "" ? m.iconName : IconLoader.iconForModType(m.type);
				if (sym != "") {
					IconLoader.attachModifierIcon(ctx, sym, 15.0, content, cx, y + 1);
					cx += 17;
				}
				var mTf = makeText(m.shortLabel(), 11, 0xE0E6ED, false);
				mTf.x = cx;
				mTf.y = y;
				content.addChild(mTf);
				cx += mTf.width;
			}
			if (cx - PAD > maxW)
				maxW = cx - PAD;
			y += 19;
		} else if (res.comboLine != "") {
			var comboTf = makeText(res.comboLine, 11, 0xE0E6ED, false);
			comboTf.x = PAD;
			comboTf.y = y;
			content.addChild(comboTf);
			if (comboTf.width > maxW)
				maxW = comboTf.width;
			y += comboTf.height + 2;
		}

		// Target BiS hint line(s) with inline official modifier icons
		if (showBis && res.bisPairs != null && res.bisPairs.length > 0) {
			var bx:Float = PAD;
			var lblTf = makeText(LocaleText.t("Target BiS: ", "Buscar BiS: "), 10, 0xFFCC80, true);
			lblTf.x = bx;
			lblTf.y = y;
			content.addChild(lblTf);
			var indentX = PAD + lblTf.width + 2;
			bx = indentX;

			for (idx in 0...res.bisPairs.length) {
				var p = res.bisPairs[idx];
				var nameA = LocaleText.modName(p.modA);
				var nameB = LocaleText.modName(p.modB);
				var iconA = IconLoader.iconForModType(p.modA);
				var iconB = IconLoader.iconForModType(p.modB);

				// Measure pair width so second pair wraps cleanly instead of overflowing MAX_WIDTH
				var tfA = makeText(nameA, 10, 0xFFCC80, false);
				var tfPlus = makeText(" + ", 10, 0xFFB74D, false);
				var tfB = makeText(nameB, 10, 0xFFCC80, false);
				var pairW = (iconA != "" ? 16.0 : 0.0) + tfA.width + tfPlus.width + (iconB != "" ? 16.0 : 0.0) + tfB.width;

				if (idx > 0) {
					if (bx + 14 + pairW > innerMaxX) {
						y += 17;
						bx = indentX;
					} else {
						var slashTf = makeText(" / ", 10, 0xFFB74D, false);
						slashTf.x = bx;
						slashTf.y = y;
						content.addChild(slashTf);
						bx += slashTf.width;
					}
				}

				if (iconA != "") {
					IconLoader.attachModifierIcon(ctx, iconA, 14.0, content, bx, y + 1);
					bx += 16;
				}
				tfA.x = bx;
				tfA.y = y;
				content.addChild(tfA);
				bx += tfA.width;

				tfPlus.x = bx;
				tfPlus.y = y;
				content.addChild(tfPlus);
				bx += tfPlus.width;

				if (iconB != "") {
					IconLoader.attachModifierIcon(ctx, iconB, 14.0, content, bx, y + 1);
					bx += 16;
				}
				tfB.x = bx;
				tfB.y = y;
				content.addChild(tfB);
				bx += tfB.width;

				if (bx - PAD > maxW)
					maxW = bx - PAD;
			}
			y += 18;
		}

		// Legendary details line with inline legendary icon
		if (res.legendaryLine != "") {
			var lx:Float = PAD;
			var legLbl = makeText("LEG: ", 11, 0xCE93D8, true);
			legLbl.x = lx;
			legLbl.y = y;
			content.addChild(legLbl);
			lx += legLbl.width + 1;

			var legSym = res.legendaryIcon != "" ? res.legendaryIcon : IconLoader.iconForLegendary(res.legendaryConstant);
			if (legSym != "") {
				IconLoader.attachModifierIcon(ctx, legSym, 15.0, content, lx, y + 1);
				lx += 17;
			}

			var legTf = makeText(res.legendaryLine, 11, 0xCE93D8, true);
			legTf.x = lx;
			legTf.y = y;
			content.addChild(legTf);
			lx += legTf.width;
			if (lx - PAD > maxW)
				maxW = lx - PAD;
			y += 19;
		}

		// Non-stacking legendary warning with icon
		if (res.stackWarningLine != "") {
			var wx:Float = PAD;
			var exclTf = makeText("! ", 10, 0xFF8A65, true);
			exclTf.x = wx;
			exclTf.y = y;
			content.addChild(exclTf);
			wx += exclTf.width;

			var wSym = res.legendaryIcon != "" ? res.legendaryIcon : IconLoader.iconForLegendary(res.legendaryConstant);
			if (wSym != "") {
				IconLoader.attachModifierIcon(ctx, wSym, 14.0, content, wx, y + 1);
				wx += 16;
			}

			var warnTf = makeText(res.stackWarningLine, 10, 0xFF8A65, true);
			warnTf.x = wx;
			warnTf.y = y;
			content.addChild(warnTf);
			wx += warnTf.width;
			if (wx - PAD > maxW)
				maxW = wx - PAD;
			y += 18;
		}

		// Score breakdown line
		if (showBreakdown && res.breakdownLine != "") {
			var bdTf = makeText(res.breakdownLine, 10, 0x90A4AE, false);
			bdTf.x = PAD;
			bdTf.y = y;
			content.addChild(bdTf);
			if (bdTf.width > maxW)
				maxW = bdTf.width;
			y += bdTf.height + 3;
		}

		// Shop calendar forecast line (word-wrapped cleanly for full readable sentences)
		if (res.shopForecastLine != "") {
			var fcColor = res.shopForecastBest ? 0xFFD54F : 0x80DEEA;
			var fcTf = makeText(res.shopForecastLine, 10, fcColor, res.shopForecastBest);
			var maxLineW = MAX_WIDTH - PAD * 2;
			if (fcTf.width > maxLineW) {
				fcTf.multiline = true;
				fcTf.wordWrap = true;
				fcTf.width = maxLineW;
			}
			fcTf.x = PAD;
			fcTf.y = y;
			content.addChild(fcTf);
			if (fcTf.width > maxW)
				maxW = fcTf.width;
			y += fcTf.height + 4;
		}

		// Comparison section
		if (showCompare && (res.comparisons.length > 0 || res.compareNote != "")) {
			var sepY = y + 2;
			y += 8;

			var hdr = (res.heroName != "" ? res.heroName + " - " : "")
				+ (res.familyLabel != "" ? res.familyLabel : LocaleText.t("Equipped", "Equipadas"));
			var cmpHdr = makeText(hdr, 10, 0x90A4AE, true);
			cmpHdr.x = PAD;
			cmpHdr.y = y;
			content.addChild(cmpHdr);
			if (cmpHdr.width > maxW)
				maxW = cmpHdr.width;
			y += cmpHdr.height + 3;

			if (res.comparisons.length == 0) {
				var noteTf = makeText(res.compareNote, 10, 0xB0BEC5, false);
				noteTf.x = PAD;
				noteTf.y = y;
				content.addChild(noteTf);
				if (noteTf.width > maxW)
					maxW = noteTf.width;
				y += noteTf.height + 3;
			} else {
				var slotKeys = ["J", "K", "L"];
				for (c in res.comparisons) {
					var sk = (c.slot >= 0 && c.slot < slotKeys.length) ? slotKeys[c.slot] : Std.string(c.slot + 1);
					var vColor = verdictColor(c.verdict);
					var vLabel = "[" + sk + "] " + LocaleText.verdictLabel(c.verdict);
					var deltaScore = c.candidateScore - c.equippedScore;
					var dScoreStr = (deltaScore >= 0 ? "+" : "") + deltaScore;
					var pwrStr = "";
					if (c.equippedPower > 0 && c.candidatePower > 0) {
						var pct = Math.round((c.candidatePower - c.equippedPower) * 100.0 / c.equippedPower);
						pwrStr = " | Pwr " + (pct >= 0 ? "+" : "") + pct + "%";
					}
					var rowText = c.isSameItem ? (vLabel + "  (" + c.equippedName + ")") : (vLabel + "  " + c.candidateScore + " vs "
						+ c.equippedScore + " (" + dScoreStr + ")" + pwrStr);

					var rowTf = makeText(rowText, 11, vColor, true);
					rowTf.x = PAD;
					rowTf.y = y;
					content.addChild(rowTf);
					if (rowTf.width > maxW)
						maxW = rowTf.width;
					y += rowTf.height + 1;

					if (!c.isSameItem && c.summary != "") {
						var sumTf = makeText("   " + c.summary, 10, 0xCFD8DC, false);
						sumTf.x = PAD;
						sumTf.y = y;
						content.addChild(sumTf);
						if (sumTf.width > maxW)
							maxW = sumTf.width;
						y += sumTf.height + 3;
					} else {
						y += 2;
					}
				}
			}

			var sep = new Sprite();
			sep.graphics.lineStyle(1, 0x2E3548, 0.9);
			sep.graphics.moveTo(PAD, sepY);
			sep.graphics.lineTo(Math.min(MAX_WIDTH, maxW + PAD * 2) - PAD, sepY);
			content.addChild(sep);
		}

		// Compact footer with key hints
		var hintParts:Array<String> = [];
		if (LocaleText.profileKeyLabel != "")
			hintParts.push(LocaleText.profileKeyLabel + " " + LocaleText.t("Profile", "Perfil"));
		if (LocaleText.toggleKeyLabel != "")
			hintParts.push(LocaleText.toggleKeyLabel + " " + LocaleText.t("Compare", "Comp"));
		if (LocaleText.langKeyLabel != "")
			hintParts.push(LocaleText.langKeyLabel + " ES/EN");
		if (hintParts.length > 0) {
			var hintTf = makeText(hintParts.join("  |  "), 9, 0x607D8B, false);
			hintTf.x = PAD;
			hintTf.y = y + 2;
			content.addChild(hintTf);
			if (hintTf.width > maxW)
				maxW = hintTf.width;
			y += hintTf.height + 4;
		}

		panelWidth = Math.min(MAX_WIDTH, Math.max(MIN_WIDTH, maxW + PAD * 2));
		panelHeight = y + PAD - 2;

		var g = graphics;
		g.clear();
		g.lineStyle(2, accent, 0.95);
		g.beginFill(0x141720, 0.94);
		g.drawRoundRect(0, 0, panelWidth, panelHeight, 8, 8);
		g.endFill();
	}

	static function verdictColor(verdict:String):Int {
		return switch (verdict) {
			case "UPGRADE": 0x66BB6A;
			case "SIDEGRADE": 0xFFD54F;
			case "DOWNGRADE": 0xEF5350;
			case "EQUIPPED": 0x4FC3F7;
			default: 0xB0BEC5;
		};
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

	static function makeWishlistBanner(text:String):Sprite {
		var s = new Sprite();
		s.mouseEnabled = false;
		s.mouseChildren = false;
		var tf = makeText(text, 12, 0xFFF59D, true);
		tf.x = 24;
		tf.y = 2;
		var w = tf.width + 32;
		var h = tf.height + 4;
		s.graphics.lineStyle(1.5, 0xFFD54F, 0.98);
		s.graphics.beginFill(0x453008, 1.0);
		s.graphics.drawRoundRect(0, 0, w, h, 5, 5);
		s.graphics.endFill();
		// Crisp vector 5-point gold star
		var cx = 12.0;
		var cy = h / 2.0;
		var rOut = 6.5;
		var rIn = 2.8;
		s.graphics.lineStyle(1, 0x3E2723, 0.9);
		s.graphics.beginFill(0xFFD54F, 1.0);
		for (i in 0...10) {
			var ang = -Math.PI / 2.0 + i * Math.PI / 5.0;
			var r = (i % 2 == 0) ? rOut : rIn;
			var px = cx + Math.cos(ang) * r;
			var py = cy + Math.sin(ang) * r;
			if (i == 0)
				s.graphics.moveTo(px, py);
			else
				s.graphics.lineTo(px, py);
		}
		s.graphics.endFill();
		s.addChild(tf);
		return s;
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
		s.graphics.drawRoundRect(0, 0, w, h, 5, 5);
		s.graphics.endFill();
		s.addChild(tf);
		return s;
	}
}
