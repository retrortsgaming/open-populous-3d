extends RefCounted
# Puts the haze of the land over a plain engine material. Everything with a shader of
# its own takes it there: land_air.gdshaderinc.
static var coat:ShaderMaterial

static func over(m:Material)->Material:
	if !coat:
		coat=ShaderMaterial.new()
		coat.shader=preload("res://land_coat.gdshader")
	if m and !m.next_pass:m.next_pass=coat
	return m
