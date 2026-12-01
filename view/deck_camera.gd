class_name DeckCamera
extends Node3D
## City-builder camera for a stacked city: it orbits a point on the focus deck. Pan with
## WASD / arrows or right-drag, turn with Q / E or middle-drag, tilt with R / F or
## middle-drag, zoom with the wheel. Changing deck glides the pivot up or down.

var target := Vector3.ZERO      ## pivot the camera is heading for
var yaw := 0.65
var pitch := 0.95               ## radians above the horizon
var dist := 150.0
var bounds := Vector2(100, 100) ## half-extent the pivot may roam (x, z)
var min_dist := 14.0
var max_dist := 900.0

var cam: Camera3D
var _pivot := Vector3.ZERO
var _yaw := 0.65
var _pitch := 0.95
var _dist := 150.0


func _init() -> void:
	cam = Camera3D.new()
	cam.fov = 50.0
	cam.near = 0.5
	cam.far = 4000.0
	add_child(cam)


func snap() -> void:
	_pivot = target
	_yaw = yaw
	_pitch = pitch
	_dist = dist
	_place()


func _process(delta: float) -> void:
	var move := Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move.y += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move.x += 1.0
	if move != Vector2.ZERO:
		_pan(move.normalized() * dist * 0.9 * delta)
	if Input.is_key_pressed(KEY_Q):
		yaw += 1.4 * delta
	if Input.is_key_pressed(KEY_E):
		yaw -= 1.4 * delta
	if Input.is_key_pressed(KEY_R):
		pitch += 0.9 * delta
	if Input.is_key_pressed(KEY_F):
		pitch -= 0.9 * delta
	_clamp()
	var k := 1.0 - exp(-12.0 * delta)
	_pivot = _pivot.lerp(target, k)
	_yaw = lerp_angle(_yaw, yaw, k)
	_pitch = lerpf(_pitch, pitch, k)
	_dist = lerpf(_dist, dist, k)
	_place()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist *= 0.88
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist *= 1.14
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			yaw -= event.relative.x * 0.006
			pitch += event.relative.y * 0.005
		elif event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_pan(-event.relative * dist * 0.0016)
	_clamp()


## Slide the pivot across the deck: x is screen-right, y is towards the viewer.
func _pan(by: Vector2) -> void:
	var right := Vector3(cos(yaw), 0, -sin(yaw))
	var back := Vector3(sin(yaw), 0, cos(yaw))
	target += right * by.x + back * by.y


func _clamp() -> void:
	pitch = clampf(pitch, 0.3, 1.5)
	dist = clampf(dist, min_dist, max_dist)
	target.x = clampf(target.x, -bounds.x, bounds.x)
	target.z = clampf(target.z, -bounds.y, bounds.y)


func _place() -> void:
	var dir := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	cam.look_at_from_position(_pivot + dir * _dist, _pivot, Vector3.UP)
