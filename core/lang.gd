class_name Lang
extends RefCounted
## Interface languages. The English text in the code is the key; i18n/<locale>.po holds each translation.
##
##   Lang.t("Settings"): translated text, or the English key when a translation is missing.
##   Lang.n("%d player", "%d players", count): plural form for count; the caller still formats it with %.
##   Lang.apply(setting): switch language; nodes receive NOTIFICATION_TRANSLATION_CHANGED and rebuild themselves.
##
## Only the active language is loaded. With all of them registered, Godot fills every gap in zh_TW from zh_CN
## because both are "zh". Automatic node translation is off (core/app.gd), so a player named "Settings" keeps
## that name and signs inside the maps stay as authored.

const DIR := "res://i18n/%s.po"
const SOURCE := "en"                    # Needs no file: its texts are the keys.
## Selectable languages in menu order; each is listed under its own name.
const LIST := {"zh_TW": "繁體中文", "zh_CN": "简体中文", "en": "English", "ja": "日本語"}

## The same Han character has regional shapes, so the preferred system font follows the language. The other regions
## stay behind it as fallbacks for player names; without them each missing glyph costs a slow system font search.
const FONTS := {
	"zh_TW": ["Noto Sans CJK TC", "Noto Sans TC", "Microsoft JhengHei UI", "PingFang TC"],
	"zh_CN": ["Noto Sans CJK SC", "Noto Sans SC", "Microsoft YaHei UI", "PingFang SC"],
	"ja": ["Noto Sans CJK JP", "Noto Sans JP", "Yu Gothic UI", "Meiryo UI", "Hiragino Sans"],
}
static var ui_font: SystemFont = preload("res://fonts/ui_font.tres")

static var current := SOURCE
static var _loaded: Translation


static func t(text: String) -> String:
	return TranslationServer.translate(text)


static func n(one: String, many: String, count: int) -> String:
	return TranslationServer.translate_plural(one, many, count)


## Switch to a LIST key; anything else, normally "", follows the system language.
static func apply(setting: String) -> void:
	var next := setting if LIST.has(setting) else match_locale(system_locale())
	if _loaded:
		TranslationServer.remove_translation(_loaded)
		_loaded = null
	if next != SOURCE:
		_loaded = load(DIR % next)
		if _loaded:
			TranslationServer.add_translation(_loaded)
		else:
			Log.error("app", "Translation failed to load: locale=%s" % next)
	current = next
	_apply_font()
	Log.info("app", "Language selected: setting=%s locale=%s" % [setting if setting != "" else "system", next])
	TranslationServer.set_locale(next)     # Last: this notifies the nodes.


## AHOQK_LANG replaces the system language so tests do not depend on the computer they run on.
static func system_locale() -> String:
	var forced := OS.get_environment("AHOQK_LANG")
	return forced if forced != "" else OS.get_locale()


## Closest supported language for a system locale such as zh_HK, zh_Hans_SG, ja_JP or fr_FR.
static func match_locale(locale: String) -> String:
	var parts := locale.replace("-", "_").split("_")
	match parts[0]:
		"zh":
			if "Hant" in parts:
				return "zh_TW"
			return "zh_CN" if "Hans" in parts or "CN" in parts or "SG" in parts else "zh_TW"
		"ja":
			return "ja"
	return SOURCE


static func _apply_font() -> void:
	var names := PackedStringArray()
	var first: String = current if FONTS.has(current) else "zh_TW"
	names.append_array(FONTS[first])
	names.append("sans-serif")
	var rest: Array[Font] = []
	for region: String in FONTS:
		if region != first:
			var font := SystemFont.new()
			font.font_names = PackedStringArray(FONTS[region])
			rest.append(font)
	ui_font.font_names = names
	ui_font.fallbacks = rest
