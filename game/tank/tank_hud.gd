extends Control
const DrawUI = preload("res://game/ui/shared_hud_draw.gd")
const Layout = preload("res://game/ui/control_layout.gd")
var world: Node
var layout := Layout.new()
var stick := Vector2.ZERO
var move_id := -1
var look_id := -1
var fire_id := -1
var mouse_look := false
var mouse_fire := false
var status_text := ""
var control_layout: RefCounted:
	get: return layout
var editing_controls := false

func _ready() -> void:
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	layout.load_saved()

func _process(_delta: float) -> void:
	var keys := Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	world.input_move=(keys+stick).limit_length() if not world.paused_local else Vector2.ZERO
	world.input_fire=(fire_id!=-1 or mouse_fire or Input.is_physical_key_pressed(KEY_SPACE)) and not world.paused_local
	queue_redraw()

func control_rect(key: String) -> Rect2:
	return layout.rect(key,get_viewport_rect().size)
func control_scale(key: String) -> float:
	return float(layout.values.get(key,{}).get("scale",1.0))
func reset_controls() -> void:
	stick=Vector2.ZERO
	move_id=-1
	look_id=-1
	fire_id=-1
	mouse_fire=false
	mouse_look=false
	world.input_move=Vector2.ZERO
	world.input_fire=false
func toggle_pause() -> void:
	if is_instance_valid(world.pause_menu): world.pause_menu.navigate_back()
func _notification(what: int) -> void:
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(world): reset_controls()

func move_stick(at: Vector2) -> void:
	var rect := layout.rect("move",get_viewport_rect().size)
	var raw := ((at-rect.get_center())/(rect.size.x*.5)).limit_length()
	var magnitude := raw.length()
	stick=Vector2.ZERO if magnitude<=.08 else raw.normalized()*((magnitude-.08)/.92)

func look(delta: Vector2) -> void:
	world.view_yaw=wrapf(world.view_yaw-delta.x*.005,-PI,PI)
	world.view_pitch=clampf(world.view_pitch+delta.y*.004,-.2,.85)

func _input(event: InputEvent) -> void:
	if not is_instance_valid(world) or world.round_phase=="results": return
	if world.paused_local: return
	var screen := get_viewport_rect().size
	if event is InputEventScreenTouch:
		if event.pressed:
			if Rect2(screen-Vector2(60,screen.y),Vector2(60,54)).has_point(event.position): toggle_pause()
			elif layout.rect("fire",screen).has_point(event.position): fire_id=event.index
			elif layout.rect("move",screen).has_point(event.position) and move_id==-1: move_id=event.index; move_stick(event.position)
			elif look_id==-1: look_id=event.index
		else:
			if event.index==move_id: move_id=-1; stick=Vector2.ZERO
			if event.index==look_id: look_id=-1
			if event.index==fire_id: fire_id=-1
	elif event is InputEventScreenDrag:
		if event.index==move_id: move_stick(event.position)
		elif event.index==look_id or event.index==fire_id: look(event.relative)
	elif event is InputEventMouseButton:
		if event.button_index==MOUSE_BUTTON_RIGHT: mouse_look=event.pressed
		elif event.button_index==MOUSE_BUTTON_LEFT:
			mouse_fire=event.pressed and layout.rect("fire",screen).has_point(event.position)
			if event.pressed and event.position.x>screen.x-60 and event.position.y<54: toggle_pause()
	elif event is InputEventMouseMotion and mouse_look: look(event.relative)

func _draw() -> void:
	if not is_instance_valid(world): return
	var screen := get_viewport_rect().size
	var font := ThemeDB.fallback_font
	var center := screen*.5
	if world.round_phase=="results":
		draw_string(font,Vector2(0,center.y),"MATCH ENDED",HORIZONTAL_ALIGNMENT_CENTER,screen.x,28)
		draw_rect(Rect2(Vector2.ZERO,screen),Color(0,0,0,clampf((world.ending-2)/.8,0,1)))
		return
	draw_rect(Rect2(center.x-115,7,230,60),Color("#101b24cc"))
	draw_string(font,Vector2(center.x-110,31),"BLUE %d  –  %d RED" % world.scores,HORIZONTAL_ALIGNMENT_CENTER,220,21)
	var left := ceili(world.round_left)
	draw_string(font,Vector2(center.x-100,55),"Ready %d" % left if world.round_phase=="warmup" else "%02d:%02d" % [left/60,left%60],HORIZONTAL_ALIGNMENT_CENTER,200,17)
	draw_string(font,Vector2(screen.x-60,34),"Ⅱ",HORIZONTAL_ALIGNMENT_CENTER,60,25)
	draw_string(font,Vector2(12,screen.y-12),status_text,HORIZONTAL_ALIGNMENT_LEFT,screen.x*.45,13)
	var m := layout.rect("move",screen)
	var f := layout.rect("fire",screen)
	DrawUI.joystick(self,m.get_center(),m.size.x*.5,stick*m.size.x*.35)
	var base := layout.base_rect("fire",screen)
	var factor := f.size.x/base.size.x
	draw_set_transform(f.position-base.position*factor,0,Vector2.ONE*factor)
	DrawUI.trigger(self,base.get_center(),base.size.x*.5,Color.WHITE)
	draw_set_transform(Vector2.ZERO)
	if editing_controls: return
	draw_circle(center,3,Color.WHITE)
	for dir in [Vector2.UP,Vector2.DOWN,Vector2.LEFT,Vector2.RIGHT]: draw_line(center+dir*10,center+dir*21,Color.WHITE,2,true)
	if is_instance_valid(world.local):
		draw_arc(world.aim_cursor,8,0,TAU,24,Color("#ffd093"),2,true)
	if is_instance_valid(world.local):
		var unit: Node=world.local
		var row:=0
		for actor in world.actors.values():
			if actor.id<0 or actor.team!=world.local_team: continue
			var top:=Vector2(14,19+row*39)
			var ink:=Color("#68bcff") if actor.team==0 else Color("#ff777c")
			draw_circle(top+Vector2(12,12),12,ink)
			draw_string(font,top+Vector2(0,17),actor.number,HORIZONTAL_ALIGNMENT_CENTER,24,14,Color("#101a21"))
			draw_string(font,top+Vector2(31,14),actor.nickname,HORIZONTAL_ALIGNMENT_LEFT,142,14)
			draw_rect(Rect2(top+Vector2(31,19),Vector2(105,6)),Color("#17232b"))
			draw_rect(Rect2(top+Vector2(31,19),Vector2(105*actor.hp/100.0,6)),ink)
			row+=1
		draw_rect(Rect2(center.x-95,screen.y-48,190,35),Color("#101b24cc"))
		var label: String="READY" if unit.cooldown<=0 else "RELOADING  %.1f" % unit.cooldown
		draw_string(font,Vector2(center.x-95,screen.y-25),label,HORIZONTAL_ALIGNMENT_CENTER,190,17)
		if unit.hp<=0: draw_string(font,Vector2(0,center.y-45),"Respawning…",HORIZONTAL_ALIGNMENT_CENTER,screen.x,24)
