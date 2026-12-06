extends Node3D
## Separate game rules; infantry actors and weapons remain untouched.
const Flow = preload("res://game/ui/game_flow.gd")
const Terrain = preload("res://game/tank/terrain.gd")
const Tank = preload("res://game/tank/tank_actor.gd")
const Landscape = preload("res://game/tank/assets/dust_basin.scn")
const Discovery = preload("res://game/match/lan_discovery.gd")
const HUD = preload("res://game/tank/tank_hud.gd")
const Burst = preload("res://game/tank/tank_effect.gd")
const Settings = preload("res://game/debug/render_settings.gd")
const FIRE_SOUND = preload("res://game/tank/audio/fire.ogg")
const IMPACT_SOUND = preload("res://game/tank/audio/impact.ogg")
const MAP_ID := "dust_basin"
const STEP := .05
const RELOAD := 2.5
const MAX_HP := 100
const MAX_BOTS := 6
const HULL_HALF := Vector2(1.95,3.02)
var mode := "offline"
var round_phase := "warmup"
var round_left := 10.0
var duration := 300
var scores := [0,0]
var standings := []
var actors := {}
var counts := [3,3]
var profiles := {}
var next_number := 2
var local_id := 1
var local_team := 0
var nickname := "Player"
var discovery := Discovery.new()
var handshake: Node
var local: Node
var landscape: Node3D
var camera := Camera3D.new()
var hud: Control
var nav := AStarGrid2D.new()
var obstacles: Array[Rect2] = []
var obstacle_cells := {}
const OBSTACLE_CELL := 12.0
var shells: Array = []
var input_move := Vector2.ZERO
var input_fire := false
var view_yaw := -PI/2
var view_pitch := .35
var aim_world_yaw := -PI/2
var aim_world_pitch := 0.0
var aim_cursor := Vector2.ZERO
var tick := 0.0
var serial := 0
var last_serial := -1
var ready_client := false
var redirecting := false
var address := ""
var port := Flow.DEFAULT_PORT
var wait_left := 15.0
var paused_local := false
var ending := 0.0
var leaving := false
var host_closed := false
var atmosphere: Node
var debug_menu: Node
var pause_menu: Node
var light_tick := 0.0
var reduced_flash := false
var death_tint: ColorRect
var death_mix := 0.0

func _ready() -> void:
	name = "MatchWorld"
	get_tree().quit_on_go_back = false
	var launch := Flow.consume()
	Flow.stop_menu_music(get_tree())
	nickname = Flow.player_name()
	if nickname.is_empty(): nickname = "Player"
	local_team = 1 if int(launch.get("team",0))==1 else 0
	duration = clampi(int(launch.get("duration",300)),120,600)
	landscape = Landscape.instantiate()
	add_child(landscape)
	for shape in landscape.get_node("Obstacles").get_children():
		if not shape is CollisionShape3D: continue
		var box: BoxShape3D = shape.shape
		if box.size.x > 70 and box.size.z > 5: continue # bridge deck
		obstacles.append(Rect2(Vector2(shape.position.x,shape.position.z)-Vector2(box.size.x,box.size.z)*.5,Vector2(box.size.x,box.size.z)))
	index_obstacles()
	build_navigation()
	atmosphere = preload("res://game/tank/dust_atmosphere.gd").new()
	atmosphere.landscape = landscape
	add_child(atmosphere)
	camera.fov = 70
	camera.far = 600
	camera.near = .15
	add_child(camera)
	camera.current = true
	add_child(discovery)
	handshake = preload("res://game/match/map_handshake.gd").new()
	handshake.name = "MapHandshake"
	handshake.map_id = MAP_ID
	handshake.session = self
	add_child(handshake)
	multiplayer.connected_to_server.connect(connected)
	multiplayer.connection_failed.connect(connection_lost)
	multiplayer.server_disconnected.connect(connection_lost)
	multiplayer.peer_disconnected.connect(peer_left)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = HUD.new()
	hud.world = self
	layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_tint = ColorRect.new()
	death_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	death_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tint := ShaderMaterial.new()
	tint.shader = preload("res://game/ui/death_tint.gdshader")
	death_tint.material = tint
	layer.add_child(death_tint)
	layer.move_child(death_tint,0)
	death_tint.hide()
	address = launch.get("address","")
	port = int(launch.get("port",Flow.DEFAULT_PORT))
	match launch.get("mode","offline"):
		"join":
			mode = "client"
			var peer := ENetMultiplayerPeer.new()
			if peer.create_client(address,port)!=OK:
				exit_menu.call_deferred("Could not connect")
				return
			multiplayer.multiplayer_peer = peer
			hud.status_text = "Connecting…"
		_:
			local = add_tank(1,local_team,nickname,"1",0)
			view_yaw = local.rotation.y
			aim_world_yaw=view_yaw
			set_counts(3,3)
			if launch.get("mode")=="host":
				var peer := ENetMultiplayerPeer.new()
				if peer.create_server(port,7)!=OK:
					exit_menu.call_deferred("Could not host tank match")
					return
				mode = "host"
				multiplayer.multiplayer_peer = peer
				discovery.start_host(port,MAP_ID)
				var ips := PackedStringArray()
				for ip in IP.get_local_addresses():
					if "." in ip and not ip.begins_with("127."): ips.append(ip)
				hud.status_text = "UDP %d · %s" % [port,", ".join(ips)]

	debug_menu = preload("res://game/debug/debug_menu.gd").new()
	debug_menu.name = "DebugMenu"
	debug_menu.district = self
	add_child(debug_menu)
	pause_menu = preload("res://game/ui/pause_menu.gd").new()
	pause_menu.name = "PauseMenu"
	pause_menu.district = self
	pause_menu.debug = debug_menu
	add_child(pause_menu)
	debug_menu.navigation = pause_menu
	debug_menu.closed.connect(pause_menu.settings_closed)

