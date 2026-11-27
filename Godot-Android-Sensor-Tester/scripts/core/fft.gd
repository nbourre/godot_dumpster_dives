class_name FFT
extends RefCounted
## Minimal radix-2 FFT helpers for spectral analysis of sensor signals.


## In-place iterative radix-2 Cooley-Tukey FFT.
## `re` and `im` must have the same size, and that size must be a power of two.
## Packed arrays are passed by reference, so the inputs are overwritten.
static func transform(re: PackedFloat32Array, im: PackedFloat32Array) -> void:
	var n := re.size()
	assert(n > 0 and (n & (n - 1)) == 0, "FFT size must be a power of two")
	assert(im.size() == n)

	# Bit-reversal permutation.
	var j := 0
	for i in range(1, n):
		var bit := n >> 1
		while j & bit:
			j ^= bit
			bit >>= 1
		j ^= bit
		if i < j:
			var t := re[i]
			re[i] = re[j]
			re[j] = t
			t = im[i]
			im[i] = im[j]
			im[j] = t

	# Butterflies.
	var length := 2
	while length <= n:
		var angle := -TAU / length
		var wr := cos(angle)
		var wi := sin(angle)
		var half := length >> 1
		var start := 0
		while start < n:
			var cr := 1.0
			var ci := 0.0
			for k in half:
				var a := start + k
				var b := a + half
				var xr := re[b] * cr - im[b] * ci
				var xi := re[b] * ci + im[b] * cr
				re[b] = re[a] - xr
				im[b] = im[a] - xi
				re[a] += xr
				im[a] += xi
				var next_cr := cr * wr - ci * wi
				ci = cr * wi + ci * wr
				cr = next_cr
			start += length
		length <<= 1


## Single-sided amplitude spectrum of a real signal.
## Removes the mean (DC, e.g. gravity), applies a Hann window, and returns
## size/2 bins. Bin k is at frequency k * sample_rate / size.
## Amplitudes are in the signal's own unit (window gain is compensated).
static func amplitude_spectrum(samples: PackedFloat32Array) -> PackedFloat32Array:
	var n := samples.size()
	var mean := 0.0
	for v in samples:
		mean += v
	mean /= n

	var re := PackedFloat32Array()
	var im := PackedFloat32Array()
	re.resize(n)
	im.resize(n)
	var window_sum := 0.0
	for i in n:
		var w := 0.5 - 0.5 * cos(TAU * i / (n - 1))
		window_sum += w
		re[i] = (samples[i] - mean) * w
		im[i] = 0.0

	transform(re, im)

	var bins := n / 2
	var out := PackedFloat32Array()
	out.resize(bins)
	var scale := 2.0 / window_sum
	for k in bins:
		out[k] = sqrt(re[k] * re[k] + im[k] * im[k]) * scale
	return out
