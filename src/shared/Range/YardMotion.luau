-- Pure pose math for the rigid Kestrel art. All distances are in camera studs.
local Motion = {}
local rad = math.rad

local function pulse(t, start, peak, finish)
	if t <= start or t >= finish then
		return 0
	end
	local x = if t < peak then (t - start) / (peak - start) else (finish - t) / (finish - peak)
	return x * x * (3 - 2 * x)
end

-- A small anticipation, two holds and a damped return. Independent of render frequency.
function Motion.performance(draw, inspect, sprint, phase, weight)
	local t = inspect or 0
	local anticipation = pulse(t, 0, 0.075, 0.19)
	local turn = pulse(t, 0.075, 0.29, 0.59)
	local reverse = pulse(t, 0.44, 0.69, 0.92)
	local settle = pulse(t, 0.83, 0.92, 1)
	local arrive = pulse(draw, 0.17, 0.6, 0.89)
	local catch = pulse(draw, 0.63, 0.81, 1)
	local swing = math.sin(phase * 0.5 - 0.45) * sprint
	local step = math.sin(phase - 0.8) * sprint
	local x = 0.024 * swing - 0.076 * turn - 0.05 * reverse + 0.05 * arrive
	local y = 0.014 * step - 0.030 * anticipation + 0.035 * turn - 0.055 * arrive + 0.012 * catch
	local z = -0.035 * reverse + 0.025 * turn - 0.045 * arrive
	local pitch = 0.65 * step + 1.4 * reverse - 1.5 * anticipation + catch
	local yaw = -2.5 * turn + 1.5 * reverse + 0.9 * swing
	local roll = -4 * arrive + 1.6 * catch - 2 * anticipation + 5 * turn - 4 * reverse + settle + 1.8 * swing
	return CFrame.new(x * weight, y * weight, z * weight)
		* CFrame.Angles(rad(pitch * weight), rad(yaw * weight), rad(roll * weight))
end

-- Pivot the sleeve around the moving wrist. Keep its original length and limit flex
-- when the palm is very close to the elbow or a clip crosses the body.
function Motion.sleeve(hand, wrist, elbow, anchor)
	local at = hand * wrist
	local target = anchor - at
	local axis = hand:VectorToWorldSpace(elbow - wrist)
	if target.Magnitude < 0.001 or axis.Magnitude < 0.001 then
		return hand
	end
	local cross = axis.Unit:Cross(target.Unit)
	if cross.Magnitude < 0.0001 then
		return hand
	end
	local arc = math.atan2(cross.Magnitude, axis.Unit:Dot(target.Unit))
	local bend = math.min(rad(24), arc * 0.72)
	return CFrame.new(at) * CFrame.fromAxisAngle(cross.Unit, bend) * CFrame.new(-at) * hand
end

function Motion.mapTransform(cf, scale, pivot)
	local origin = pivot * (1 - scale)
	return CFrame.new(origin + cf.Position * scale - cf:VectorToWorldSpace(origin)) * cf.Rotation
end

-- Separate inspection choreography. The compact silhouette rolls quickly and
-- pauses facing the viewer. The broader silhouette sweeps on a lower, longer arc.
function Motion.inspect(id, t)
	local compact = id == "Wisp"
	local first = pulse(t, 0, if compact then 0.19 else 0.28, 0.61)
	local second = pulse(t, 0.39, if compact then 0.58 else 0.66, 0.93)
	local hold = pulse(t, 0.08, 0.39, 0.81)
	local release = pulse(t, 0.66, 0.84, 1)
	local x = -0.31 * first - 0.16 * second - 0.12 * hold
	local y = 0.085 * first + 0.055 * second - 0.042 * release
	local z = (if compact then 0.14 else 0.032) * first - 0.09 * second
	local pitch = 6 * first + 3 * hold - 7 * release
	local yaw = (if compact then -45 else -36) * first - 13 * hold + 29 * second
	local roll = (if compact then 33 else 22) * first + 8 * hold - 24 * second - 4 * release
	return CFrame.new(x, y, z) * CFrame.Angles(rad(pitch), rad(yaw), rad(roll))
end

-- Cache the final visible pose, including any previous blend. An interruption
-- returns from that exact pose instead of jumping to frame zero.
function Motion.transition(state, inspecting, dt, body, palm, prop)
	if state.inspecting ~= inspecting then
		state.inspecting = inspecting
		state.fromBody, state.fromPalm, state.fromProp = state.body, state.palm, state.prop
		state.elapsed = 0
	end
	if state.fromBody then
		state.elapsed += dt
		local t = math.min(state.elapsed / (if inspecting then 0.065 else 0.145), 1)
		local alpha = t * t * (3 - 2 * t)
		body = state.fromBody:Lerp(body, alpha)
		palm = state.fromPalm:Lerp(palm, alpha)
		prop = state.fromProp:Lerp(prop, alpha)
		if t >= 1 then
			state.fromBody, state.fromPalm, state.fromProp = nil, nil, nil
		end
	end
	state.body, state.palm, state.prop = body, palm, prop
	return body, palm, prop
end

return Motion