func apply_tank_graphics(values: Dictionary) -> void:
	reduced_flash = values.reduced_flash
	atmosphere.apply(values)

func set_menu_input(open: bool) -> void:
	paused_local = open
	hud.reset_controls()
	Input.emulate_mouse_from_touch = open
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _process(delta: float) -> void:
	if not is_instance_valid(local): return
	light_tick += delta
	if light_tick >= .35:
		light_tick = 0.0
		atmosphere.update_lights(local.position)
		for unit in actors.values(): unit.apply_visual_quality(landscape.lod_factor,unit.position.distance_to(local.position))
	death_mix = move_toward(death_mix,1.0 if local.hp<=0 else 0.0,delta*2.5)
	death_tint.visible = death_mix>0.001
	death_tint.material.set_shader_parameter("strength",death_mix)

func standable(p: Vector2, margin := 2.0) -> bool:
	if absf(p.x)>117 or absf(p.y)>117: return false
	# Test hull footprint, including the lakeshore, rather than only its center.
	for o in [Vector2.ZERO,Vector2(margin,0),Vector2(-margin,0),Vector2(0,margin),Vector2(0,-margin)]:
		if Terrain.wet(p.x+o.x,p.y+o.y): return false
	for box in obstacles:
		if box.grow(margin).has_point(p): return false
	return true

func index_obstacles() -> void:
	obstacle_cells.clear()
	for box in obstacles:
		# The maximum projected half extent of the hull is below 4m;
		# expand the broadphase only, then run the unchanged exact SAT check.
		var broad := box.grow(4.0)
		var first := Vector2i((broad.position/OBSTACLE_CELL).floor())
		var last := Vector2i((broad.end/OBSTACLE_CELL).floor())
		for x in range(first.x,last.x+1):
			for z in range(first.y,last.y+1):
				var cell := Vector2i(x,z)
				if not obstacle_cells.has(cell): obstacle_cells[cell]=[]
				obstacle_cells[cell].append(box)

