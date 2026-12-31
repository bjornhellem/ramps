extends SceneTree
## Prints the notices that must travel with a finished build: Godot and the libraries inside it.
func _init() -> void:
	print("Ramps is built with Godot Engine (https://godotengine.org).\n\n" + Engine.get_license_text() + "\n\nLibraries inside the engine:\n")
	for c in Engine.get_copyright_info():
		print("- " + c.name)
		for p in c.parts: print("    Copyright %s. License: %s" % [", ".join(p.copyright), p.license])
	var all := Engine.get_license_info()
	for k in all: print("\n===== %s =====\n%s" % [k, all[k]])
	quit()
