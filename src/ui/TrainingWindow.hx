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

class StatMilestone {
	public var labelEn:String;
	public var labelEs:String;
	public var level:Int;
	public var points:Int;
	public var isCurrentHero:Bool;

	public function new(labelEn:String, labelEs:String, level:Int, points:Int, isCurrentHero:Bool = false) {
		this.labelEn = labelEn;
		this.labelEs = labelEs;
		this.level = level;
		this.points = points;
		this.isCurrentHero = isCurrentHero;
	}
}

/** On-demand Training / Stat Allocation guide window for Lv 1-99 Story and Asc 0-10 (Lv 100-150) UR. */
class TrainingWindow extends Sprite {
	public static inline final WIN_W = 980.0;
	public static inline final WIN_H = 696.0;
	static inline final PAD = 16.0;

	public var selectedHero:String = "";
	public var milestoneIdx:Int = 0;
	public var confirmOpen(get, never):Bool;
	public var dropdownOpen(get, never):Bool;

	var onClose:Void->Void;
	var onSelectHero:String->Void;
	var onSelectProfile:String->Void;
	var onRefresh:Void->Void;
	var onApplyBuild:(String, String, Array<Int>, Bool) -> Void;
	var onSetAutoTrain:(String, String) -> Void;
	var body:Sprite;
	var dropdown:DropdownMenu;
	var confirmLayer:Sprite;

	public function new(onClose:Void->Void, onSelectHero:String->Void, onSelectProfile:String->Void, onRefresh:Void->Void,
			onApplyBuild:(String, String, Array<Int>, Bool) -> Void, onSetAutoTrain:(String, String) -> Void) {
		super();
		this.onClose = onClose;
		this.onSelectHero = onSelectHero;
		this.onSelectProfile = onSelectProfile;
		this.onRefresh = onRefresh;
		this.onApplyBuild = onApplyBuild;
		this.onSetAutoTrain = onSetAutoTrain;
		visible = false;

		body = new Sprite();
		addChild(body);

		dropdown = new DropdownMenu(WIN_W, WIN_H, PAD);
		addChild(dropdown);

		confirmLayer = new Sprite();
		confirmLayer.visible = false;
		addChild(confirmLayer);
	}

	function get_dropdownOpen():Bool {
		return dropdown != null && dropdown.isOpen;
	}

	public function closeDropdown():Void {
		if (dropdown != null)
			dropdown.close();
	}

	function get_confirmOpen():Bool {
		return confirmLayer != null && confirmLayer.visible;
	}

	public function closeConfirm():Void {
		if (confirmLayer == null)
			return;
		while (confirmLayer.numChildren > 0)
			confirmLayer.removeChildAt(0);
		confirmLayer.graphics.clear();
		confirmLayer.visible = false;
	}