func can_occupy(p: Vector2,yaw: float) -> bool:
	var c := cos(yaw)
	var s := sin(yaw)
	for sample in [Vector2.ZERO,Vector2(-1.65,-2.5),Vector2(1.65,-2.5),Vector2(-1.65,2.5),Vector2(1.65,2.5),Vector2(0,-3),Vector2(0,3),Vector2(-1.9,0),Vector2(1.9,0)]:
		var at: Vector2 = p+sample.rotated(-yaw)
		if absf(at.x)>119 or absf(at.y)>119 or Terrain.wet(at.x,at.y): return false
	var ac := absf(c)
	var ast := absf(s)
	var cell := Vector2i((p/OBSTACLE_CELL).floor())
	for candidate in obstacle_cells.get(cell,[]):
		var box: Rect2 = candidate
		var d := box.get_center()-p
		var bw := box.size.x*.5+.12
		var bd := box.size.y*.5+.12
		if absf(d.x)>bw+2.02*ac+3.12*ast or absf(d.y)>bd+2.02*ast+3.12*ac: continue
		if absf(d.x*c-d.y*s)>2.02+bw*ac+bd*ast or absf(d.x*s+d.y*c)>3.12+bw*ast+bd*ac: continue
		return false
	return true

func build_navigation() -> void:
	nav.region = Rect2i(-29,-29,59,59)
	nav.cell_size = Vector2(4,4)
	nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	nav.update()
	for x in range(-29,30):
		for z in range(-29,30):
			if not standable(Vector2(x,z)*4,2.8): nav.set_point_solid(Vector2i(x,z))

func nearest_cell(p: Vector3) -> Vector2i:
	var c := Vector2i(roundi(p.x/4),roundi(p.z/4)).clamp(Vector2i(-29,-29),Vector2i(29,29))
	if not nav.is_point_solid(c): return c
	for d in range(1,6):
		for x in range(-d,d+1):
			for z in range(-d,d+1):
				var n := c+Vector2i(x,z)
				if nav.region.has_point(n) and not nav.is_point_solid(n): return n
	return c

# Separating-axis test for two oriented hull rectangles (XZ plane).
func hull_overlap(p: Vector2,yaw: float,q: Vector2,other_yaw: float) -> bool:
	var d := q-p
	if d.length_squared()>53.0: return false
	var u := Vector2.RIGHT.rotated(-yaw)
	var v := Vector2.DOWN.rotated(-yaw)
	var a := Vector2.RIGHT.rotated(-other_yaw)
	var b := Vector2.DOWN.rotated(-other_yaw)
	for axis in [u,v,a,b]:
		var r := HULL_HALF.x*absf(axis.dot(u))+HULL_HALF.y*absf(axis.dot(v))
		var t := HULL_HALF.x*absf(axis.dot(a))+HULL_HALF.y*absf(axis.dot(b))
		if absf(d.dot(axis))>=r+t: return false
	return true

func clear_hulls(p: Vector2,yaw: float,ignore: Node = null) -> bool:
	for other in actors.values():
		if other==ignore or other.hp<=0: continue
		if hull_overlap(p,yaw,Vector2(other.position.x,other.position.z),other.rotation.y): return false
	return true

func pose_clear(p: Vector2,yaw: float,ignore: Node = null) -> bool:
	return can_occupy(p,yaw) and clear_hulls(p,yaw,ignore)

func spawn_pos(team: int,slot: int,ignore: Node = null) -> Vector3:
	var x := -86.0 if team==0 else 106.0
	var z := 12.0 + ceili(slot/2.0)*9.0*(1 if slot%2==1 else -1)
	var cell := nearest_cell(Vector3(x,0,z))
	var yaw := -PI/2 if team==0 else PI/2
	# Search wider if the usual spawn area is occupied.
	for radius in [4,12,29,58]:
		var best := Vector2i.ZERO
		var distance := INF
		for dx in range(-radius,radius+1):
			for dz in range(-radius,radius+1):
				var candidate := cell+Vector2i(dx,dz)
				if not nav.region.has_point(candidate) or nav.is_point_solid(candidate): continue
				if Vector2(dx,dz).length_squared()>=distance: continue
				if not pose_clear(Vector2(candidate)*4,yaw,ignore): continue
				best=candidate
				distance=Vector2(dx,dz).length_squared()
		if distance<INF:
			x=best.x*4
			z=best.y*4
			return Vector3(x,Terrain.deck(x,z)+.06,z)
	return Vector3.INF

