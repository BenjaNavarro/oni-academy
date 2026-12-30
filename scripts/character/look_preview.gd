extends SubViewportContainer
## Muñeco del menú de personajes: enseña el cuerpo y la skin elegidos. Se gira arrastrando.

const Look = preload("res://scripts/character/character_look.gd")
const BodyShape = preload("res://scripts/character/body_shape.gd")
const SkinProps = preload("res://scripts/character/skin_props.gd")
const PoseLibrary = preload("res://scripts/player/animation/pose_library.gd")
const Model = preload("res://assets/models/mixamo_base.glb")
const START_YAW := PI + 0.35

var yaw := START_YAW
var _view := SubViewport.new()
var _host: Node3D
var _rig: Skeleton3D
var _shape: BodyShape
var _props: SkinProps


func _ready() -> void:
	stretch = true
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	add_child(_view)
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.background_mode = Environment.BG_CLEAR_COLOR
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("aebfd8")
	world.environment.ambient_light_energy = 0.45
	_view.add_child(world)
	for light in [[Vector3(-0.7, 0.6, 0.0), 0.85, Color("fff1dd")], [Vector3(-0.25, -2.3, 0.0), 0.5, Color("8fc4ff")]]:
		var sun := DirectionalLight3D.new()
		sun.rotation = light[0]
		sun.light_energy = light[1]
		sun.light_color = light[2]
		_view.add_child(sun)
	var floor_disc := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.55
	disc.bottom_radius = 0.6
	disc.height = 0.06
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("26456e")
	disc.material = material
	floor_disc.mesh = disc
	floor_disc.position.y = -0.03
	_view.add_child(floor_disc)
	var camera := Camera3D.new()
	camera.fov = 34.0
	camera.position = Vector3(0.0, 1.28, 4.3)
	camera.rotation.x = -0.055
	_view.add_child(camera)
	_host = Node3D.new()
	_view.add_child(_host)
	var model := Model.instantiate()
	# El modelo mira a +Z; el personaje, a -Z.
	model.rotation.y = PI
	_host.add_child(model)
	_rig = model.get_node("Armature/Skeleton3D")
	var player: AnimationPlayer = model.get_node("AnimationPlayer")
	PoseLibrary.install(player, null)
	player.play(&"runtime/idle")
	Look.Person.dress(_rig, Look.defaults())
	_shape = BodyShape.new()
	_shape.setup(null, _rig, Look.defaults())
	_host.rotation.y = yaw


## `usual`: el color de quien conserva la de siempre (transparente, el del modelo).
func show_look(look: Dictionary, usual := Color.TRANSPARENT) -> void:
	Look.Person.dress(_rig, look)
	_shape.refit(look)
	Look.Person.paint(_rig, look, usual)
	if _props:
		_props.free()
	_host.scale = Vector3.ONE
	_props = SkinProps.new()
	_props.setup(_host, _rig, look.skin, look)
	_host.scale = Vector3.ONE * Look.size_of(look)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		yaw += event.relative.x * 0.012
		_host.rotation.y = yaw
		accept_event()
