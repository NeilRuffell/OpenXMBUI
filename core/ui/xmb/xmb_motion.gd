extends RefCounted
class_name XmbMotion

## Moves properties of nodes the way the XMB does
##
## A property covers the same share of the remaining distance in equal periods
## of time. The motion has no fixed end, so it can get another target at any
## time and continues from where it is, independent of the frame rate.

const XMB_THEME := preload("res://core/ui/xmb/xmb_theme.tres")
# A motion ends after this many time constants. Less than 0.0002 of it remains.
const SETTLE_TIME := 9.0


class Track:
	var node: Node
	var property: NodePath
	var start: Variant
	var value: Variant
	var target: Variant
	var elapsed := 0.0
	# The property does not change on the screen before this time
	var hold := 0.0
	# Duration of a linear motion after the hold time, or zero
	var duration := 0.0


## Time constant of all motions in seconds
var time := XMB_THEME.motion_time
# The tracks of every node by property
var _tracks: Dictionary[int, Dictionary] = {}


func is_active() -> bool:
	return not _tracks.is_empty()


## Move the property to the target. The first part of the motion is not shown
## until the given hold time is over.
func follow(node: Node, property: NodePath, target: Variant, hold := 0.0) -> void:
	var track := _get_track(node, property)
	if track and track.target == target:
		return
	if not track:
		if node.get_indexed(property) == target:
			return
		track = _add_track(node, property)
	track.target = target
	track.elapsed = 0.0
	track.hold = hold
	track.duration = 0.0


## Change the property linearly after the given hold time
func ramp(node: Node, property: NodePath, target: Variant, hold: float, duration: float) -> void:
	var track := _add_track(node, property)
	track.target = target
	track.hold = hold
	track.duration = duration


## Set the property immediately and stop its motion
func jump(node: Node, property: NodePath, value: Variant) -> void:
	var id := node.get_instance_id()
	if _tracks.has(id):
		_tracks[id].erase(property)
		if _tracks[id].is_empty():
			_tracks.erase(id)
	if node.get_indexed(property) != value:
		node.set_indexed(property, value)


## Continue all motions by the given time in seconds
func advance(delta: float) -> void:
	var weight := 1.0 - exp(-delta / time)
	for id: int in _tracks.keys():
		if not is_instance_id_valid(id):
			_tracks.erase(id)
			continue
		var tracks := _tracks[id]
		for property: NodePath in tracks.keys():
			if _advance_track(tracks[property] as Track, delta, weight):
				tracks.erase(property)
		if tracks.is_empty():
			_tracks.erase(id)


## Move everything to its target immediately
func finish() -> void:
	advance(INF)


# Returns true if the motion has ended
func _advance_track(track: Track, delta: float, weight: float) -> bool:
	track.elapsed += delta
	var end := SETTLE_TIME * time
	if track.duration > 0.0:
		end = track.hold + track.duration
		weight = clampf((track.elapsed - track.hold) / track.duration, 0.0, 1.0)
		track.value = lerp(track.start, track.target, weight)
	else:
		track.value = lerp(track.value, track.target, weight)

	var has_ended := track.elapsed >= end
	if has_ended:
		track.value = track.target
	if track.elapsed >= track.hold:
		track.node.set_indexed(track.property, track.value)
	return has_ended


func _get_track(node: Node, property: NodePath) -> Track:
	var tracks := _tracks.get(node.get_instance_id(), {}) as Dictionary
	return tracks.get(property) as Track


func _add_track(node: Node, property: NodePath) -> Track:
	var track := Track.new()
	track.node = node
	track.property = property
	track.start = node.get_indexed(property)
	track.value = track.start
	_tracks.get_or_add(node.get_instance_id(), {})[property] = track
	return track
