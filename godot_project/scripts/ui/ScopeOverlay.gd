extends Control
class_name ScopeOverlay
## Spyglass scope overlay — draws a circular vignette (telescope look)

var intensity: float = 0.0

func _draw():
	var vp = get_viewport_rect().size
	var cx = vp.x / 2.0
	var cy = vp.y / 2.0
	var radius = min(cx, cy) * 0.75

	if intensity <= 0.01:
		return

	var segments = 64
	var outer_radius = max(vp.x, vp.y)

	# Multiple concentric rings from circle edge to screen edge
	var ring_count = 20
	for ring in range(ring_count):
		var t = float(ring) / float(ring_count)
		var r_inner = radius + t * (outer_radius - radius)
		var r_outer = radius + (t + 1.0 / ring_count) * (outer_radius - radius)
		var alpha = lerp(0.7, 1.0, t) * intensity

		var ring_pts: PackedVector2Array = []
		for i in range(segments + 1):
			var angle = float(i) / segments * TAU
			ring_pts.append(Vector2(cx + cos(angle) * r_outer, cy + sin(angle) * r_outer))
		for i in range(segments, -1, -1):
			var angle = float(i) / segments * TAU
			ring_pts.append(Vector2(cx + cos(angle) * r_inner, cy + sin(angle) * r_inner))

		if ring_pts.size() >= 3:
			draw_polygon(ring_pts, PackedColorArray([Color(0, 0, 0, alpha)]))

	# AAA Cyan Tech Rim
	var cyan_glow = Color(0.2, 0.9, 0.9, 0.8 * intensity)
	var cyan_low = Color(0.2, 0.9, 0.9, 0.3 * intensity)
	
	draw_arc(Vector2(cx, cy), radius, 0, TAU, segments, cyan_glow, 2.0)
	draw_arc(Vector2(cx, cy), radius + 2, 0, TAU, segments, cyan_low, 1.0)
	draw_arc(Vector2(cx, cy), radius - 4, 0, TAU, segments, Color(1, 1, 1, 0.1 * intensity), 0.5)

	# Cross-hair lines (thinner, more technical)
	var ch_len = radius * 0.1
	var ch_color = Color(0.2, 1.0, 1.0, 0.5 * intensity)
	draw_line(Vector2(cx - ch_len, cy), Vector2(cx + ch_len, cy), ch_color, 1.0)
	draw_line(Vector2(cx, cy - ch_len), Vector2(cx, cy + ch_len), ch_color, 1.0)
	
	# Small tick markers (AAA Detail)
	for i in range(4):
		var angle = i * PI / 2.0
		var p1 = Vector2(cx + cos(angle) * (radius - 15), cy + sin(angle) * (radius - 15))
		var p2 = Vector2(cx + cos(angle) * (radius - 5), cy + sin(angle) * (radius - 5))
		draw_line(p1, p2, ch_color, 1.0)

func _process(_delta):
	if visible:
		queue_redraw()
