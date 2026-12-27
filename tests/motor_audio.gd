extends SceneTree
func _initialize():
	var synth = preload("res://motor_audio.gd")
	var fingerprints := {}
	for cylinders in [4,5,8]:
		var sample = synth.loop("motor",cylinders)
		assert(sample.get_length()==1 and sample.loop_end==sample.mix_rate)
		fingerprints[hash(sample.data)] = true
	assert(fingerprints.size()==3)
	assert(synth.loop("gravel",4).data!=synth.loop("asphalt",4).data)
	print("PASS audio samples")
	quit()