# Keep the original six bot IDs stable; extra slots use a distinct range.
func bot_id(team: int,slot: int) -> int:
	return -1-team*3-slot if slot<3 else -7-team*(MAX_BOTS-3)-(slot-3)

func set_counts(blue: int,red: int) -> void:
	if mode=="client" or round_phase=="results": return
	var requested := [clampi(blue,0,MAX_BOTS),clampi(red,0,MAX_BOTS)]
	for team in range(2):
		for i in range(MAX_BOTS-1,-1,-1):
			var id := bot_id(team,i)
			if i>=requested[team] and actors.has(id):
				var unit: Node = actors[id]
				actors.erase(id)
				profiles.erase(id)
				unit.collision_layer=0
				# A newly added bot must not inherit a removed bot's in-flight shot.
				for shell in shells:
					if shell.source==id: shell.source=0
				unit.queue_free()
		for i in range(requested[team]):
			var id := bot_id(team,i)
			if not actors.has(id):
				var label := "B%d" % -id
				add_tank(id,team,"NPC %d" % -id,label,i+1)
	refresh_counts()

func refresh_counts() -> void:
	counts=[0,0]
	for unit in actors.values():
		if unit.id<0: counts[unit.team]+=1

func add_tank(id: int,team: int,player_name: String,number: String,slot: int) -> Node:
	var unit := Tank.new()
	unit.name = "Tank_%s" % str(id).replace("-","bot")
	unit.id = id
	unit.team = team
	unit.nickname = Flow.clean_name(player_name)
	unit.number = number
	add_child(unit)
	var at := spawn_pos(team,slot) if mode!="client" else Vector3.ZERO
	if at.is_finite(): unit.reset_at(at,-PI/2 if team==0 else PI/2)
	else:
		unit.hp=0
		unit.visible=false
		unit.collision_layer=0
		unit.respawn=1.0
	unit.target_pos = unit.position
	unit.target_yaw = unit.rotation.y
	unit.set_meta("slot",slot)
	actors[id]=unit
	profiles[id]=[unit.nickname,team,number,Vector3i.ZERO]
	return unit

func connected() -> void:
	handshake.request_map.rpc_id(1)

func negotiated_map(host_map: String) -> void:
	if host_map!=MAP_ID:
		redirecting = true
		Flow.launch.call_deferred(get_tree(),"join",host_map,address,port,duration,local_team)
	else:
		enter.rpc_id(1,nickname,local_team)

@rpc("any_peer","call_remote","reliable")
func enter(player_name: String,team: int) -> void:
	if mode!="host": return
	var id := multiplayer.get_remote_sender_id()
	if id<=1 or actors.has(id): return
	if round_phase=="results":
		accepted.rpc_id(id,clampi(team,0,1))
		receive_results.rpc_id(id,scores,standings)
		return
	team = clampi(team,0,1)
	add_tank(id,team,player_name if not Flow.clean_name(player_name).is_empty() else "Player",str(next_number),next_number+2)
	next_number+=1
	accepted.rpc_id(id,team)

@rpc("authority","call_remote","reliable")
func accepted(team: int) -> void:
	if mode!="client": return
	local_id=multiplayer.get_unique_id()
	local_team=team
	view_yaw=-PI/2 if team==0 else PI/2
	aim_world_yaw=view_yaw
	ready_client=true
	hud.status_text=""

func peer_left(id: int) -> void:
	if mode=="host" and actors.has(id):
		var unit: Node = actors[id]
		profiles[id][3]=unit.stats
		actors.erase(id)
		unit.queue_free()

func connection_lost() -> void:
	if mode!="client" or redirecting: return
	if round_phase=="results": host_closed=true
	else: exit_menu.call_deferred("Connection closed")

@rpc("any_peer","call_remote","unreliable_ordered",1)
func command(movement: Vector2,yaw: float,pitch: float,pressed: bool) -> void:
	if mode!="host" or round_phase=="results": return
	var id := multiplayer.get_remote_sender_id()
	if not actors.has(id) or not movement.is_finite() or not is_finite(yaw) or not is_finite(pitch): return
	var unit: Node = actors[id]
	unit.move=movement.limit_length()
	unit.aim_yaw=wrapf(yaw,-PI,PI)
	unit.aim_pitch=clampf(pitch,-.35,.35)
	unit.action=pressed
	unit.input_age=0

