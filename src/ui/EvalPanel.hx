package mods.weapon_evaluator.ui;

import mods.api.Context;
import mods.weapon_evaluator.Evaluator;
import mods.weapon_evaluator.LocaleText;
import mods.weapon_evaluator.ui.IconLoader;
import openfl.display.Sprite;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;

class EvalPanel extends Sprite {
	static inline final MIN_WIDTH = 286.0;
	static inline final MAX_WIDTH = 360.0;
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

		var accent = Evaluator.tierColor(res.tier);
		var y:Float = PAD;
		var maxW:Float = MIN_WIDTH - PAD * 2;

		// Header: [Tier] Score/100 RollLabel  + real game modifier icons on the right
		var tierPill = makePill(res.tier, accent, 0x10131A, 13, true);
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

		// Attach up to 3 real modifier icons inline on the header right
		if (res.iconNames != null && res.iconNames.length > 0) {
			var ix = headerRight + 10;
			var count = res.iconNames.length > 3 ? 3 : res.iconNames.length;
			for (i in 0...count) {
				IconLoader.attachModifierIcon(ctx, res.iconNames[i], 18.0, content, ix, y);
				ix += 21;
			}
			headerRight = ix;
		}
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

		// Combo details line
		if (res.comboLine != "") {
			var comboTf = makeText(res.comboLine, 11, 0xE0E6ED, false);
			comboTf.x = PAD;
			comboTf.y = y;
			content.addChild(comboTf);
			if (comboTf.width > maxW)
				maxW = comboTf.width;
			y += comboTf.height + 2;
		}

		// Target BiS hint line (when weapon is not already #1 BiS)
		if (showBis && res.bisHintLine != "") {
			var bisTf = makeText(res.bisHintLine, 10, 0xFFCC80, false);
			bisTf.x = PAD;
			bisTf.y = y;
			content.addChild(bisTf);
			if (bisTf.width > maxW)
				maxW = bisTf.width;
			y += bisTf.height + 2;
		}

		// Legendary details line
		if (res.legendaryLine != "") {
			var legTf = makeText("LEG: " + res.legendaryLine, 11, 0xCE93D8, true);
			legTf.x = PAD;
			legTf.y = y;
			content.addChild(legTf);
			if (legTf.width > maxW)
				maxW = legTf.width;
			y += legTf.height + 2;
		}

		// Non-stacking legendary warning
		if (res.stackWarningLine != "") {
			var warnTf = makeText("! " + res.stackWarningLine, 10, 0xFF8A65, true);
			warnTf.x = PAD;
			warnTf.y = y;
			content.addChild(warnTf);
			if (warnTf.width > maxW)
				maxW = warnTf.width;
			y += warnTf.height + 3;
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

		// Shop calendar forecast line
		if (res.shopForecastLine != "") {
			var fcColor = res.shopForecastBest ? 0xFFD54F : 0x80DEEA;
			var fcTf = makeText(res.shopForecastLine, 10, fcColor, res.shopForecastBest);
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