	public function refresh(ctx:Context, heroName:String, profile:String, guide:HeroStatGuide, currentLevel:Int, currentAsc:Int,
			currentStats:Array<Int>, earnedPoints:Int = 0, isSelectedInTraining:Bool = false, playerGems:Int = 0, busyMessage:String = "",
			autoTrainProfile:String = "", heroNames:Array<String> = null):Void {
		closeDropdown();
		closeConfirm();
		while (body.numChildren > 0)
			body.removeChildAt(0);

		var milestones = buildMilestones(profile, currentLevel, currentAsc, currentStats, earnedPoints);
		if (milestoneIdx < 0)
			milestoneIdx = 0;
		if (milestoneIdx >= milestones.length)
			milestoneIdx = milestones.length - 1;
		var activeMs = milestones[milestoneIdx];

		var g = graphics;
		g.clear();
		g.lineStyle(2, 0xFFB74D, 0.92);
		g.beginFill(0x12151E, 0.97);
		g.drawRoundRect(0, 0, WIN_W, WIN_H, 10, 10);
		g.endFill();

		// Header
		var title = makeText(LocaleText.t("Training Stats Guide (Lv 1-150 & Ascensions)", "Guia de Entrenamiento / Stats (Nv 1-150 y Ascensiones)"),
			17, 0xFFB74D, true);
		title.x = PAD;
		title.y = PAD - 2;
		body.addChild(title);

		var closeBtn = makeButton("X", 0x3A1E24, 0xFF8A80, 30, 26, function() {
			visible = false;
			if (onClose != null)
				onClose();
		});
		closeBtn.x = WIN_W - PAD - 30;
		closeBtn.y = PAD - 3;
		body.addChild(closeBtn);

		// Controls row (Hero + Profile + Level/Ascension dropdowns)
		var fy = PAD + 34;
		var fx = PAD;

		var heroBtnX = fx;
		var heroBtn = makeHeroButton(ctx, heroName, truncate(heroName, 15) + " v", 0x1F3A52, 0xE1F5FE, 198, 28, function() {
			var opts:Array<DropdownOption> = [];
			if (heroNames != null) {
				for (hn in heroNames) {
					var h = hn;
					opts.push(DropdownOption.hero(h, 0xE0E6ED, RatingsDb.normalizeKey(h) == RatingsDb.normalizeKey(heroName), h, function() {
						milestoneIdx = 0;
						if (onSelectHero != null)
							onSelectHero(h);
					}));
				}
			}
			dropdown.show(ctx, "hero", heroBtnX, fy + 30, 212, opts);
		});
		heroBtn.x = fx;
		heroBtn.y = fy;
		body.addChild(heroBtn);
		fx += 206;

		var profBtnX = fx;
		var profBtn = makeButton(LocaleText.t("Profile: ", "Perfil: ") + LocaleText.profileName(profile) + " v", 0x2A3244, 0xFFD54F, 168, 28,
			function() {
				var profs = [Evaluator.PROFILE_ULT_DPS, Evaluator.PROFILE_ULT_TANK, Evaluator.PROFILE_LEVELING];
				var opts:Array<DropdownOption> = [];
				for (p in profs) {
					var pf = p;
					opts.push(DropdownOption.text(LocaleText.profileName(pf), 0xFFD54F, profile == pf, function() {
						milestoneIdx = 0;
						if (onSelectProfile != null)
							onSelectProfile(pf);
					}));
				}
				dropdown.show(ctx, "profile", profBtnX, fy + 30, 168, opts);
			});
		profBtn.x = fx;
		profBtn.y = fy;
		body.addChild(profBtn);
		fx += 176;

		// Milestone / Level / Ascension selector (< [Label v] >)
		var prevBtn = makeButton("<", milestoneIdx > 0 ? 0x2A3244 : 0x1A1F2B, milestoneIdx > 0 ? 0xFFFFFF : 0x546E7A, 28, 28, function() {
			if (milestoneIdx > 0) {
				milestoneIdx--;
				if (onRefresh != null)
					onRefresh();
			}
		});
		prevBtn.x = fx;
		prevBtn.y = fy;
		body.addChild(prevBtn);
		fx += 32;

		var msBoxX = fx;
		var msLbl = (LocaleText.spanish ? activeMs.labelEs : activeMs.labelEn) + " v";
		var msBox = makeButton(msLbl, activeMs.isCurrentHero ? 0x1B3B24 : 0x2D2618, activeMs.isCurrentHero ? 0x81C784 : 0xFFD54F, 274, 28,
			function() {
				var opts:Array<DropdownOption> = [];
				for (mIdx in 0...milestones.length) {
					var ms = milestones[mIdx];
					var targetIdx = mIdx;
					opts.push(DropdownOption.text(LocaleText.spanish ? ms.labelEs : ms.labelEn, ms.isCurrentHero ? 0x81C784 : 0xFFD54F,
						mIdx == milestoneIdx, function() {
							milestoneIdx = targetIdx;
							if (onRefresh != null)
								onRefresh();
						}));
				}
				dropdown.show(ctx, "milestone", msBoxX, fy + 30, 274, opts);
			});
		msBox.x = fx;
		msBox.y = fy;
		body.addChild(msBox);
		fx += 278;

		var nextBtn = makeButton(">", milestoneIdx < milestones.length - 1 ? 0x2A3244 : 0x1A1F2B,
			milestoneIdx < milestones.length - 1 ? 0xFFFFFF : 0x546E7A, 28, 28, function() {
				if (milestoneIdx < milestones.length - 1) {
					milestoneIdx++;
					if (onRefresh != null)
						onRefresh();
				}
			});
		nextBtn.x = fx;
		nextBtn.y = fy;
		body.addChild(nextBtn);

		var ptsInfo = makeText(activeMs.points + " pts (max 75/stat)", 11, 0x90A4AE, true);
		ptsInfo.x = WIN_W - PAD - ptsInfo.width;
		ptsInfo.y = fy + 7;
		body.addChild(ptsInfo);

		var y:Float = fy + 40;
		var sep = new Sprite();
		sep.graphics.lineStyle(1, 0x2E3548, 0.9);
		sep.graphics.moveTo(PAD, y - 4);
		sep.graphics.lineTo(WIN_W - PAD, y - 4);
		body.addChild(sep);

		if (guide == null) {
			var emptyTf = makeText(LocaleText.t("No stat guide available for this hero.", "No hay guia de stats para este heroe."), 13, 0xB0BEC5,
				false);
			emptyTf.x = PAD;
			emptyTf.y = y + 20;
			body.addChild(emptyTf);
			return;
		}

		var plan = guide.getProfile(profile);
		if (plan == null)
			return;

		var target = plan.allocate(activeMs.points);
		var hasLive = (currentStats != null && currentStats.length == 4);
		var innerW = WIN_W - PAD * 2;

		// Column header
		var hdrStat = makeText(LocaleText.t("STAT (IN-GAME ORDER)", "STAT (ORDEN DEL JUEGO)"), 11, 0x90A4AE, true);
		hdrStat.x = PAD + 6;
		hdrStat.y = y;
		body.addChild(hdrStat);

		var hdrBar = makeText(LocaleText.t("RECOMMENDED ALLOCATION (0 - 75)", "DISTRIBUCION RECOMENDADA (0 - 75)"), 11, 0x90A4AE, true);
		hdrBar.x = PAD + 356;
		hdrBar.y = y;
		body.addChild(hdrBar);

		var hdrLive = makeText(hasLive ? LocaleText.t("YOUR HERO NOW", "TU HEROE ACTUAL") : LocaleText.t("TARGET", "OBJETIVO"), 11, 0x90A4AE, true);
		hdrLive.x = PAD + 740;
		hdrLive.y = y;
		body.addChild(hdrLive);
		y += 24;

		// 4 Stat Rows with official smoothed icons from db_icon_stats.swf
		for (i in 0...4) {
			var sm = guide.stats[i];
			var tgtVal = target[i];
			var rowH = 56.0;

			var rowBg = new Sprite();
			rowBg.graphics.lineStyle(1, tgtVal >= 75 ? 0xFFD54F : 0x2A3244, tgtVal >= 75 ? 0.55 : 0.85);
			rowBg.graphics.beginFill(i % 2 == 0 ? 0x1A1F2D : 0x151926, 0.92);
			rowBg.graphics.drawRoundRect(PAD, y, innerW, rowH - 4, 6, 6);
			rowBg.graphics.endFill();
			body.addChild(rowBg);

			// Framed 36x36 official stat icon
			var badge = new Sprite();
			badge.x = PAD + 10;
			badge.y = y + 8;
			badge.graphics.lineStyle(1, 0x455A64, 0.85);
			badge.graphics.beginFill(0x10141E, 0.95);
			badge.graphics.drawRoundRect(0, 0, 36, 36, 5, 5);
			badge.graphics.endFill();
			body.addChild(badge);
			IconLoader.attachStatIcon(ctx, sm.iconName, 30.0, badge, 3, 3);

			var primaryName = LocaleText.spanish ? sm.nameEs : sm.nameEn;
			var nameTf = makeText((i + 1) + ". " + primaryName, 13, 0xFFFFFF, true);
			nameTf.x = PAD + 56;
			nameTf.y = y + 8;
			body.addChild(nameTf);

			if (LocaleText.spanish && sm.nameEn != "" && sm.nameEn != sm.nameEs) {
				var subTf = makeText("(" + sm.nameEn + ")", 10, 0x78909C, false);
				subTf.x = PAD + 56;
				subTf.y = y + 27;
				body.addChild(subTf);
			}

			// Visual progress bar (0..75)
			var barX = PAD + 356;
			var barY = y + 17;
			var barW = 260.0;
			var barH = 18.0;
			var fillRatio = tgtVal / 75.0;
			var barColor = tgtVal >= 75 ? 0xFFD54F : (tgtVal > 0 ? 0x4FC3F7 : 0x37474F);

			var barSp = new Sprite();
			barSp.graphics.lineStyle(1, 0x37474F, 0.9);
			barSp.graphics.beginFill(0x0E1118, 0.95);
			barSp.graphics.drawRoundRect(barX, barY, barW, barH, 4, 4);
			barSp.graphics.endFill();
			if (fillRatio > 0) {
				barSp.graphics.lineStyle(0);
				barSp.graphics.beginFill(barColor, 0.92);
				barSp.graphics.drawRoundRect(barX + 1, barY + 1, Math.max(4, (barW - 2) * fillRatio), barH - 2, 3, 3);
				barSp.graphics.endFill();
			}
			// Show live hero current marker tick on the bar when available
			if (hasLive) {
				var curRatio = Math.min(1.0, Math.max(0.0, currentStats[i] / 75.0));
				var tx = barX + 1 + (barW - 2) * curRatio;
				barSp.graphics.lineStyle(2, 0xFFFFFF, 0.9);
				barSp.graphics.moveTo(tx, barY - 2);
				barSp.graphics.lineTo(tx, barY + barH + 2);
			}
			body.addChild(barSp);

			var valTf = makeText(tgtVal + " / 75", 13, barColor, true);
			valTf.x = barX + barW + 14;
			valTf.y = y + 16;
			body.addChild(valTf);

			// Live comparison vs player's actual allocated stat
			if (hasLive) {
				var cur = currentStats[i];
				var diff = tgtVal - cur;
				var liveStr = "";
				var liveCol = 0xB0BEC5;
				if (diff == 0) {
					liveStr = LocaleText.t("Now: " + cur + "  (OK!)", "Actual: " + cur + "  (OK!)");
					liveCol = 0x66BB6A;
				} else if (diff > 0) {
					liveStr = LocaleText.t("Now: " + cur + "  (+" + diff + " to add)", "Actual: " + cur + "  (+" + diff + " subir)");
					liveCol = 0x81D4FA;
				} else {
					liveStr = LocaleText.t("Now: " + cur + "  (" + diff + " over)", "Actual: " + cur + "  (" + diff + " sobra)");
					liveCol = 0xFFB74D;
				}
				var liveTf = makeText(liveStr, 12, liveCol, true);
				liveTf.x = PAD + 740;
				liveTf.y = y + 17;
				body.addChild(liveTf);
			} else {
				var pct = Math.round(fillRatio * 100);
				var pctTf = makeText(pct + "%", 12, barColor, true);
				pctTf.x = PAD + 740;
				pctTf.y = y + 17;
				body.addChild(pctTf);
			}

			y += rowH;
		}

		y += 6;

		// Card 1: Exact Step-by-Step Priority Order with 16x16 stat icons
		var ordCard = new Sprite();
		ordCard.x = PAD;
		ordCard.y = y;
		body.addChild(ordCard);

		var ordLbl = makeText(LocaleText.t("Step-by-Step Priority Order:", "Orden de Prioridad (Paso a Paso):"), 12, 0xFFD54F, true);
		ordLbl.x = 12;
		ordLbl.y = 8;
		ordCard.addChild(ordLbl);

		var sx:Float = 12;
		var sy:Float = 30;
		var maxCardX = innerW - 14;
		for (k in 0...plan.steps.length) {
			var st = plan.steps[k];
			if (st.statIndex < 0 || st.statIndex >= guide.stats.length)
				continue;
			var sm = guide.stats[st.statIndex];
			var sName = LocaleText.spanish ? sm.nameEs : sm.nameEn;
			var stepTxt = (k + 1) + ") " + sName + " -> " + st.cap;
			var stepTf = makeText(stepTxt, 11, 0xE0E6ED, k < 2);
			var needW = 20 + stepTf.width + 18;
			if (k > 0 && sx + needW > maxCardX) {
				sx = 12;
				sy += 24;
			}
			IconLoader.attachStatIcon(ctx, sm.iconName, 16.0, ordCard, sx, sy);
			stepTf.x = sx + 20;
			stepTf.y = sy + 1;
			ordCard.addChild(stepTf);
			sx += needW;
		}
		var ordH = sy + 26;
		ordCard.graphics.lineStyle(1, 0x2E3548, 0.9);
		ordCard.graphics.beginFill(0x161A26, 0.94);
		ordCard.graphics.drawRoundRect(0, 0, innerW, ordH, 6, 6);
		ordCard.graphics.endFill();
		y += ordH + 8;

		// Card 2: Strategy Explanation & Ascension Roadmap (Asc 0 -> Asc 10)
		var stratCard = new Sprite();
		stratCard.x = PAD;
		stratCard.y = y;
		body.addChild(stratCard);

		var noteTxt = LocaleText.spanish ? plan.noteEs : plan.noteEn;
		var noteTf = makeText(noteTxt, 11, 0xCFD8DC, false);
		noteTf.multiline = true;
		noteTf.wordWrap = true;
		noteTf.width = innerW - 24;
		noteTf.x = 12;
		noteTf.y = 8;
		stratCard.addChild(noteTf);

		var ascTxt = LocaleText.spanish ? plan.ascNoteEs : plan.ascNoteEn;
		var ascTf = makeText(ascTxt, 11, 0x81C784, true);
		ascTf.multiline = true;
		ascTf.wordWrap = true;
		ascTf.width = innerW - 24;
		ascTf.x = 12;
		ascTf.y = noteTf.y + noteTf.height + 6;
		stratCard.addChild(ascTf);

		var stratH = ascTf.y + ascTf.height + 10;
		stratCard.graphics.lineStyle(1, 0x2E3548, 0.9);
		stratCard.graphics.beginFill(0x161A26, 0.94);
		stratCard.graphics.drawRoundRect(0, 0, innerW, stratH, 6, 6);
		stratCard.graphics.endFill();
		y += stratH + 10;

		// Action bar: Apply / Retrain selected build to player's real hero points
		var actionBar = new Sprite();
		actionBar.x = PAD;
		actionBar.y = y;
		var actionH = 52.0;
		actionBar.graphics.lineStyle(1, 0x37474F, 0.9);
		actionBar.graphics.beginFill(0x141A28, 0.96);
		actionBar.graphics.drawRoundRect(0, 0, innerW, actionH, 6, 6);
		actionBar.graphics.endFill();
		body.addChild(actionBar);

		var actualPts = earnedPoints > 0 ? earnedPoints : (currentLevel > 0 ? Std.int(Math.min(300, currentLevel * 2)) : 0);
		var actualTarget = plan.allocate(actualPts);
		var alreadyApplied = false;
		var needsRetrain = false;
		if (hasLive) {
			alreadyApplied = true;
			for (i in 0...4) {
				if (currentStats[i] != actualTarget[i])
					alreadyApplied = false;
				if (currentStats[i] > actualTarget[i])
					needsRetrain = true;
			}
		}

		var actInfoStr = "";
		var actInfoCol = 0xB0BEC5;
		var btnLabel = "";
		var btnBg = 0x222836;
		var btnFg = 0x607D8B;
		var btnClick:Void->Void = null;

		if (busyMessage != "") {
			actInfoStr = busyMessage;
			actInfoCol = 0xFFD54F;
			btnLabel = LocaleText.t("Working...", "Aplicando...");
		} else if (!hasLive || actualPts <= 0) {
			actInfoStr = LocaleText.t("Hero not unlocked or no training points available yet.",
				"Heroe no desbloqueado o sin puntos de entrenamiento disponibles.");
			btnLabel = LocaleText.t("Unavailable", "No disponible");
		} else if (!isSelectedInTraining) {
			actInfoStr = LocaleText.t("Select " + heroName + " in the Training bar below to apply this build.",
				"Selecciona a " + heroName + " en la barra inferior de Training para aplicar esta build.");
			actInfoCol = 0xFFD54F;
			btnLabel = LocaleText.t("Select in Training", "Elegi en Training");
		} else if (alreadyApplied) {
			actInfoStr = LocaleText.t("Your " + heroName + " already matches " + LocaleText.profileName(profile) + " (" + actualTarget.join(" / ")
				+ ").", "Tu " + heroName + " ya tiene aplicada la build " + LocaleText.profileName(profile) + " (" + actualTarget.join(" / ") + ").");
			actInfoCol = 0x66BB6A;
			btnLabel = LocaleText.t("Build Applied (OK)", "Build ya aplicada");
			btnBg = 0x162E1C;
			btnFg = 0x66BB6A;
		} else if (needsRetrain) {
			actInfoStr = LocaleText.t("Target for your " + actualPts + " pts: " + actualTarget.join(" / ") + "  |  Requires Retrain (20 Gems)",
				"Objetivo para tus " + actualPts + " pts: " + actualTarget.join(" / ") + "  |  Requiere Retrain (20 Gemas)");
			actInfoCol = 0xFFB74D;
			btnLabel = LocaleText.t("Retrain & Train Build (20 Gems)", "Reentrenar y Entrenar (20 Gemas)");
			btnBg = 0x4A2B0D;
			btnFg = 0xFFB74D;
			btnClick = function() {
				openConfirmModal(ctx, heroName, profile, guide, currentStats, actualTarget, actualPts, true, playerGems);
			};
		} else {
			actInfoStr = LocaleText.t("Target for your " + actualPts + " pts: " + actualTarget.join(" / ") + "  |  Uses unspent points (Free)",
				"Objetivo para tus " + actualPts + " pts: " + actualTarget.join(" / ") + "  |  Usa tus puntos disponibles (Gratis)");
			actInfoCol = 0x81C784;
			btnLabel = LocaleText.t("Train This Build (Free)", "Entrenar esta Build (Gratis)");
			btnBg = 0x1B3D24;
			btnFg = 0x69F0AE;
			btnClick = function() {
				openConfirmModal(ctx, heroName, profile, guide, currentStats, actualTarget, actualPts, false, playerGems);
			};
		}

		var actTitle = makeText(LocaleText.t("Quick Apply (" + LocaleText.profileName(profile) + ")",
			"Aplicar Rapido (" + LocaleText.profileName(profile) + ")"), 11, 0x90A4AE, true);
		actTitle.x = 12;
		actTitle.y = 7;
		actionBar.addChild(actTitle);

		var actTf = makeText(actInfoStr, 12, actInfoCol, true);
		actTf.x = 12;
		actTf.y = 25;
		actionBar.addChild(actTf);

		var actBtnW = 280.0;
		var actBtn = makeButton(btnLabel, btnBg, btnFg, actBtnW, 34, btnClick);
		actBtn.x = innerW - actBtnW - 10;
		actBtn.y = 9;
		actionBar.addChild(actBtn);
		y += actionH + 8;

		// Auto-Leveling Bar: automatically spend future level-up points in dungeons & town
		var autoBar = new Sprite();
		autoBar.x = PAD;
		autoBar.y = y;
		var autoH = 42.0;
		var autoOn = (autoTrainProfile != null && autoTrainProfile != "");
		var autoMatchesCurrent = autoOn && (autoTrainProfile == profile);
		autoBar.graphics.lineStyle(1, autoOn ? 0x26A69A : 0x2E3548, autoOn ? 0.92 : 0.85);
		autoBar.graphics.beginFill(autoOn ? 0x102424 : 0x131824, 0.95);
		autoBar.graphics.drawRoundRect(0, 0, innerW, autoH, 6, 6);
		autoBar.graphics.endFill();
		body.addChild(autoBar);

		var autoStatusStr = if (!hasLive) {
			LocaleText.t("Auto-Train on Level Up: Unlock this hero first.", "Auto-Subir al subir de nivel: Desbloquea este heroe primero.");
		} else if (!autoOn) {
			LocaleText.t("Auto-Train on Level Up: OFF  |  Spends new points in dungeons & town.",
				"Auto-Subir al subir nivel: OFF  |  Sube stats solo (dungeons y ciudad).");
		} else if (autoMatchesCurrent) {
			LocaleText.t("Auto-Train ACTIVE (" + heroName + "): " + LocaleText.profileName(autoTrainProfile)
				+ "  |  Works in dungeons & town.", "Auto-Subir ACTIVO (" + heroName + "): " + LocaleText.profileName(autoTrainProfile)
				+ "  |  Sube stats solo (dungeons y ciudad).");
		} else {
			LocaleText.t("Auto-Train ACTIVE (" + heroName + "): " + LocaleText.profileName(autoTrainProfile)
				+ "  (viewing " + LocaleText.profileName(profile) + ")", "Auto-Subir ACTIVO (" + heroName + "): "
				+ LocaleText.profileName(autoTrainProfile) + "  (viendo " + LocaleText.profileName(profile) + ")");
		};
		var autoTf = makeText(autoStatusStr, 11, autoOn ? 0x80CBC4 : 0x90A4AE, autoOn);
		autoTf.x = 12;
		autoTf.y = 13;
		autoBar.addChild(autoTf);

		if (hasLive) {
			if (!autoOn) {
				var onBtnW = 240.0;
				var onBtn = makeButton(LocaleText.t("Enable Auto-Train (" + LocaleText.profileName(profile) + ")",
					"Activar Auto-Subir (" + LocaleText.profileName(profile) + ")"), 0x123836, 0x4DB6AC, onBtnW, 28, function() {
					if (onSetAutoTrain != null)
						onSetAutoTrain(heroName, profile);
				});
				onBtn.x = innerW - onBtnW - 10;
				onBtn.y = 7;
				autoBar.addChild(onBtn);
			} else if (autoMatchesCurrent) {
				var offBtnW = 240.0;
				var offBtn = makeButton(LocaleText.t("Auto-Train ON · Click to Turn OFF", "Auto-Subir ON · Desactivar"), 0x194234, 0x69F0AE,
					offBtnW, 28, function() {
					if (onSetAutoTrain != null)
						onSetAutoTrain(heroName, "");
				});
				offBtn.x = innerW - offBtnW - 10;
				offBtn.y = 7;
				autoBar.addChild(offBtn);
			} else {
				var offSmW = 76.0;
				var offSm = makeButton("OFF", 0x3A1E24, 0xFF8A80, offSmW, 28, function() {
					if (onSetAutoTrain != null)
						onSetAutoTrain(heroName, "");
				});
				offSm.x = innerW - offSmW - 10;
				offSm.y = 7;
				autoBar.addChild(offSm);

				var swW = 196.0;
				var swBtn = makeButton(LocaleText.t("Switch to " + LocaleText.profileName(profile),
					"Cambiar a " + LocaleText.profileName(profile)), 0x123836, 0x4DB6AC, swW, 28, function() {
					if (onSetAutoTrain != null)
						onSetAutoTrain(heroName, profile);
				});
				swBtn.x = offSm.x - swW - 8;
				swBtn.y = 7;
				autoBar.addChild(swBtn);
			}
		}

		// Footer
		var foot = makeText(LocaleText.t("Use < > to preview Lv 1-99 Story or Ascensions 0 to 10 (Lv 100-150). White tick on bar = your current stat. Esc to close.",
			"Usa < > para ver Nv 1-99 Historia o Ascensiones 0 a 10 (Nv 100-150). Linea blanca en barra = tu stat actual. Esc para cerrar."), 10,
			0x607D8B, false);
		foot.x = PAD;
		foot.y = WIN_H - 22;
		body.addChild(foot);
	}

