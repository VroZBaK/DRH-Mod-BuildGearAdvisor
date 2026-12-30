package mods.build_gear_advisor;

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
			case "ultimate_dps": "Ult DPS";
			case "ultimate_tank": "Ult Tank";
			case "leveling": t("Leveling", "Historia");
			default: profile;
		};
	}

	public static function rollLabel(tier:String):String {
		return switch (tier) {
			case "S+": "God Roll";
			case "S": "Meta";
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

	public static function legendaryName(constant:String):String {
		return switch (constant) {
			case "STAMINA": "Stamina";
			case "APTITUDE": "Aptitude";
			case "ACCELERATION": "Acceleration";
			case "BEAST_MASTER": "Beast Master";
			case "ANIMAL_FURY": "Animal Fury";
			case "ADMIRALS_WISDOM": "Admiral's Wisdom";
			case "BUSTER_GENERATOR": "Buster Gen";
			case "BRAIN_TRUST": "Brain Trust";
			case "MIDAS_TOUCH": "Midas Touch";
			case "BARRIER": "Barrier";
			case "COVER": "Cover";
			case "COMPREHENSION": "Comprehension";
			default: constant;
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
