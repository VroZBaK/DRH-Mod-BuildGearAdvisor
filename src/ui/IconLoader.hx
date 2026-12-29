package mods.weapon_evaluator.ui;

import mods.api.Context;
import openfl.display.MovieClip;
import openfl.display.Sprite;

/** Loads official modifier icons through API 1.8 `context.art` with zero per-frame work. */
class IconLoader {
	public static inline final MODIFIER_SWF = "Resources/Art2D/Icons/Modifier/db_icons_modifier.swf";

	static var missing:Map<String, Bool> = new Map();

	public static function attachModifierIcon(ctx:Context, symbol:String, size:Float, target:Sprite, x:Float, y:Float):Void {
		if (ctx == null || symbol == null || symbol == "" || target == null || missing.exists(symbol))
			return;
		var holder = new Sprite();
		holder.mouseEnabled = false;
		holder.mouseChildren = false;
		holder.x = x;
		holder.y = y;
		target.addChild(holder);

		ctx.art(MODIFIER_SWF, symbol, function(clip:Null<MovieClip>) {
			if (clip == null) {
				missing.set(symbol, true);
				return;
			}
			// Guard in case the panel was already cleared/re-rendered before async art returned
			if (holder.parent == null)
				return;
			clip.stop();
			var b = clip.getBounds(clip);
			var maxDim = Math.max(b.width, b.height);
			var scale = maxDim > 0 ? (size / maxDim) : 1.0;
			clip.scaleX = scale;
			clip.scaleY = scale;
			clip.x = -b.x * scale;
			clip.y = -b.y * scale;
			holder.addChild(clip);
		});
	}
}
