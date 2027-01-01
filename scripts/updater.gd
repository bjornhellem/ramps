extends Node
## Finds the newest release, makes sure the maker of the game signed it, puts it in place of this one and starts it.
## SECURITY: every release has a list of its files, release.json, signed with a key that only the maker has. The public
## half is in data/update_keys.json. Nothing in a reply is believed before that signature is checked; the download address
## is built here from a strict version number; and there is no "go on anyway".
signal progress(text: String)
const REPO := "bjornhellem/ramps"
const GAME := "io.github.bjornhellem.ramps"
const MAX_SIZE := 1 << 30
const SIGNED := "-R=anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] and certificate leaf[subject.OU] = T2CZ3GSEG5"   # Developer ID
var latest := ""
var size := 0
var digest := ""
var notes := ""
var trial := ""        # a server on this very computer, for tests/update.sh; it must pass the same checks
var http: HTTPRequest = null
var busy := false
var stopped := false
var asked := false
var place := ""

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	var t: String = Cfg.args.get("rehearse-update", "")
	if RegEx.create_from_string("^http://127\\.0\\.0\\.1:\\d{1,5}\\z").search(t): trial = t
	if Cfg.args.has("updated"):
		var f := FileAccess.open("user://updated.txt", FileAccess.WRITE)
		if f: f.store_string("%s %s" % [Defs.VERSION, OS.get_executable_path()])
		if Cfg.args.has("headless-check"): get_tree().quit()
	get_tree().create_timer(4.0).timeout.connect(tidy)

## "v1.2.3" -> "1.2.3"; anything else -> "".
static func parse(tag: String) -> String:
	var r := RegEx.create_from_string("^v?(\\d{1,4}\\.\\d{1,4}\\.\\d{1,4})\\z").search(tag)
	return r.get_string(1) if r else ""

