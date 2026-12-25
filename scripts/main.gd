extends Node3D

const RaceControllerScript = preload("res://scripts/race_controller.gd")
const GameUIScript = preload("res://scripts/game_ui.gd")

func _ready() -> void:
	var race := RaceControllerScript.new()
	race.name = "RaceController"
	add_child(race)

	var ui := GameUIScript.new()
	ui.name = "GameUI"
	add_child(ui)
	ui.setup(race)
