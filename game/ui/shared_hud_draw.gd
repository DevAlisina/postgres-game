extends RefCounted
static func action_circle(canvas: Control,center: Vector2,radius: float) -> void:
	canvas.draw_circle(center,radius,Color(1,1,1,.12),true,-1,true)
	canvas.draw_arc(center,radius,0,TAU,48,Color(1,1,1,.65),1.8,true)
static func trigger(canvas: Control,center: Vector2,radius: float,ink: Color) -> void:
	action_circle(canvas,center,radius)
	var guard := PackedVector2Array()
	for point in [Vector2(-23,-15),Vector2(23,-15),Vector2(18,-15),Vector2(18,0),Vector2(14,10),Vector2(5,16),Vector2(-17,16),Vector2(-23,10)]:
		guard.append(center+point)
	canvas.draw_polyline(guard,ink,4,true)
	canvas.draw_polyline(PackedVector2Array([center+Vector2(-4,-14),center+Vector2(-9,-5),center+Vector2(-8,3),center+Vector2(-3,8)]),ink,5,true)
static func joystick_base(canvas: Control,center: Vector2,radius: float) -> void:
	canvas.draw_circle(center,radius,Color(.04,.08,.1,.62),true,-1,true)
	canvas.draw_arc(center,radius,0,TAU,48,Color(1,1,1,.55),2,true)
static func joystick(canvas: Control,center: Vector2,radius: float,offset: Vector2) -> void:
	joystick_base(canvas,center,radius)
	canvas.draw_circle(center+offset,radius*.32,Color(1,1,1,.64),true,-1,true)
