extends Node3D
## Stylized non-persistent explosion and smoke; no real-world explosive model.
const Smoke = preload("res://game/effects/smoke_volume.gd")
var small := false
var reduced_flash := false
var age := 0.0
var life := 2.1
var puffs: Array[MeshInstance3D] = []
var offsets: Array[Vector3] = []
var material := StandardMaterial3D.new()
var flash := OmniLight3D.new()
var core := MeshInstance3D.new()

func _ready() -> void:
	life=.65 if small else 2.1
	material.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode=BaseMaterial3D.BILLBOARD_ENABLED
	material.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_texture=Smoke.texture()
	var quad := QuadMesh.new()
	quad.material=material
	for i in range(5 if small else 16):
		var n := MeshInstance3D.new()
		n.mesh=quad
		n.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
		puffs.append(n)
		var angle := i*2.39996
		offsets.append(Vector3(cos(angle),.6+float(i%4)*.24,sin(angle))*(.65 if small else 2.1))
	var ball := SphereMesh.new()
	ball.radius=.5
	ball.height=1
	var glow := StandardMaterial3D.new()
	glow.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color=Color("#ffe2a4")
	ball.material=glow
	core.mesh=ball
	add_child(core)
	flash.light_color=Color("#ffc28a")
	flash.omni_range=8 if small else 15
	flash.visible = not reduced_flash
	core.visible = not reduced_flash
	add_child(flash)

func _process(delta: float) -> void:
	age+=delta
	if age>=life: queue_free(); return
	var t := age/life
	core.visible=age<.11 and not reduced_flash
	core.scale=Vector3.ONE*(1+age*8)*(1 if small else 2.4)
	flash.light_energy=0.0 if reduced_flash else (1.8 if small else 3.2)*(1-smoothstep(0,.2,age))
	material.albedo_color=Color(.45,.40,.34,(1-t)*.8)
	for i in range(puffs.size()):
		puffs[i].position=offsets[i]*(.25+1.2*t)
		puffs[i].scale=Vector3.ONE*(.4+t*1.9)*(1 if small else 1.7)