	function openConfirmModal(ctx:Context, heroName:String, profile:String, guide:HeroStatGuide, currentStats:Array<Int>, targetStats:Array<Int>,
			earnedPts:Int, needsRetrain:Bool, playerGems:Int):Void {
		closeConfirm();
		confirmLayer.visible = true;

		// Semi-transparent click blocker over the full TrainingWindow
		confirmLayer.graphics.beginFill(0x06080D, 0.80);
		confirmLayer.graphics.drawRoundRect(0, 0, WIN_W, WIN_H, 10, 10);
		confirmLayer.graphics.endFill();

		var cw = 540.0;
		var ch = 350.0;
		var cx = Math.round((WIN_W - cw) / 2);
		var cy = Math.round((WIN_H - ch) / 2);

		var box = new Sprite();
		box.x = cx;
		box.y = cy;
		var borderCol = needsRetrain ? 0xFFB74D : 0x69F0AE;
		box.graphics.lineStyle(2, borderCol, 0.95);
		box.graphics.beginFill(0x141824, 0.99);
		box.graphics.drawRoundRect(0, 0, cw, ch, 10, 10);
		box.graphics.endFill();
		confirmLayer.addChild(box);

		var titleStr = needsRetrain ? LocaleText.t("Confirm Retrain & Apply Build",
			"Confirmar Reentrenamiento y Build") : LocaleText.t("Confirm Train Build", "Confirmar Entrenamiento de Build");
		var titleTf = makeText(titleStr, 16, borderCol, true);
		titleTf.x = 18;
		titleTf.y = 14;
		box.addChild(titleTf);

		var subStr = heroName + "  ·  " + LocaleText.profileName(profile) + "  (" + earnedPts + " pts)";
		var subTf = makeText(subStr, 12, 0xE0E6ED, true);
		subTf.x = 18;
		subTf.y = 39;
		box.addChild(subTf);

		var ry = 68.0;
		for (i in 0...4) {
			var sm = guide.stats[i];
			var cur = currentStats[i];
			var tgt = targetStats[i];
			var diff = tgt - cur;

			var rowBg = new Sprite();
			rowBg.graphics.beginFill(i % 2 == 0 ? 0x1B2130 : 0x161B28, 0.92);
			rowBg.graphics.drawRoundRect(18, ry, cw - 36, 30, 5, 5);
			rowBg.graphics.endFill();
			box.addChild(rowBg);

			IconLoader.attachStatIcon(ctx, sm.iconName, 20.0, box, 24, ry + 5);

			var sName = LocaleText.spanish ? sm.nameEs : sm.nameEn;
			var nameTf = makeText((i + 1) + ". " + sName, 12, 0xFFFFFF, true);
			nameTf.x = 52;
			nameTf.y = ry + 6;
			box.addChild(nameTf);

			var diffStr = diff == 0 ? " (=)" : (diff > 0 ? (" (+" + diff + ")") : (" (" + diff + ")"));
			var diffCol = diff == 0 ? 0x66BB6A : (diff > 0 ? 0x81D4FA : 0xFFB74D);
			var valTf = makeText(cur + "  ->  " + tgt + diffStr, 12, diffCol, true);
			valTf.x = cw - 26 - valTf.width;
			valTf.y = ry + 6;
			box.addChild(valTf);

			ry += 34;
		}

		// Cost / warning banner
		var enoughGems = !needsRetrain || playerGems >= 20;
		var warnBgCol = !enoughGems ? 0x3A161A : (needsRetrain ? 0x302210 : 0x132B1A);
		var warnBdCol = !enoughGems ? 0xEF5350 : (needsRetrain ? 0xFFB74D : 0x66BB6A);
		var warnTxtCol = !enoughGems ? 0xFF8A80 : (needsRetrain ? 0xFFE082 : 0xA5D6A7);

		var warnMsg = if (!enoughGems) {
			LocaleText.t("Not enough Gems: you have " + playerGems + " Gems and Retrain costs 20 Gems.",
				"Gemas insuficientes: tenes " + playerGems + " Gemas y Reentrenar cuesta 20 Gemas.");
		} else if (needsRetrain) {
			LocaleText.t("Cost: 20 Gems (you have " + playerGems
				+ "). Clicking Confirm will pay 20 Gems to Retrain and apply this build automatically.",
				"Costo: 20 Gemas (tenes " + playerGems
				+ "). Al confirmar se pagaran 20 Gemas de Retrain y se aplicara esta build automaticamente.");
		} else {
			LocaleText.t("Cost: 0 Gems (spends your unspent Training Points directly).",
				"Costo: 0 Gemas (asigna directamente tus puntos de Training disponibles).");
		};

		var warnY = ry + 8;
		var warnTf = makeText(warnMsg, 11, warnTxtCol, false);
		warnTf.multiline = true;
		warnTf.wordWrap = true;
		warnTf.width = cw - 56;
		warnTf.x = 28;
		warnTf.y = warnY + 8;

		var warnH = Math.max(46.0, warnTf.height + 16);
		var warnBox = new Sprite();
		warnBox.graphics.lineStyle(1, warnBdCol, 0.85);
		warnBox.graphics.beginFill(warnBgCol, 0.95);
		warnBox.graphics.drawRoundRect(18, warnY, cw - 36, warnH, 6, 6);
		warnBox.graphics.endFill();
		box.addChild(warnBox);
		box.addChild(warnTf);

		var btnY = ch - 50;
		var cancelBtn = makeButton(LocaleText.t("Cancel", "Cancelar"), 0x262C3B, 0xCFD8DC, 160, 34, function() {
			closeConfirm();
		});
		cancelBtn.x = 18;
		cancelBtn.y = btnY;
		box.addChild(cancelBtn);

		var confirmLbl = needsRetrain ? LocaleText.t("Confirm (20 Gems)", "Confirmar (20 Gemas)") : LocaleText.t("Confirm & Train",
			"Confirmar y Entrenar");
		var confirmBtn = makeButton(confirmLbl, enoughGems ? (needsRetrain ? 0x5A330F : 0x1B4D28) : 0x222630,
			enoughGems ? borderCol : 0x546E7A, 220, 34, enoughGems ? function() {
				closeConfirm();
				if (onApplyBuild != null)
					onApplyBuild(heroName, profile, targetStats.copy(), needsRetrain);
			} : null);
		confirmBtn.x = cw - 18 - 220;
		confirmBtn.y = btnY;
		box.addChild(confirmBtn);
	}

