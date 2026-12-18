extends RefCounted
## The HUD's centre message, one at a time: a message arriving while another shows waits its
## turn instead of replacing it, repeats are dropped, and a long queue keeps only the newest.

const HOLD := 2.0
## Shorter while others are waiting, so the queue drains quickly.
const HOLD_BUSY := 1.3
const FADE := 0.4
const MAX_WAITING := 2

var label: Label
var waiting: Array[String] = []
var showing := ""
var tween: Tween


func _init(target: Label) -> void:
	label = target


func push(text: String) -> void:
	if text == showing or waiting.has(text):
		return
	if showing.is_empty():
		_show(text)
		return
	waiting.append(text)
	if waiting.size() > MAX_WAITING:
		waiting.pop_front()


func _show(text: String) -> void:
	showing = text
	if not is_instance_valid(label):
		return
	label.text = text
	label.modulate.a = 1.0
	if tween:
		tween.kill()
	tween = label.create_tween()
	tween.tween_interval(HOLD_BUSY if not waiting.is_empty() else HOLD)
	tween.tween_property(label, "modulate:a", 0.0, FADE)
	tween.tween_callback(_next)


func _next() -> void:
	showing = ""
	if not waiting.is_empty():
		_show(waiting.pop_front())
