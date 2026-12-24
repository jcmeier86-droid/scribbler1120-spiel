class_name Player
extends CharacterBody3D
## Der Schreiberling: freie 360°-Bewegung relativ zur Kamera, Springen, Kamera hinter der Schulter.
## Die gezeichnete Rückansicht aus dem Charakterbogen geht als Legetrick-Figur (figur.gdshader).
## Liegt unter 01_Character/Schreiberling/Export/schreiberling.glb ein animiertes 3D-Modell,
## wird es stattdessen verwendet (Animationen: "Idle", "Walk", "Jump" – z. B. aus Mixamo).

signal step_taken

const MODEL_PATH := "res://01_Character/Schreiberling/Export/schreiberling.glb"
const SPRITE := preload("res://02_Game/UI/bilder/schreiberling_rueck.png")
const FIGUR := preload("res://02_Game/Shaders/figur.gdshader")
const HEIGHT := 1.95
const LOOK := Vector3(0, 1.75, 0)

@export var speed := 6.2
@export var accel := 9.0
@export var jump_velocity := 9.0
@export var gravity := 24.0
@export var cam_distance := 6.6
@export var cam_pitch_deg := -7.0

var touch_move := Vector2.ZERO        # von der Touch-Steuerung gesetzt
var input_locked := false
var cam_yaw := 0.0
var cam_hold := 0.0                   # solange > 0, dreht die Kamera nicht von selbst nach
var _jump_request := false
var _visual: Node3D
var _figur: ShaderMaterial
var _anim: AnimationPlayer
var _walk_t := 0.0
var _gang := 0.0
var _flip := 1.0
var _shadow: MeshInstance3D
var cam_pivot: Node3D
var spring: SpringArm3D
var camera: Camera3D

func _ready() -> void:
	collision_mask = 3
	floor_snap_length = 0.4
	floor_max_angle = deg_to_rad(52)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	_setup_visual()
	_setup_camera()

func _setup_visual() -> void:
	if ResourceLoader.exists(MODEL_PATH):
		var scene: PackedScene = load(MODEL_PATH)
		_visual = scene.instantiate()
		add_child(_visual)
		_anim = _visual.find_child("AnimationPlayer", true, false)
	else:
		var quad := QuadMesh.new()
		quad.size = Vector2(HEIGHT * SPRITE.get_width() / SPRITE.get_height(), HEIGHT)
		quad.center_offset = Vector3(0, HEIGHT * 0.5, 0)
		_figur = ShaderMaterial.new()
		_figur.shader = FIGUR
		_figur.set_shader_parameter("figur", SPRITE)
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = _figur
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-1, 0, -1), Vector3(2, 2.2, 2))
		add_child(mi)
		_visual = mi
	# weicher Tuscheschatten unter den Füßen
	_shadow = MeshInstance3D.new()
	var disc := PlaneMesh.new()
	disc.size = Vector2(1.5, 1.1)
	_shadow.mesh = disc
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var grad := GradientTexture2D.new()
	grad.fill = GradientTexture2D.FILL_RADIAL
	grad.fill_from = Vector2(0.5, 0.5)
	grad.fill_to = Vector2(1.0, 0.5)
	grad.gradient = Gradient.new()
	grad.gradient.set_color(0, Color(0.12, 0.12, 0.11, 0.55))
	grad.gradient.set_color(1, Color(0.12, 0.12, 0.11, 0.0))
	sm.albedo_texture = grad
	_shadow.material_override = sm
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.position.y = 0.05
	add_child(_shadow)

func _setup_camera() -> void:
	cam_pivot = Node3D.new()
	cam_pivot.name = "KameraDrehpunkt"
	cam_pivot.top_level = true
	add_child(cam_pivot)
	spring = SpringArm3D.new()
	spring.spring_length = cam_distance
	spring.margin = 0.3
	var ball := SphereShape3D.new()
	ball.radius = 0.25
	spring.shape = ball
	spring.rotation.x = deg_to_rad(cam_pitch_deg)
	spring.add_excluded_object(get_rid())
	cam_pivot.add_child(spring)
	camera = Camera3D.new()
	camera.fov = 52.0
	camera.far = 1200.0
	camera.near = 0.2
	camera.current = true
	spring.add_child(camera)
	snap_camera()

## Kamera sofort hinter die Figur setzen (Start, Testbilder)
func snap_camera() -> void:
	cam_pivot.global_position = global_position + LOOK
	cam_pivot.rotation.y = cam_yaw

func request_jump() -> void:
	_jump_request = true

func turn_camera(by: float) -> void:
	cam_yaw += by
	cam_hold = 1.2

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		turn_camera(-event.relative.x * 0.006)
	# Mausrad: Zoom
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			spring.spring_length = clampf(spring.spring_length - 0.8, 3.5, 16.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			spring.spring_length = clampf(spring.spring_length + 0.8, 3.5, 16.0)

func _physics_process(delta: float) -> void:
	var turn := Input.get_action_strength("cam_left") - Input.get_action_strength("cam_right")
	if turn != 0.0:
		turn_camera(turn * 2.2 * delta)
	cam_hold = maxf(0.0, cam_hold - delta)
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if touch_move.length() > 0.08:
		input = touch_move.limit_length(1.0)
	if input_locked:
		input = Vector2.ZERO
	# Kamera schwenkt beim Seitwärtsgehen sanft mit, so bleibt sie hinter dem Schreiberling
	if cam_hold <= 0.0:
		cam_yaw -= input.x * 1.25 * delta
	var dir := Vector3(input.x, 0, input.y).rotated(Vector3.UP, cam_yaw)
	var target := dir * speed
	velocity.x = move_toward(velocity.x, target.x, accel * speed * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * speed * delta)
	if not is_on_floor():
		velocity.y -= gravity * delta
	if (_jump_request or Input.is_action_just_pressed("jump")) and is_on_floor() and not input_locked:
		velocity.y = jump_velocity
	_jump_request = false
	move_and_slide()
	if absf(input.x) > 0.35:
		_flip = signf(input.x)
	_animate(delta, dir)
	cam_pivot.global_position = cam_pivot.global_position.lerp(global_position + LOOK, minf(1.0, delta * 9.0))
	cam_pivot.rotation.y = lerp_angle(cam_pivot.rotation.y, cam_yaw, minf(1.0, delta * 7.0))

func _animate(delta: float, dir: Vector3) -> void:
	var v := Vector2(velocity.x, velocity.z).length()
	var moving := v > 0.5
	_shadow.visible = is_on_floor()
	if _figur:
		_gang = move_toward(_gang, clampf(v / speed, 0.0, 1.0) if is_on_floor() else 0.0, delta * 6.0)
		if moving and is_on_floor():
			var before := floori(_walk_t / PI)
			_walk_t += delta * v * 1.75
			if floori(_walk_t / PI) != before:
				step_taken.emit()
		_figur.set_shader_parameter("phase", _walk_t)
		_figur.set_shader_parameter("gang", _gang)
		_figur.set_shader_parameter("flip", _flip)
		_figur.set_shader_parameter("sprung", 0.0 if is_on_floor() else 1.0)
		_visual.position.y = absf(sin(_walk_t)) * 0.05 * _gang
	elif _visual:
		if dir.length() > 0.1:
			_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(-dir.x, -dir.z), minf(1.0, delta * 10.0))
		if _anim:
			var want := "Jump" if not is_on_floor() else ("Walk" if moving else "Idle")
			if _anim.has_animation(want) and _anim.current_animation != want:
				_anim.play(want, 0.2)
