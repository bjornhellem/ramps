extends SceneTree
## Puts pictures together on one sheet: godot --headless -s tests/sheet.gd -- out.jpg columns width a.jpg b.jpg ...
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var cols := int(a[1])
	var w := int(a[2])
	var h := w * 9 / 16
	var files := a.slice(3)
	var out := Image.create(w * cols, h * ceili(files.size() / float(cols)), false, Image.FORMAT_RGB8)
	for i in files.size():
		var img := Image.load_from_file(files[i])
		img.convert(Image.FORMAT_RGB8)
		img.resize(w, h, Image.INTERPOLATE_LANCZOS)
		out.blit_rect(img, Rect2i(0, 0, w, h), Vector2i(i % cols * w, i / cols * h))
	out.save_jpg(a[0], 0.86)
	quit()
