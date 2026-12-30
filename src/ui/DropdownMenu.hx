package mods.build_gear_advisor.ui;

import mods.api.Context;
import mods.build_gear_advisor.LocaleText;
import mods.build_gear_advisor.ui.IconLoader;
import openfl.display.Sprite;
import openfl.events.MouseEvent;
import openfl.text.TextField;
import openfl.text.TextFieldAutoSize;
import openfl.text.TextFormat;

/** Concrete option class (avoids anonymous struct @:optional primitives in DRH's compiled mod VM). */
class DropdownOption {
	public var label:String;
	public var color:Int;
	public var selected:Bool;
	public var heroName:String;
	public var weaponId:Int;
	public var weaponLeg:Bool;
	public var isHeader:Bool;
	public var onPick:Void->Void;

	public function new(label:String, color:Int, selected:Bool, heroName:String, weaponId:Int, weaponLeg:Bool, isHeader:Bool, onPick:Void->Void) {
		this.label = label;
		this.color = color;
		this.selected = selected;
		this.heroName = heroName;
		this.weaponId = weaponId;
		this.weaponLeg = weaponLeg;
		this.isHeader = isHeader;
		this.onPick = onPick;
	}

	public static function text(label:String, color:Int, selected:Bool, onPick:Void->Void):DropdownOption {
		return new DropdownOption(label, color, selected, "", 0, false, false, onPick);
	}

	public static function hero(label:String, color:Int, selected:Bool, heroName:String, onPick:Void->Void):DropdownOption {
		return new DropdownOption(label, color, selected, heroName, 0, false, false, onPick);
	}

	public static function weapon(label:String, color:Int, selected:Bool, weaponId:Int, weaponLeg:Bool, onPick:Void->Void):DropdownOption {
		return new DropdownOption(label, color, selected, "", weaponId, weaponLeg, false, onPick);
	}

	public static function header(label:String, heroName:String):DropdownOption {
		return new DropdownOption(label, 0xFFD54F, false, heroName, 0, false, true, null);
	}
}

/** Shared lightweight dropdown overlay with crisp large 36x36 icons & automatic pagination for long weapon lists. */
class DropdownMenu extends Sprite {
	public var openKey(default, null):String = "";
	public var isOpen(get, never):Bool;

	var winW:Float;
	var winH:Float;
	var pad:Float;

	public function new(winW:Float, winH:Float, pad:Float) {
		super();
		this.winW = winW;
		this.winH = winH;
		this.pad = pad;
	}

	function get_isOpen():Bool {
		return openKey != "";
	}

	public function close():Void {
		openKey = "";
		while (numChildren > 0)
			removeChildAt(0);
	}

	public function show(ctx:Context, key:String, x:Float, y:Float, colW:Float, opts:Array<DropdownOption>):Void {
		if (openKey == key) {
			close();
			return;
		}
		renderPage(ctx, key, x, y, colW, opts, 0);
	}

