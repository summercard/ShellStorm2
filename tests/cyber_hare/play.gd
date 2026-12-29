extends Node
## Isolated interactive preview. F8 compares against the native appearance.
const Hare = preload("res://tests/cyber_hare/hare.gd")
const Cast = preload("res://tests/cyber_hare/cast.gd")
var enabled := true
var cast: Cast
var rabbit: Hare
var tested := 0
var handled := false
var level := OS.get_environment("PIXEL_LEVEL")

func _ready() -> void:
	set_process(false)
	var app := OS.get_environment("APPDATA").replace("\\","/").simplify_path()
	var user := OS.get_user_data_dir().replace("\\","/").simplify_path()
	if not app.contains("HareProof") or not user.begins_with(app+"/") or DisplayServer.get_name()=="headless":
		get_tree().quit(2)
		return
	if level.is_empty():
		level="01"
	if level not in ["00","01","02","03","99"]:
		get_tree().quit(2)
		return
	call_deferred("_start")

func _start() -> void:
	get_tree().current_scene=null
	GameEntryFlow.request_gameplay_entry(GameEntryFlow.REASON_MISSION_OPERATIONS_TELEPORT)
	if not GameDesignConfig.select_expedition_level("99" if level=="99" else "expedition_"+level):
		get_tree().quit(2)
		return
	if get_tree().change_scene_to_file("res://scenes/ExpeditionLoadingScreen.tscn")!=OK:
		get_tree().quit(2)
		return
	set_process(true)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F8:
		_toggle()
		get_viewport().set_input_as_handled()

func _toggle() -> void:
	enabled=not enabled
	if not enabled:
		if is_instance_valid(rabbit):
			rabbit.queue_free()
		if is_instance_valid(cast):
			cast.queue_free()

func _process(_delta: float) -> void:
	var tower := get_tree().current_scene as TowerDescent3D
	if not tower or tower._expedition_loading_active or not is_instance_valid(tower.player):
		return
	if enabled:
		if not is_instance_valid(cast):
			cast=Cast.new()
			cast.level_id = tower.get_expedition_run_id()
			add_child(cast)
		if not is_instance_valid(rabbit):
			rabbit=Hare.new()
			tower.player.add_child(rabbit)
	if OS.get_environment("HARE_MODE")=="playtest":
		tested+=1
		if tested==30 or tested==54:
			_toggle()
		elif tested==47:
			handled = tower.player.avatar.visible and not is_instance_valid(cast) and not is_instance_valid(rabbit)
		elif tested==100:
			var ok := handled and is_instance_valid(cast) and is_instance_valid(rabbit) and not tower.player.avatar.visible
			print("INK_PLAY ",level," restored=",handled," rebound=",ok)
			get_tree().quit(0 if ok else 4)