static func newer(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in 3:
		if int(x[i]) != int(y[i]): return int(x[i]) > int(y[i])
	return false

static func system() -> String:
	return {"macOS": "macos", "Windows": "windows-x64", "Linux": "linux-x64"}.get(OS.get_name(), "")

static func file_for(v: String) -> String:
	return "Ramps-%s-%s.%s" % [v, system(), "tar.gz" if system().begins_with("linux") else "zip"]

static func finished_build() -> bool:
	return OS.has_feature("template") and system() != "" and (OS.get_name() != "Linux" or OS.has_feature("x86_64") or OS.has_feature("dedicated_server"))

## What gets replaced: the program, or on a Mac the whole app.
static func installed() -> String:
	var exe := OS.get_executable_path()
	return exe.get_base_dir().get_base_dir().get_base_dir() if OS.get_name() == "macOS" else exe

## After an update: the previous version is no longer running, so it can go.
func tidy() -> void:
	if not finished_build() or OS.has_feature("dedicated_server"): return
	var old := installed() + ".old"
	if FileAccess.file_exists(old): DirAccess.remove_absolute(old)
	elif old.ends_with(".app.old") and DirAccess.dir_exists_absolute(old): wipe(old)

static func keys() -> Array:
	var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/update_keys.json"))
	return d.keys.filter(func(k): return k is String and k.begins_with("-----BEGIN PUBLIC KEY-----")) if d is Dictionary and d.get("keys") is Array else []

## Did one of our keys sign exactly these bytes?
static func signed(data: PackedByteArray, signature: PackedByteArray, with: Array) -> bool:
	if signature.is_empty() or data.is_empty(): return false
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(data)
	var sum := h.finish()
	for pem in with:
		var k := CryptoKey.new()
		if k.load_from_string(pem, true) == OK and Crypto.new().verify(HashingContext.HASH_SHA256, sum, signature, k): return true
	return false

## Reads a list whose signature is good. "" when there is something newer for this computer in it.
func read(data: PackedByteArray, tag: String) -> String:
	var d = JSON.parse_string(data.get_string_from_utf8())
	if not d is Dictionary or d.get("game") != GAME: return "That release is for another game, so it was not used."
	var v := parse(str(d.get("version", "")))
	if v == "" or v != tag: return "The release says it is another version than its name, so it was not used."
	if not newer(v, Defs.VERSION): return "You have the latest version."
	var files = d.get("files")
	if files is Array:
		for f in files:
			if not f is Dictionary or f.get("name") != file_for(v): continue
			var sum := str(f.get("sha256", ""))
			var n := int(f.get("size", 0)) if f.get("size") is float else 0
			if RegEx.create_from_string("^[0-9a-f]{64}\\z").search(sum) and n > 0 and n < MAX_SIZE:
				latest = v
				size = n
				digest = sum
				return ""
	return "Version %s is out, but not for this computer yet." % v

## [ok, body, code]. Large files go straight to disk.
func fetch(url: String, to := "") -> Array:
	http = HTTPRequest.new()
	http.timeout = 0.0 if to else 15.0
	http.use_threads = true
	http.download_file = to
	http.body_size_limit = size + 1 if to else 1 << 21
	add_child(http)
	var out := [false, PackedByteArray(), 0]
	if http.request(url, ["User-Agent: game-updater"]) == OK:
		var a: Array = await http.request_completed
		out = [a[0] == HTTPRequest.RESULT_SUCCESS and a[1] == 200, a[3], a[1]]
	http.queue_free()
	http = null
	return out

func address(v: String, file: String) -> String:
	return "%s/%s" % [trial if trial else "https://github.com/%s/releases/download/v%s" % [REPO, v], file]

func check() -> String:
	asked = true
	latest = ""
	notes = ""
	if keys().is_empty(): return "This version has no key to check updates with, so it cannot update itself."
	var r := await fetch(trial + "/latest.json" if trial else "https://api.github.com/repos/%s/releases/latest" % REPO)
	if not r[0]: return "Nothing has been released yet." if r[2] == 404 else "Could not reach GitHub. Are you online?"
	var d = JSON.parse_string(r[1].get_string_from_utf8())
	var v := parse(str(d.get("tag_name", ""))) if d is Dictionary else ""
	if v == "": return "GitHub gave an answer that makes no sense."
	if not newer(v, Defs.VERSION): return "You have the latest version."
	var list := await fetch(address(v, "release.json"))
	var sig := await fetch(address(v, "release.json.sig"))
	if not list[0] or not sig[0]: return "Version %s is not signed, so it was not used." % v
	if not signed(list[1], sig[1], keys()): return "Version %s was not signed by the maker of the game, so it was not used." % v
	var why := read(list[1], v)
	if why == "": notes = str(d.get("body", "")).left(700)
	return why

func cancel() -> void:
	stopped = true
	if http: http.cancel_request(); http.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED, 0, PackedStringArray(), PackedByteArray())

func _process(_dt: float) -> void:
	if http and http.download_file != "" and size > 0: progress.emit("Downloading %s: %d%%" % [latest, http.get_downloaded_bytes() * 100 / size])

## Arguments go directly to the program, not through a shell.
func run(program: String, args: Array) -> bool:
	var pid := OS.create_process(program, args)
	if pid <= 0: return false
	while OS.is_process_running(pid): await get_tree().create_timer(0.1).timeout
	return OS.get_process_exit_code(pid) == 0

## "" when the new version is in place and only a restart is left, otherwise what went wrong.
func install() -> String:
	if busy or latest == "": return "Nothing to install."
	if not finished_build(): return "This is the source version. Get the new one with git pull."
	busy = true
	stopped = false
	var here := installed()
	var why := ""
	var stage := here.get_base_dir().path_join(".ramps-update-%d" % OS.get_process_id())
	if "/AppTranslocation/" in here: why = "macOS runs new downloads from a locked place.\nMove Ramps to Applications, open it from there and try again."
	elif DirAccess.make_dir_absolute(stage) != OK: why = "No permission to change files in\n" + here.get_base_dir()
	else:
		why = await unpack(here, stage)
		wipe(stage)
	busy = false
	return why

