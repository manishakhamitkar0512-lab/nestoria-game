extends RefCounted

# Bake bevels once per palette. The nine-slice keeps corner sizes stable on
# different mobile screens and draws each surface as a single textured box.
const SIZE := 48
const CORNER := 12.0

static func surface(base: Color, edge: Color) -> StyleBoxTexture:
	var image := Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	for y in range(SIZE):
		var row := float(y) / (SIZE - 1)
		var face := base.lightened(.20 * (1.0 - row) * (1.0 - row)).darkened(.15 * row)
		for x in range(SIZE):
			var point := Vector2(x + .5, y + .5)
			var corner := point.clamp(Vector2.ONE * CORNER, Vector2.ONE * (SIZE - CORNER))
			var depth := CORNER - point.distance_to(corner)
			depth = minf(depth, minf(minf(point.x, SIZE - point.x), minf(point.y, SIZE - point.y)))
			var color := face
			if depth < 1.6:
				color = edge.lightened(.12 * (1.0 - row)).darkened(.22 * row)
			elif depth < 3.6:
				color = face.lightened(.30 * (1.0 - row)).darkened(.30 * row)
			elif row < .26:
				color = face.lightened(.11 * (1.0 - row / .26))
			color.a = clampf(depth + .5, 0.0, 1.0)
			image.set_pixel(x, y, color)
	var box := StyleBoxTexture.new()
	box.texture = ImageTexture.create_from_image(image)
	box.set_texture_margin(SIDE_LEFT, 12)
	box.set_texture_margin(SIDE_RIGHT, 12)
	box.set_texture_margin(SIDE_TOP, 12)
	box.set_texture_margin(SIDE_BOTTOM, 12)
	return box
