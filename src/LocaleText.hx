package mods.weapon_evaluator;

class LocaleText {
	public static var spanish:Bool = true;
	public static var toggleKeyLabel:String = "F6";
	public static var langKeyLabel:String = "F7";
	public static var profileKeyLabel:String = "F9";

	public static inline function t(en:String, es:String):String {
		return spanish ? es : en;
	}

	public static function profileName(profile:String):String {
		return switch (profile) {
			case "ultimate_dps": t("Ult DPS", "Ult DPS");
			case "ultimate_tank": t("Ult Tank", "Ult Tank");
			case "leveling": t("Leveling", "Historia");
			default: profile;
		};
	}

	public static function rollLabel(tier:String):String {
		return switch (tier) {
			case "S+": t("God Roll", "God Roll");
			case "S": t("Meta", "Meta");
			case "A": t("Great", "Muy buena");
			case "B": t("Good", "Buena");
			case "C": t("Average", "Situacional");
			case "D": t("Trash", "Descartable");
			default: t("Unrated", "Sin datos");
		};
	}

	public static function modName(type:String):String {
		return switch (type) {
			case "ATKSPD": t("Atk Spd", "Vel. Ataque");
			case "DAMAGE": t("Damage", "Da\u00f1o");
			case "CRIT_CHANCE": t("Crit %", "Prob. Crit");
			case "CRIT_DAMAGE": t("Crit Dmg", "Da\u00f1o Crit");
			case "MANA_COST": t("Mana Cost", "Costo Mana");
			case "COOLDOWN_REDUC": t("Cooldown", "Cooldown");
			case "PIERCE": t("Pierce", "Perforar");
			case "POISON": t("Poison", "Veneno");
			case "BURNING": t("Burning", "Quemadura");
			case "STUN": t("Stun", "Aturdir");
			case "KNOCKBACK": t("Knockback", "Empuje");
			case "CRIPPLE": t("Cripple", "Mutilar");
			case "CHILLING": t("Chilling", "Escarcha");
			case "SLOW": t("Slow", "Ralentizar");
			case "ROOT": t("Root", "Inmovilizar");
			case "SHOCKING": t("Shock", "Electro");
			case "CHAIN": t("Chain", "Cadena");
			case "PULL": t("Pull", "Atraer");
			case "INCREASE_COLLISION": t("Area+", "Area+");
			case "DEATH_FOOD": t("Death Food", "Comida");
			case "SPAWN_FOOD_ON_HIT": t("Food Hit", "Comida Hit");
			case "BUFF_GRANT_DURATION_MULTIPLIER": t("Buff Dur", "Dur. Buff");
			case "CHARGE_DAMAGE": t("Charge Dmg", "Da\u00f1o Carga");
			case "CHARGE_REDUC": t("Charge Spd", "Vel. Carga");
			case "SCALING": t("Scaling", "Escalado");
			case "ANY": t("Any", "Cualquiera");
			default: type;
		};
	}

	public static function verdictLabel(verdict:String):String {
		return switch (verdict) {
			case "UPGRADE": t("UPGRADE", "MEJORA");
			case "SIDEGRADE": t("SIDEGRADE", "ALTERNATIVA");
			case "DOWNGRADE": t("DOWNGRADE", "PEOR");
			case "EQUAL": t("EQUAL", "IGUAL");
			case "EQUIPPED": t("EQUIPPED", "EQUIPADA");
			default: verdict;
		};
	}
}
