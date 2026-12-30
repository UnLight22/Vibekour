extends MultiMeshInstance3D
## Lina "pół fizyczna": bez symulacji i kolizji. Zwis i fala są liczone wzorem,
## więc końce zawsze są dokładnie tam, gdzie trzeba, i nic się nie rozjeżdża.

const SEGMENTS := 20
const WAVE_AMPLITUDE := 0.35
const WAVE_DECAY := 9.0

var color := Color.BLACK:
	set(value):
		color = value
		if _material != null:
			_material.albedo_color = value

var _material: StandardMaterial3D
var _age: float = 0.0
var _sag: float = 0.0


func _ready() -> void:
	top_level = true
	global_transform = Transform3D.IDENTITY
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_color = color
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.02
	mesh.bottom_radius = 0.02
	mesh.height = 1.0
	mesh.radial_segments = 6
	mesh.rings = 1
	mesh.material = _material
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = SEGMENTS
	visible = false


func reset(_from: Vector3, _to: Vector3) -> void:
	_age = 0.0
	_sag = 0.0


## Te same argumenty co wcześniej, więc GrappleHooks.gd się nie zmienia.
func simulate(delta: float, from: Vector3, to: Vector3, slack: float,
		_space: PhysicsDirectSpaceState3D, _mask: int, _exclude: Array[RID]) -> void:
	_age += delta
	_sag = lerpf(_sag, minf(slack * 0.5, 4.0), 1.0 - exp(-10.0 * delta))
	var side := (to - from).cross(Vector3.UP).normalized()
	var wave := WAVE_AMPLITUDE * exp(-WAVE_DECAY * _age)
	var previous := from
	for i in SEGMENTS:
		var t := float(i + 1) / SEGMENTS
		var envelope := sin(t * PI) # zero na obu końcach
		var point := from.lerp(to, t) + Vector3.DOWN * envelope * _sag \
				+ side * sin(t * TAU * 3.0 - _age * 40.0) * envelope * wave
		var line := point - previous
		var length := maxf(line.length(), 0.001)
		var turn := Basis.IDENTITY
		if line.length() > 0.001:
			turn = Basis(Quaternion(Vector3.UP, line / length))
		multimesh.set_instance_transform(i, Transform3D(
				turn * Basis.from_scale(Vector3(1, length, 1)), previous + line * 0.5))
		previous = point