	static function buildMilestones(profile:String, curLevel:Int, curAsc:Int, curStats:Array<Int>, earnedPoints:Int = 0):Array<StatMilestone> {
		var list:Array<StatMilestone> = [];

		// If the player owns this hero, put their exact current level/points first!
		if (curLevel > 0) {
			var spent = 0;
			if (curStats != null) {
				for (v in curStats)
					spent += v;
			}
			var estPts = earnedPoints > 0 ? earnedPoints : curLevel * 2;
			if (spent > estPts)
				estPts = spent;
			if (estPts > 300)
				estPts = 300;
			var ascStr = curAsc > 0 ? (" · Asc " + curAsc) : "";
			list.push(new StatMilestone("Your Hero: Lv." + curLevel + ascStr + " (" + estPts + " pts)",
				"Tu Heroe: Nv." + curLevel + ascStr + " (" + estPts + " pts)", curLevel, estPts, true));
		}

		if (profile == Evaluator.PROFILE_LEVELING) {
			var storyLevels = [20, 40, 60, 80, 99, 100];
			for (lv in storyLevels) {
				list.push(new StatMilestone("Story Lv." + lv + " (" + (lv * 2) + " pts)", "Historia Nv." + lv + " (" + (lv * 2) + " pts)", lv,
					lv * 2, false));
			}
		} else {
			for (asc in 0...11) {
				var lv = 100 + asc * 5;
				var pts = lv * 2;
				var tagEn = asc == 0 ? ("No Asc · Lv.100 (200 pts)") : ("Asc " + asc + " · Lv." + lv + " (" + pts + " pts)");
				var tagEs = asc == 0 ? ("Sin Asc · Nv.100 (200 pts)") : ("Asc " + asc + " · Nv." + lv + " (" + pts + " pts)");
				list.push(new StatMilestone(tagEn, tagEs, lv, pts, false));
			}
		}

		return list;
	}

	static function truncate(s:String, maxLen:Int):String {
		if (s == null)
			return "";
		return s.length > maxLen ? (s.substr(0, maxLen - 2) + "..") : s;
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