	function renderPage(ctx:Context, key:String, x:Float, y:Float, colW:Float, opts:Array<DropdownOption>, pageIndex:Int):Void {
		close();
		if (opts == null || opts.length == 0)
			return;
		openKey = key;

		var backdrop = new Sprite();
		backdrop.graphics.beginFill(0x000000, 0.01);
		backdrop.graphics.drawRect(0, 0, winW, winH);
		backdrop.graphics.endFill();
		backdrop.addEventListener(MouseEvent.CLICK, function(_:MouseEvent) close());
		addChild(backdrop);

		var hasHeroIcons = false;
		var hasWeaponIcons = false;
		for (o in opts) {
			if (o.heroName != "")
				hasHeroIcons = true;
			if (o.weaponId > 0)
				hasWeaponIcons = true;
		}
		var hasIcons = hasHeroIcons || hasWeaponIcons;

		var iconSize:Float = hasIcons ? 36.0 : 0.0;
		var rowH:Float = hasIcons ? 42.0 : 28.0;
		var effColW:Float = hasWeaponIcons ? Math.max(colW, 256.0) : (hasHeroIcons ? Math.max(colW, 240.0) : colW);

		var availH:Float = Math.max(220.0, winH - y - pad - 12.0);
		var maxColsFit:Int = Math.floor((winW - pad * 2.0 - 10.0 + 4.0) / (effColW + 4.0));
		if (maxColsFit < 1)
			maxColsFit = 1;
		if (maxColsFit > 4)
			maxColsFit = 4;

		var maxRowsNoPager:Int = Math.floor((availH - 10.0) / rowH);
		if (maxRowsNoPager < 4)
			maxRowsNoPager = 4;

		var needsPager:Bool = opts.length > (maxRowsNoPager * maxColsFit);
		var pagerH:Float = needsPager ? 34.0 : 0.0;
		var maxRows:Int = Math.floor((availH - 10.0 - pagerH) / rowH);
		if (maxRows < 4)
			maxRows = 4;

		var perPage:Int = maxRows * maxColsFit;
		var totalPages:Int = Math.ceil(opts.length / perPage);
		if (totalPages < 1)
			totalPages = 1;

		var curPage:Int = pageIndex;
		if (curPage < 0)
			curPage = 0;
		if (curPage >= totalPages)
			curPage = totalPages - 1;

		var startIdx:Int = curPage * perPage;
		var endIdx:Int = startIdx + perPage;
		if (endIdx > opts.length)
			endIdx = opts.length;
		var sliceCount:Int = endIdx - startIdx;

		var cols:Int = sliceCount > maxRows ? Math.ceil(sliceCount / maxRows) : 1;
		if (cols > maxColsFit)
			cols = maxColsFit;
		if (cols < 1)
			cols = 1;
		var rowsPerCol:Int = Math.ceil(sliceCount / cols);
		if (rowsPerCol < 1)
			rowsPerCol = 1;

		var totalW:Float = cols * effColW + (cols - 1) * 4.0 + 12.0;
		var totalH:Float = rowsPerCol * rowH + 12.0 + pagerH;

		var maxRight:Float = winW - pad;
		var menuX:Float = x;
		if (menuX + totalW > maxRight)
			menuX = maxRight - totalW;
		if (menuX < pad)
			menuX = pad;

		var menuY:Float = y;
		if (menuY + totalH > winH - pad)
			menuY = Math.max(pad, winH - pad - totalH);

		var menu = new Sprite();
		menu.x = menuX;
		menu.y = menuY;
		menu.graphics.beginFill(0x000000, 0.62);
		menu.graphics.drawRoundRect(3, 4, totalW, totalH, 7, 7);
		menu.graphics.endFill();
		menu.graphics.lineStyle(1.5, 0xFFD54F, 0.9);
		menu.graphics.beginFill(0x141926, 0.99);
		menu.graphics.drawRoundRect(0, 0, totalW, totalH, 7, 7);
		menu.graphics.endFill();
		addChild(menu);

		if (totalPages > 1) {
			menu.addEventListener(MouseEvent.MOUSE_WHEEL, function(e:MouseEvent) {
				if (e.delta < 0 && curPage < totalPages - 1)
					renderPage(ctx, key, x, y, colW, opts, curPage + 1);
				else if (e.delta > 0 && curPage > 0)
					renderPage(ctx, key, x, y, colW, opts, curPage - 1);
			});
		}

		var itemH:Float = rowH - 3.0;
		for (localIdx in 0...sliceCount) {
			var opt = opts[startIdx + localIdx];
			var col:Int = Math.floor(localIdx / rowsPerCol);
			var row:Int = localIdx % rowsPerCol;
			var rx:Float = 6.0 + col * (effColW + 4.0);
			var ry:Float = 6.0 + row * rowH;

			var item = new Sprite();
			item.x = rx;
			item.y = ry;
			item.mouseChildren = false;

			if (opt.isHeader) {
				item.buttonMode = false;
				item.mouseEnabled = false;
				item.graphics.beginFill(0x1E263A, 0.98);
				item.graphics.drawRoundRect(0, 2, effColW, itemH - 4, 5, 5);
				item.graphics.endFill();
				item.graphics.lineStyle(1.5, 0xFFD54F, 0.85);
				item.graphics.moveTo(4, itemH - 3);
				item.graphics.lineTo(effColW - 4, itemH - 3);

				var htx:Float = 8.0;
				if (opt.heroName != "") {
					var hSz:Float = Math.min(30.0, itemH - 7.0);
					IconLoader.attachHeroIcon(ctx, opt.heroName, hSz, item, htx, Math.round((itemH - hSz) / 2.0));
					htx += hSz + 8.0;
				}
				var htf = new TextField();
				htf.selectable = false;
				htf.mouseEnabled = false;
				htf.autoSize = TextFieldAutoSize.LEFT;
				htf.defaultTextFormat = new TextFormat("_sans", 12, 0xFFD54F, true);
				htf.text = opt.label;
				htf.x = htx;
				htf.y = Math.round((itemH - htf.height) / 2.0);
				item.addChild(htf);
				menu.addChild(item);
				continue;
			}

			item.buttonMode = true;
			var isSel:Bool = opt.selected;
			var baseBg:Int = isSel ? 0x2B394F : 0x181E2E;
			var hoverBg:Int = 0x324563;
			drawRowBg(item, effColW, itemH, baseBg, isSel);

			var tx:Float = 8.0;
			if (opt.heroName != "") {
				IconLoader.attachHeroIcon(ctx, opt.heroName, iconSize, item, tx, 1.5);
				tx += iconSize + 8.0;
			} else if (opt.weaponId > 0) {
				IconLoader.attachWeaponIcon(ctx, opt.weaponId, 100, opt.weaponLeg, iconSize, item, tx, 1.5);
				tx += iconSize + 8.0;
			} else if (hasIcons) {
				tx += 6.0;
			}

			var tf = new TextField();
			tf.selectable = false;
			tf.mouseEnabled = false;
			tf.autoSize = TextFieldAutoSize.LEFT;
			tf.defaultTextFormat = new TextFormat("_sans", hasIcons ? 12 : 11, isSel ? 0xFFD54F : opt.color, isSel || hasHeroIcons);
			tf.text = opt.label;
			tf.x = tx;
			tf.y = Math.round((itemH - tf.height) / 2.0);
			item.addChild(tf);

			var rowItem = item;
			var rowOpt = opt;
			rowItem.addEventListener(MouseEvent.MOUSE_OVER, function(_:MouseEvent) {
				drawRowBg(rowItem, effColW, itemH, hoverBg, isSel);
			});
			rowItem.addEventListener(MouseEvent.MOUSE_OUT, function(_:MouseEvent) {
				drawRowBg(rowItem, effColW, itemH, baseBg, isSel);
			});
			rowItem.addEventListener(MouseEvent.CLICK, function(_:MouseEvent) {
				close();
				if (rowOpt.onPick != null)
					rowOpt.onPick();
			});
			menu.addChild(rowItem);
		}

		if (totalPages > 1) {
			var py:Float = rowsPerCol * rowH + 12.0;
			var hint = new TextField();
			hint.selectable = false;
			hint.mouseEnabled = false;
			hint.autoSize = TextFieldAutoSize.LEFT;
			hint.defaultTextFormat = new TextFormat("_sans", 11, 0x90A4AE, false);
			hint.text = LocaleText.t("Page " + (curPage + 1) + " / " + totalPages + "  (scroll or click < >)",
				"Pagina " + (curPage + 1) + " / " + totalPages + "  (rueda del mouse o < >)");
			hint.x = 10;
			hint.y = py + 5;
			menu.addChild(hint);

			var prevBtn = makePagerBtn("<", curPage > 0, function() {
				if (curPage > 0)
					renderPage(ctx, key, x, y, colW, opts, curPage - 1);
			});
			prevBtn.x = totalW - 84;
			prevBtn.y = py + 1;
			menu.addChild(prevBtn);

			var nextBtn = makePagerBtn(">", curPage < totalPages - 1, function() {
				if (curPage < totalPages - 1)
					renderPage(ctx, key, x, y, colW, opts, curPage + 1);
			});
			nextBtn.x = totalW - 42;
			nextBtn.y = py + 1;
			menu.addChild(nextBtn);
		}
	}