func unpack(here: String, stage: String) -> String:
	var name_ := file_for(latest)
	var pack := stage.path_join(name_)
	var r := await fetch(address(latest, name_), pack)
	if stopped: return "Stopped. Your game is as it was."
	if not r[0]: return "The download failed. Try again."
	progress.emit("Checking the download")
	await get_tree().process_frame
	var f := FileAccess.open(pack, FileAccess.READ)
	var long := f.get_length() if f else -1
	if f: f.close()          # before anything is given up: Windows does not delete an open file
	if long != size: return "The download is incomplete. Try again."
	if FileAccess.get_sha256(pack) != digest: return "The download does not match the signed list, so it was not installed."
	progress.emit("Installing")
	await get_tree().process_frame
	var folder := "Ramps-%s-%s" % [latest, system()]
	var fresh := ""
	match OS.get_name():
		"macOS":
			fresh = stage.path_join(folder).path_join("Ramps.app")
			if not await run("/usr/bin/ditto", ["-x", "-k", pack, stage]): return "Could not unpack the new version."
			if not await run("/usr/bin/codesign", ["--verify", "--deep", "--strict", fresh]): return "The new version is damaged, so it was not installed."
			# A signed game only makes way for one signed by the same developer. Home-made builds are not signed.
			if await run("/usr/bin/codesign", ["--verify", SIGNED, here]) and not await run("/usr/bin/codesign", ["--verify", "--deep", "--strict", SIGNED, fresh]):
				return "The new version is not signed by the maker of the game, so it was not installed."
		"Linux":
			fresh = stage.path_join(folder).path_join("Ramps")
			if not await run("/usr/bin/env", ["tar", "-xzf", pack, "-C", stage, folder + "/Ramps"]): return "Could not unpack the new version."
		"Windows":
			var z := ZIPReader.new()
			if z.open(pack) != OK: return "Could not unpack the new version."
			var data := z.read_file(folder + "/Ramps.exe")
			z.close()
			fresh = stage.path_join("Ramps.exe")
			var w := FileAccess.open(fresh, FileAccess.WRITE)
			var whole: bool = w != null and not data.is_empty() and w.store_buffer(data)
			if w: w.close()
			if not whole: return "Could not unpack the new version."
	if not FileAccess.file_exists(fresh) and not DirAccess.dir_exists_absolute(fresh): return "The new version is incomplete."
	# A running program may be renamed, also on Windows, but not overwritten.
	var old := here + ".old"
	tidy()
	if DirAccess.rename_absolute(here, old) != OK: return "No permission to replace the game."
	if DirAccess.rename_absolute(fresh, here) != OK:
		DirAccess.rename_absolute(old, here)
		return "Could not put the new version in place. The old one is still here."
	place = here
	return ""

## Only folders and files made by an update. Links are removed, never followed.
static func wipe(dir: String) -> void:
	if not (dir.get_file().begins_with(".ramps-update-") or dir.get_file().ends_with(".app.old")): return
	clear(dir)

static func clear(dir: String) -> void:
	var d := DirAccess.open(dir)
	if d == null: return
	d.include_hidden = true
	for n in d.get_files(): d.remove(n)
	for n in d.get_directories():
		if d.is_link(n): d.remove(n)
		else: clear(dir.path_join(n))
	DirAccess.remove_absolute(dir)

func restart(args := PackedStringArray()) -> void:
	# Not set_restart_on_exit: a running program that was renamed would start its old self again.
	if OS.get_name() == "macOS":
		var how := ["-n"]
		if args: how.append_array(["--env", "HOME=" + OS.get_environment("HOME")])   # the rehearsal has its own home
		OS.create_process("/usr/bin/open", how + [place, "--args"] + Array(args))
	else: OS.create_process(place, args)
	get_tree().quit()

## tests/update.sh: the whole thing without a menu, from a server on this computer.
func rehearse() -> void:
	progress.connect(func(t): if not t.begins_with("Down"): print("[update] " + t))
	var why := await check()
	if why == "": why = await install()
	print("[update] " + ("installed " + latest if why == "" else "FAILED: " + why))
	if why: get_tree().quit(1)
	else: restart(["--headless", "--updated", "--headless-check"])