func _physics_process(delta: float) -> void:
	if leaving or redirecting: return
	if round_phase=="results":
		ending+=delta
		if ending>=2.8:
			leaving=true
			Flow.show_results.call_deferred(get_tree(),scores.duplicate(),standings.duplicate(true),local_id)
		return
	if mode=="client":
		if not ready_client or not is_instance_valid(local):
			wait_left-=delta
			if wait_left<=0: exit_menu.call_deferred("Connection timed out")
			return
		tick+=delta
		if tick>=STEP:
			tick=fmod(tick,STEP)
			command.rpc_id(1,Vector2.ZERO if paused_local else input_move,aim_world_yaw,aim_world_pitch,input_fire and not paused_local)
		for unit in actors.values():
			var prev: Vector3 = unit.position
			var old_yaw: float = unit.rotation.y
			unit.position=unit.position.lerp(unit.target_pos,1-exp(-15*delta))
			unit.rotation.y=lerp_angle(unit.rotation.y,unit.target_yaw,1-exp(-15*delta))
			unit.turret.rotation.y=lerp_angle(unit.turret.rotation.y,unit.target_turret,1-exp(-15*delta))
			unit.tube.rotation.x=lerpf(unit.tube.rotation.x,unit.target_tube,1-exp(-15*delta))
			unit.animate_tracks((unit.position-prev).dot(-unit.global_basis.z),angle_difference(old_yaw,unit.rotation.y))
			unit.visual_pose(delta)
			unit.cooldown=maxf(0,unit.cooldown-delta)
		advance_shells(delta,false)
	else:
		if paused_local and mode=="offline": return
		round_left=maxf(0,round_left-delta)
		if round_left<=0:
			if round_phase=="warmup": round_phase="live"; round_left=duration
			else: finish(); return
		for unit in actors.values():
			if unit.hp<=0:
				unit.respawn-=delta
				if unit.respawn<=0:
					var at := spawn_pos(unit.team,unit.get_meta("slot"),unit)
					if at.is_finite(): unit.reset_at(at,-PI/2 if unit.team==0 else PI/2)
					else: unit.respawn=1.0
				unit.visual_pose(delta)
				continue
			if unit.id==1:
				unit.move=Vector2.ZERO if paused_local else input_move
				unit.aim_yaw=aim_world_yaw
				unit.aim_pitch=aim_world_pitch
				unit.action=input_fire and not paused_local
			elif unit.id<0: bot_input(unit,delta)
			else:
				unit.input_age+=delta
				if unit.input_age>.35: unit.move=Vector2.ZERO; unit.action=false
			drive(unit,delta)
			unit.cooldown=maxf(0,unit.cooldown-delta)
			if round_phase=="live" and unit.action and unit.cooldown<=0: fire(unit)
		advance_shells(delta,true)
		if mode=="host":
			tick+=delta
			if tick>=STEP:
				tick=fmod(tick,STEP)
				broadcast()
	update_camera(delta)

