extends Node
## Global signals. Systems announce things here instead of calling each other.

signal gold_changed(gold: int)
signal army_changed                      # reserves or deployed troops changed
signal upgrades_changed
signal settings_changed
signal selection_changed(units: Array)
signal tool_changed(tool: int)
signal unit_type_changed(id: String)
signal battle_started
signal battle_decided(winner: int)       # the last soldier fell; the result follows
signal battle_ended(result: Dictionary)
signal battle_reset
signal notice(text: String)              # short message for the player
