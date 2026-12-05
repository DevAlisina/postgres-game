extends Node3D
## Mobile-friendly textured particles; a single multimesh draw per cloud.
const RADIUS := 4.2
const HEIGHT := 2.1
const LIFE := 5.0
const PUFFS := 48
const SmokeShader = preload("res://game/effects/smoke.gdshader")
static var puff_texture: Texture2D
var material := ShaderMaterial.new()
var particles := MultiMeshInstance3D.new()
var mesh := MultiMesh.new()
var age := 0.0
var density := 0.0
var growth := 0.25

static func texture() -> Texture2D:
	if puff_texture: return puff_texture
	var noise := FastNoiseLite.new()
	noise.seed = 9271
	noise.frequency = .065
	var img := Image.create_empty(128,128,false,Image.FORMAT_RGBA8)
	for y in range(128):
		for x in range(128):
			var uv := Vector2(x,y)/63.5 - Vector2.ONE
			var edge := 1.0-smoothstep(.23,1.0,uv.length())
			var n := noise.get_noise_2d(x,y)*.32+.68
			img.set_pixel(x,y,Color(1,1,1,clampf(edge*n*1.25,0,1)))
	puff_texture = ImageTexture.create_from_image(img)
	return puff_texture

func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4825
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_custom_data = true
	mesh.mesh = quad
	mesh.instance_count = PUFFS
	for i in range(PUFFS):
		var angle := rng.randf_range(0,TAU)
		var radius := sqrt(rng.randf())*(RADIUS-.85)
		var center := Vector3(cos(angle)*radius,rng.randf_range(.78,1.29),sin(angle)*radius)
		var size := rng.randf_range(1.45,1.8)
		mesh.set_instance_transform(i,Transform3D(Basis.IDENTITY.scaled(Vector3(size,size,1)),center))
		mesh.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),0,1))
	# The camera-facing quad may extend in any horizontal direction.
	mesh.custom_aabb = AABB(Vector3(-RADIUS-1,-.3,-RADIUS-1),Vector3((RADIUS+1)*2,HEIGHT+1,(RADIUS+1)*2))
	particles.multimesh = mesh
	material.shader = SmokeShader
	material.set_shader_parameter("puff_texture", texture())
	particles.material_override = material
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(particles)
	update_age(0)

func update_age(value: float) -> void:
	age = value
	growth = lerpf(.25,1.0,smoothstep(0.0,.9,age))
	density = smoothstep(0.0,.6,age)*(1.0-smoothstep(LIFE-.9,LIFE,age))
	particles.scale = Vector3(growth,lerpf(.55,1.0,smoothstep(0,.8,age)),growth)
	material.set_shader_parameter("age",age)
	material.set_shader_parameter("cloud_opacity",density)

func blocks_view(a: Vector3,b: Vector3) -> bool:
	if density < .25: return false
	var center := global_position+Vector3.UP*HEIGHT*.5
	var extents := Vector3(RADIUS*growth,HEIGHT*.5,RADIUS*growth)
	var local_a := (a-center)/extents
	var local_b := (b-center)/extents
	return Geometry3D.get_closest_point_to_segment(Vector3.ZERO,local_a,local_b).length_squared() < 1.0

func coverage_at(at: Vector3) -> float:
	var center := global_position+Vector3.UP*HEIGHT*.5
	var extents := Vector3(RADIUS*growth,HEIGHT*.5,RADIUS*growth)
	var relative := ((at-center)/extents).length()
	return density*(1.0-smoothstep(.45,1.0,relative))
