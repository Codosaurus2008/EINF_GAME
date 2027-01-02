class_name VpTuner
extends Node
## (Dec 24) Keeps a 3D picture inside a menu (hangar, battlefield, hatching, cockpit in flight) smooth:
## when frames take too long its resolution goes down a little, when there is room it comes back up.

const ENOUGH := 0.80             # so fine at least, if it runs well

var vp: SubViewport
var scale_now := 1.0
var top := 1.0                  # above this it was too slow the last time
var frames := 0
var secs := 0.0
var good := 0.0
var _said := 0.0
var _told := false
var wait := 1.2                 # (the first moment loads things: not measured)


static func attach(to: SubViewport, start := 1.0) -> VpTuner:
	var t := VpTuner.new()
	t.vp = to
	t.scale_now = start
	to.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	to.scaling_3d_scale = start
	to.add_child(t)
	return t


## (Dec 27) It knows from the last time what this picture can afford, and begins there: finding out anew
## every time cost several jerks (every other size of the picture is a new one for the graphics chip)
var who := ""

func _ready() -> void:
	var p := vp.get_parent() if is_instance_valid(vp) else null
	who = str(p.get_script().get_global_name()) if p != null and p.get_script() != null else ""
	if who == "" or Game.autotest:
		return
	Gfx.setup()
	var l: Variant = Gfx.last.get("menu|%s|%s" % [who, Gfx.mode])
	if typeof(l) == TYPE_ARRAY and (l as Array).size() == 2:
		scale_now = clampf(float(l[0]), Gfx.low(), 1.0)
		vp.msaa_3d = (Viewport.MSAA_4X if int(l[1]) >= 2 else Viewport.MSAA_2X)
		top = minf(1.0, maxf(scale_now + 0.05, ENOUGH))
	elif not Gfx.sharp():
		scale_now = 0.9
		vp.msaa_3d = Viewport.MSAA_2X
	vp.scaling_3d_scale = scale_now
	if who == "BattleScreen":
		RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
		RenderingServer.viewport_set_measure_render_time(get_tree().root.get_viewport_rid(), true)


var tried := 0.0                # just made coarser: has it helped?
var before := 60.0
var was_scale := 1.0
var calm := 0.0


## What takes the time (battles only): this picture and the page over it, processor / graphics chip
func _where() -> String:
	if who != "BattleScreen":
		return ""
	var a := vp.get_viewport_rid()
	var b := get_tree().root.get_viewport_rid()
	return " · 3D %.1f / %.1f ms, page %.1f / %.1f ms, scripts %.1f ms, %d draws, %d k triangles" % [
		RenderingServer.viewport_get_measured_render_time_cpu(a), RenderingServer.viewport_get_measured_render_time_gpu(a),
		RenderingServer.viewport_get_measured_render_time_cpu(b), RenderingServer.viewport_get_measured_render_time_gpu(b),
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000]


func _exit_tree() -> void:
	if who == "BattleScreen" and not Game.autotest and is_inside_tree():
		RenderingServer.viewport_set_measure_render_time(get_tree().root.get_viewport_rid(), false)
	if who != "" and _told and not Game.autotest and is_instance_valid(vp):
		Gfx.last["menu|%s|%s" % [who, Gfx.mode]] = [snappedf(scale_now, 0.01), int(vp.msaa_3d)]
		Gfx.save()


func _process(delta: float) -> void:
	if Game.autotest or not is_instance_valid(vp):
		return
	if vp.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		# (Dec 27: it is not drawn just now, so how fast the screen is says nothing about it: the hall became
		# coarser and coarser while you looked at the page of a single creature)
		wait = 0.8
		frames = 0
		secs = 0.0
		good = 0.0
		return
	if wait > 0.0:
		wait -= delta
		return
	if delta > 0.25:
		return                   # (a one-off hitch, not the speed of the picture)
	frames += 1
	secs += delta
	if secs < 0.6:
		return
	var fps := frames / secs
	_said += secs
	if _said > 20.0 or not _told and _said > 4.0:
		_told = true
		_said = 0.0
		print("PERF menu picture %s: %d pictures per second at %.2f of the screen, edges %dx" % [who, int(fps), scale_now, [1, 2, 4, 8][vp.msaa_3d]] + _where())
	frames = 0
	secs = 0.0
	# (Jan 2) a coarser picture that is not quicker is only coarser: then something else takes the time, and the
	# size stays as it is. (It used to jump between two sizes for the whole battle)
	if tried > 0.0:
		tried = 0.0
		if fps < before * 1.08:
			scale_now = minf(was_scale, 1.0)
			vp.scaling_3d_scale = scale_now
			calm = 45.0
			return
	calm = maxf(0.0, calm - 0.6)
	if calm > 0.0 and fps > 24.0:
		return
	# (hardly coarser than the screen, also in a "fluid" picture: here you look at the creatures from
	# close by - more only if it would jerk otherwise)
	var least := 0.88 if fps > 30.0 else Gfx.low()
	if fps < 49.0 and vp.msaa_3d == Viewport.MSAA_4X:
		# (Dec 26: first the edges are drawn less finely - that is hardly seen, a coarser picture is)
		vp.msaa_3d = Viewport.MSAA_2X
		Prof.note("edges 2x")
	elif fps < 49.0 and scale_now > least:
		top = maxf(least, scale_now - 0.05)
		before = fps
		was_scale = scale_now
		tried = 1.0
		scale_now = maxf(least, scale_now - (0.15 if fps < 34.0 else 0.08))
		good = 0.0
		vp.scaling_3d_scale = scale_now
		Prof.note("picture %.2f" % scale_now)
	elif scale_now < ENOUGH - 0.01 and fps > 47.0:
		# (it had to be coarse for a moment and has room again: straight back to where you hardly see it)
		good += 0.6
		if good > 3.0:
			good = 0.0
			scale_now = ENOUGH
			vp.scaling_3d_scale = scale_now
			Prof.note("picture %.2f" % scale_now)
	elif fps > 56.0:
		good += 0.6
		if good > 3.0 and scale_now < top - 0.01:
			good = 0.0
			scale_now = minf(top, scale_now + 0.05)
			vp.scaling_3d_scale = scale_now
