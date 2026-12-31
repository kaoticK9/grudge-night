extends SceneTree
## One time only: makes the key pair that signs updates.
func _init():
	var out := OS.get_cmdline_user_args()[0]
	if FileAccess.file_exists(out): print("A key already exists there. Not replacing it."); quit(1); return
	var k := Crypto.new().generate_rsa(3072)
	k.save(out); k.save("res://core/update_public.pem", true); print("made ", out); quit()
