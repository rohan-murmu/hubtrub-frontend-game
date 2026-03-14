# scene_registry.gd
# Registry for dynamic scene and avatar loading
extends Node

var WORLD_SCENES = {
	"forest": "res://scenes/worlds/world_forest.tscn",
	"desert": "res://scenes/worlds/world_desert.tscn"
}

var PLAYER_AVATARS = {
	"knight": "res://scenes/players/player_knight.tscn",
	"mage": "res://scenes/players/player_mage.tscn"
}