	static function drawRowBg(item:Sprite, w:Float, h:Float, bg:Int, selected:Bool):Void {
		item.graphics.clear();
		if (selected)
			item.graphics.lineStyle(1, 0xFFD54F, 0.85);
		item.graphics.beginFill(bg, 1.0);
		item.graphics.drawRoundRect(0, 0, w, h, 5, 5);
		item.graphics.endFill();
	}

	static function makePagerBtn(lbl:String, enabled:Bool, onClick:Void->Void):Sprite {
		var b = new Sprite();
		b.buttonMode = enabled;
		b.mouseChildren = false;
		b.graphics.lineStyle(1, enabled ? 0xFFD54F : 0x37474F, 0.7);
		b.graphics.beginFill(enabled ? 0x243045 : 0x181C26, 1.0);
		b.graphics.drawRoundRect(0, 0, 34, 24, 4, 4);
		b.graphics.endFill();

		var tf = new TextField();
		tf.selectable = false;
		tf.mouseEnabled = false;
		tf.autoSize = TextFieldAutoSize.LEFT;
		tf.defaultTextFormat = new TextFormat("_sans", 12, enabled ? 0xFFFFFF : 0x546E7A, true);
		tf.text = lbl;
		tf.x = Math.round((34 - tf.width) / 2);
		tf.y = Math.round((24 - tf.height) / 2);
		b.addChild(tf);

		if (enabled)
			b.addEventListener(MouseEvent.CLICK, function(_:MouseEvent) onClick());
		return b;
	}
}
