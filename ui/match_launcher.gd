extends RefCounted
## Leaving the menu (menu.gd) for a game: practice scenes, a hosted room, a local bot or split-screen match, joining
## a server, and the dedicated server. Entering a game frees the menu, so a failed launch frees the game and
## reloads the menu with the error, which menu.gd shows in its status line (tree meta "menu_message").
## The menu builds the rules; this file only starts and reports.

const GAME_SCENE := preload("res://game.tscn")
const MENU_SCENE := "res://menu.tscn"

var _menu: Node
var _character := ""             # Local player's character, "" for the dedicated server.
var _context := ""               # Mode, map and port for the failure log.


func _init(menu: Node, character := "", context := "") -> void:
	_menu = menu
	_character = character
	_context = context


static func practice(menu: Node, scene: String) -> void:
	Log.info("menu", "Practice selected: scene=%s" % scene.get_file())
	menu.get_tree().change_scene_to_file(scene)


## Open a LAN room on port.
func host(port: int, player_name: String, rules: Dictionary) -> void:
	var game := _enter_game()
	Log.info("menu", "Host requested: port=%d rules=%s" % [port, rules])
	if game.host(port, true, player_name, rules) != OK:
		_return_with_error(game, Lang.t("Cannot open the room: port %d may be in use") % port)


## Bot and split-screen matches host locally and remain joinable over LAN; try the next port if one is taken.
func local_match(port: int, player_name: String, rules: Dictionary) -> void:
	var game := _enter_game()
	for p in range(port, port + 10):
		if game.host(p, true, player_name, rules) == OK:
			return
	_return_with_error(game, Lang.t("Cannot open the room: all ports are in use"))


func join(ip: String, port: int, player_name: String, rules := {}) -> void:
	var game := _enter_game()
	Log.info("menu", "Join requested: address=%s port=%d" % [ip, port])
	if game.join(ip, port, player_name, rules) != OK:
		_return_with_error(game, Lang.t("Cannot connect"))


## Headless server from the command line; quits with an error code when the port is taken.
func dedicated(port: int, rules: Dictionary) -> void:
	Log.info("menu", "Dedicated server requested: port=%d rules=%s" % [port, rules])
	var game := _enter_game()
	if game.host(port, false, "", rules) != OK:
		_menu.get_tree().quit(1)


func _enter_game() -> Node:
	var game := GAME_SCENE.instantiate()
	if _character != "":
		game.local_character = _character
	var tree := _menu.get_tree()
	tree.root.add_child(game)
	tree.current_scene = game
	_menu.queue_free()
	return game


func _return_with_error(game: Node, message: String) -> void:
	Log.warn("menu", "Game launch failed; returning to menu: %s" % _context)
	var tree := game.get_tree()
	if not game._join_target.is_empty():
		tree.set_meta("menu_join_retry", game._join_target.duplicate())
	tree.set_meta("menu_message", message)
	game.queue_free()
	tree.change_scene_to_file.call_deferred(MENU_SCENE)
