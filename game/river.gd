extends Node3D

# Build a ribbon along each OSM centerline. Sample the same terrain used by
# wheel rays, including the lowered channel in the elevation pack.
func build(lines: Array, height: Callable, texture: Texture2D) -> void:
	var material := ShaderMaterial.new()
	material.shader = preload("res://river.gdshader")
	material.set_shader_parameter("ripples",texture)
	for line in lines:
		var path := Curve2D.new()
		for p in line.points:
			path.add_point(Vector2(p[0],p[1]))
		var length := path.get_baked_length()
		if length < 1: continue
		var width := float(line.width)
		var across := maxi(3,ceili(width/4.0))
		var along := ceili(length/4.0)
		for start in range(0,along,240):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in range(start,mini(start+240,along)+1):
				var station := length*i/along
				var tangent := path.sample_baked(maxf(0,station-0.45*width)).direction_to(path.sample_baked(minf(length,station+0.45*width)))
				var center := path.sample_baked(station)
				for j in across+1:
					var t := float(j)/across
					var point := center - tangent.orthogonal()*width*(t-0.5)
					st.set_normal(Vector3.UP)
					st.set_uv(Vector2(station,t*width))
					st.set_uv2(Vector2(t,0))
					st.add_vertex(Vector3(point.x,height.call(point.x,point.y)+0.02,point.y))
					if j>0 and i>start:
						var k := (i-start)*(across+1)+j
						for id in [k-across-2,k-1,k,k,k-across-1,k-across-2]: st.add_index(id)
			var water := MeshInstance3D.new()
			water.name = "Water_%s_%d" % [line.id,start]
			water.mesh = st.commit()
			water.material_override = material
			water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			water.visibility_range_end = 4600
			add_child(water)