func drive(unit: Node,delta: float) -> void:
	var old: Vector3 = unit.position
	var old_yaw: float = unit.rotation.y
	var drive_input: Vector2 = unit.move.limit_length() if round_phase=="live" else Vector2.ZERO
	# Shared progressive steering; light joystick input is easier to control.
	drive_input.x=signf(drive_input.x)*pow(absf(drive_input.x),1.2)
	var desired := -drive_input.y*(8.5 if drive_input.y<=0 else 3.5)
	unit.speed=move_toward(unit.speed,desired,(4.5 if absf(desired)<absf(unit.speed) else 2.3)*delta)
	unit.turn=lerpf(unit.turn,-drive_input.x*.75,1-exp(-8*delta))
	var new_yaw: float = old_yaw+unit.turn*delta
	if is_equal_approx(new_yaw,old_yaw) or pose_clear(Vector2(unit.position.x,unit.position.z),new_yaw,unit): unit.rotation.y=new_yaw
	else: unit.turn=0
	var next: Vector3 = unit.position-unit.global_basis.z*unit.speed*delta
	if absf(unit.speed)<.0001: pass
	elif pose_clear(Vector2(next.x,next.z),unit.rotation.y,unit):
		unit.position=Vector3(next.x,Terrain.deck(next.x,next.z)+.06,next.z)
	else: unit.speed=0
	if unit.id<0:
		if absf(drive_input.y)>.35 and unit.position.distance_squared_to(old)<.000001:
			unit.blocked_time+=delta
		else: unit.blocked_time=maxf(0,unit.blocked_time-delta*2)
	unit.turret.rotation.y=rotate_toward(unit.turret.rotation.y,wrapf(unit.aim_yaw-unit.rotation.y,-PI,PI),delta*1.9)
	unit.tube.rotation.x=lerpf(unit.tube.rotation.x,clampf(unit.aim_pitch-unit.model.rotation.x,-.27,.30),1-exp(-6*delta))
	unit.animate_tracks((unit.position-old).dot(-unit.global_basis.z),angle_difference(old_yaw,unit.rotation.y))
	unit.visual_pose(delta)

func bot_path(unit: Node,target: Node) -> PackedVector2Array:
	var start := nearest_cell(unit.position)
	var goal := nearest_cell(target.position)
	var temporary: Array[Vector2i] = []
	for other in actors.values():
		if other==unit or other==target or other.hp<=0: continue
		if other.position.distance_squared_to(unit.position)>45.0*45.0: continue
		var center := nearest_cell(other.position)
		for dx in range(-1,2):
			for dz in range(-1,2):
				var cell := center+Vector2i(dx,dz)
				if cell==start or cell==goal or not nav.region.has_point(cell) or nav.is_point_solid(cell): continue
				var p := Vector2(cell)*4
				if p.distance_squared_to(Vector2(other.position.x,other.position.z))>36: continue
				nav.set_point_solid(cell,true)
				temporary.append(cell)
	var result := nav.get_point_path(start,goal,true)
	for cell in temporary: nav.set_point_solid(cell,false)
	return result

func bot_input(unit: Node,delta: float) -> void:
	unit.rethink-=delta
	unit.aim_rethink-=delta
	var target: Node
	var dist := INF
	for other in actors.values():
		if other.team!=unit.team and other.hp>0:
			var d: float = unit.position.distance_squared_to(other.position)
			if d<dist: dist=d; target=other
	unit.action=false
	unit.move=Vector2.ZERO
	if not is_instance_valid(target): return
	# Sample the visual target periodically instead of perfect per-frame tracking.
	if unit.aim_rethink<=0:
		unit.aim_rethink=.35
		var offset: Vector3 = target.position+Vector3.UP*1.4-unit.turret.global_position
		unit.aim_yaw=atan2(-offset.x,-offset.z)+randf_range(-.025,.025)
		unit.aim_pitch=atan2(offset.y,Vector2(offset.x,offset.z).length())+randf_range(-.012,.012)
	var visible := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(unit.position+Vector3.UP*2,target.position+Vector3.UP*2,1)).is_empty()
	if visible and dist<3600:
		unit.action=absf(angle_difference(unit.rotation.y+unit.turret.rotation.y,unit.aim_yaw))<.12
	if unit.blocked_time>.6 and unit.recovery_left<=0:
		unit.recovery_left=1.4
		unit.recovery_side=-unit.recovery_side
		unit.blocked_time=0
	if unit.recovery_left>0:
		unit.recovery_left=maxf(0,unit.recovery_left-delta)
		unit.move=Vector2(unit.recovery_side,0.8 if unit.recovery_left>.55 else 0.0)
		if unit.recovery_left<=0: unit.rethink=0; unit.blocked_time=0
		return
	if visible and dist<500: return
	if unit.rethink<=0:
		unit.rethink=1.1
		unit.path=bot_path(unit,target)
		if unit.path.size()>0: unit.path.remove_at(0)
	while unit.path.size()>0 and Vector2(unit.position.x,unit.position.z).distance_to(unit.path[0])<3.2: unit.path.remove_at(0)
	if unit.path.is_empty(): return
	var waypoint: Vector2 = unit.path[0]-Vector2(unit.position.x,unit.position.z)
	var error := angle_difference(unit.rotation.y,atan2(-waypoint.x,-waypoint.y))
	unit.move=Vector2(clampf(-error*2,-1,1),-1 if absf(error)<.9 else 0).limit_length()

