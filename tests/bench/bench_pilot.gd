extends Node
## Plays a local player for the benchmarks: a bot's brain decides, and its commands arrive as input of a controller.
## The player stays human in every other respect, so the frame holds what somebody sees in a fight: the own gun and
## its flash, HUD, hits, death and respawn.

const BotBrain := preload("res://bots/bot_brain.gd")
const PadInput := preload("res://core/pad_input.gd")

var player: CharacterBody3D
var shots := 0
var _brain := BotBrain.new()
var _last_fire := 0


func _init(p: CharacterBody3D, skill: int) -> void:
	name = "Pilot"
	player = p
	process_physics_priority = -1              # Before the player reads the controller.
	_brain.name = "PilotBrain"
	_brain.player = p
	_brain.skill = skill


func _ready() -> void:
	player.add_child(_brain)
	_brain.set_physics_process(false)          # Runs from here, right before its commands are passed on.
	if player.pad == null:
		player.pad = PadInput.new(PadInput.NONE)
	player.keyboard = false                    # Nobody at the desk can disturb the measurement.
	player.auto_bhop = true                    # As for bots: holding jump hops on landing.
	player.get_node("Weapons").require_capture = false


func _physics_process(delta: float) -> void:
	_brain._physics_process(delta)
	var cmd: Dictionary = player.bot_cmd
	var fire: bool = cmd.fire
	if player.dead:                            # A press of the trigger asks for the respawn.
		fire = Time.get_ticks_msec() / 200 % 2 == 0
	player.pad.fake = {"lx": cmd.side, "ly": -cmd.forward, "rt": 1.0 if fire else 0.0,
			JOY_BUTTON_A: cmd.jump, JOY_BUTTON_B: cmd.crouch}
	var fired: int = player.get_node("Weapons").last_fire
	if fired != _last_fire:
		_last_fire = fired
		shots += 1
