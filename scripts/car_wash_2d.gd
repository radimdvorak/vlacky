extends Node2D
## Foam, bubbles and the glint of washed vehicles on the 2D map, above all of them. Drawn
## again only while there is some; everything comes from one picture.
const Art := preload("res://scripts/wash_art.gd")

var world
var _drawn := false


## One frame of the visible map.
func sync() -> void:
	var some := false
	for car in world._cars:
		if car.foam > 0.0 or car.shine > 0.0: some = true
	if some or _drawn: queue_redraw()
	_drawn = some


func _draw() -> void:
	for car in world._cars:
		if (car.foam <= 0.0 and car.shine <= 0.0) or not car.visible: continue
		draw_set_transform(car.position)
		Art.draw_foam(self, car.kind, car.rotation, car.foam, car.shine, car.wash_clock)