func update_camera(delta: float) -> void:
	if not is_instance_valid(local): return
	var center: Vector3 = local.position+Vector3.UP*2.5
	var flat := 11.0*cos(view_pitch)
	var desired := center+Vector3(sin(view_yaw)*flat,11*sin(view_pitch)+.6,cos(view_yaw)*flat)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(center,desired,1))
	if not hit.is_empty(): desired=hit.position+(center-hit.position).normalized()*.5
	desired.y=maxf(desired.y,Terrain.deck(desired.x,desired.z)+.8)
	if camera.position.distance_to(desired)>20: camera.position=desired
	else: camera.position=camera.position.lerp(desired,1-exp(-14*delta))
	var forward := Vector3(-sin(view_yaw),0,-cos(view_yaw))
	var focus := center+forward*22+Vector3.UP*(.35-view_pitch)*16
	if camera.position.distance_squared_to(focus)>.01: camera.look_at(focus)
	var ray_dir := -camera.global_basis.z
	var ray_end := camera.position+ray_dir*150
	var query := PhysicsRayQueryParameters3D.create(camera.position,ray_end,3,[local.get_rid()])
	var ray_hit := get_world_3d().direct_space_state.intersect_ray(query)
	var at: Vector3 = ray_hit.get("position",ray_end)
	var gun_origin: Vector3 = local.turret.global_position
	var aim: Vector3 = at-gun_origin
	aim_world_yaw=atan2(-aim.x,-aim.z)
	aim_world_pitch=clampf(atan2(aim.y,Vector2(aim.x,aim.z).length()),-.35,.35)
	var actual: Vector3 = local.muzzle()+local.aim_direction()*35
	aim_cursor=camera.unproject_position(actual) if not camera.is_position_behind(actual) else get_viewport().get_visible_rect().size*.5

func fire(unit: Node) -> void:
	unit.cooldown=RELOAD
	var origin: Vector3 = unit.muzzle()
	var direction: Vector3 = unit.aim_direction()
	shot_event(unit.id,origin,direction)
	if mode=="host":
		for peer in multiplayer.get_peers():
			if actors.has(peer): shot_event.rpc_id(peer,unit.id,origin,direction)

@rpc("authority","call_remote","reliable")
func shot_event(id: int,origin: Vector3,direction: Vector3) -> void:
	if round_phase=="results": return
	if actors.has(id): actors[id].recoil=1.0
	effect(origin,true)
	play_sound(origin,FIRE_SOUND,-6)
	var mesh := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.radius=.12
	ball.height=.24
	var mat := StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color("#ffd093")
	ball.material=mat
	mesh.mesh=ball
	add_child(mesh)
	mesh.position=origin
	shells.append({"node":mesh,"v":direction*44,"left":4.0,"source":id})

func advance_shells(delta: float,authority: bool) -> void:
	for shell in shells.duplicate():
		var node: Node3D = shell.node
		var next: Vector3 = node.position+shell.v*delta
		shell.left-=delta
		var query := PhysicsRayQueryParameters3D.create(node.position,next,3)
		if actors.has(shell.source): query.exclude=[actors[shell.source].get_rid()]
		var hit := get_world_3d().direct_space_state.intersect_ray(query)
		if not hit.is_empty() or shell.left<=0 or absf(next.x)>135 or absf(next.z)>135:
			var at: Vector3 = hit.get("position",next)
			if authority:
				if not hit.is_empty() and hit.collider is Tank: damage(hit.collider,shell.source,45)
				impact_event(at)
				if mode=="host":
					for peer in multiplayer.get_peers():
						if actors.has(peer): impact_event.rpc_id(peer,at)
			node.queue_free()
			shells.erase(shell)
		else: node.position=next

