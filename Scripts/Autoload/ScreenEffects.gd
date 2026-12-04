extends CanvasLayer
func _ready() -> void:
	if OS.has_feature("web"): apply_web_profile()

func apply_web_profile() -> void:
	var original := $CRT.material as ShaderMaterial
	var optimized := ShaderMaterial.new()
	optimized.shader = preload("res://Scenes/UI/CRTWeb.gdshader")
	for parameter in ["scanlines_opacity", "scanlines_width", "resolution", "static_noise_intensity", "brightness", "discolor", "warp_amount"]:
		optimized.set_shader_parameter(parameter, original.get_shader_parameter(parameter))
	$CRT.material = optimized