func damage(victim: Node,source: int,amount: int) -> void:
	if round_phase!="live" or victim.hp<=0 or not actors.has(source): return
	var attacker: Node = actors[source]
	if attacker.team==victim.team: return
	var dealt := mini(amount,victim.hp)
	victim.hp-=dealt
	attacker.stats.z+=dealt
	if victim.hp==0:
		victim.respawn=3.0
		victim.stats.y+=1
		attacker.stats.x+=1
		scores[attacker.team]+=1
		victim.visible=false
		victim.collision_layer=0
		impact_event(victim.position+Vector3.UP)
		if mode=="host":
			for peer in multiplayer.get_peers():
				if actors.has(peer): impact_event.rpc_id(peer,victim.position+Vector3.UP)

@rpc("authority","call_remote","reliable")
func impact_event(at: Vector3) -> void:
	if round_phase=="results": return
	effect(at,false)
	play_sound(at,IMPACT_SOUND,-7)

func effect(at: Vector3,small: bool) -> void:
	var fx := Burst.new()
	fx.small=small
	fx.reduced_flash=reduced_flash
	add_child(fx)
	fx.position=at

func play_sound(at: Vector3,stream: AudioStream,gain: float) -> void:
	if DisplayServer.get_name()=="headless": return
	if get_tree().get_node_count_in_group("tank_voice")>=16: return
	var voice := AudioStreamPlayer3D.new()
	voice.stream=stream
	voice.volume_db=gain
	voice.max_distance=110
	add_child(voice)
	voice.position=at
	voice.add_to_group("tank_voice")
	voice.finished.connect(voice.queue_free)
	voice.play()

func broadcast() -> void:
	if multiplayer.get_peers().is_empty(): return
	serial+=1
	var states := []
	for unit in actors.values():
		states.append([unit.id,unit.team,unit.nickname,unit.number,unit.position,unit.rotation.y,unit.turret.rotation.y,unit.tube.rotation.x,unit.hp,unit.cooldown])
	for peer in multiplayer.get_peers():
		if actors.has(peer): state_update.rpc_id(peer,serial,states,scores,round_phase,round_left)

@rpc("authority","call_remote","unreliable_ordered",2)
func state_update(seq: int,states: Array,tally: Array,phase: String,left: float) -> void:
	if mode!="client" or not ready_client or seq<=last_serial or round_phase=="results": return
	last_serial=seq
	scores=tally
	round_phase=phase
	round_left=left
	var seen := {}
	for s in states:
		var id: int=s[0]
		seen[id]=true
		var unit: Node=actors.get(id)
		if not is_instance_valid(unit):
			unit=add_tank(id,s[1],s[2],s[3],0)
			unit.position=s[4]
			unit.rotation.y=s[5]
		if unit.hp<=0 and s[8]>0: unit.position=s[4]
		unit.target_pos=s[4]
		unit.target_yaw=s[5]
		unit.target_turret=s[6]
		unit.target_tube=s[7]
		unit.hp=s[8]
		unit.cooldown=s[9]
		if id==local_id: local=unit
	for id in actors.keys():
		if not seen.has(id): actors[id].queue_free(); actors.erase(id)
	refresh_counts()

func finish() -> void:
	round_phase="results"
	for id in actors:
		profiles[id][3]=actors[id].stats
	for id in profiles:
		var p: Array=profiles[id]
		var stats: Vector3i=p[3]
		standings.append([id,stats.x,stats.y,stats.z,p[0],p[1],p[2]])
	standings.sort_custom(func(a,b): return a[1]>b[1] if a[1]!=b[1] else (a[2]<b[2] if a[2]!=b[2] else a[3]>b[3]))
	if mode=="host":
		for peer in multiplayer.get_peers():
			if actors.has(peer): receive_results.rpc_id(peer,scores,standings)

@rpc("authority","call_remote","reliable")
func receive_results(tally: Array,rows: Array) -> void:
	if mode!="client": return
	scores=tally
	standings=rows
	round_phase="results"
	round_left=0

func exit_menu(reason := "") -> void:
	if leaving: return
	leaving=true
	Flow.return_to_menu(get_tree(),reason)

func _exit_tree() -> void:
	discovery.stop()
	if mode!="offline":
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new()
