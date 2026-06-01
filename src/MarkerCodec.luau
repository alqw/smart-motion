--!strict
-- ============================================================================
-- SmartMotion / MarkerCodec
-- Format: "SM;<csv>" where <csv> length determines encoding:
--    3  → px,py,pz                                        (position only)
--    4  → px,py,pz, yawDeg                                (position + yaw)
--    6  → px,py,pz, pitchDeg,yawDeg,rollDeg               (position + Euler XYZ)
--    7  → px,py,pz, axisX,axisY,axisZ, angleDeg           (position + axis-angle)
--   12  → px,py,pz, m11..m33                              (position + full matrix)
-- 12 is lossless. 7 is compact and gimbal-free. 6 has gimbal lock — legacy.
-- ============================================================================

local MarkerCodec = {}

MarkerCodec.PREFIX = "SM;"

export type Marker = {
	Offset: CFrame,
}

function MarkerCodec.isMarker(name: string): boolean
	return string.sub(name, 1, #MarkerCodec.PREFIX) == MarkerCodec.PREFIX
end

function MarkerCodec.decode(name: string): Marker?
	if not MarkerCodec.isMarker(name) then return nil end

	local tail = string.sub(name, #MarkerCodec.PREFIX + 1)
	local parts: { number } = {}
	for chunk in string.gmatch(tail, "([^,]+)") do
		local n = tonumber(chunk)
		if not n then return nil end
		table.insert(parts, n)
	end

	local n = #parts
	if n == 3 then
		return { Offset = CFrame.new(parts[1], parts[2], parts[3]) }
	elseif n == 4 then
		return {
			Offset = CFrame.new(parts[1], parts[2], parts[3])
				* CFrame.Angles(0, math.rad(parts[4]), 0),
		}
	elseif n == 6 then
		return {
			Offset = CFrame.new(parts[1], parts[2], parts[3])
				* CFrame.fromOrientation(math.rad(parts[4]), math.rad(parts[5]), math.rad(parts[6])),
		}
	elseif n == 7 then
		local axis = Vector3.new(parts[4], parts[5], parts[6])
		if axis.Magnitude < 1e-6 then
			return { Offset = CFrame.new(parts[1], parts[2], parts[3]) }
		end
		return {
			Offset = CFrame.new(parts[1], parts[2], parts[3])
				* CFrame.fromAxisAngle(axis.Unit, math.rad(parts[7])),
		}
	elseif n == 12 then
		return {
			Offset = CFrame.new(
				parts[1],
				parts[2],
				parts[3],
				parts[4],
				parts[5],
				parts[6],
				parts[7],
				parts[8],
				parts[9],
				parts[10],
				parts[11],
				parts[12]
			),
		}
	end

	return nil
end

function MarkerCodec.encodePosition(pos: Vector3): string
	return string.format("%s%.4f,%.4f,%.4f", MarkerCodec.PREFIX, pos.X, pos.Y, pos.Z)
end

function MarkerCodec.encodeYaw(pos: Vector3, yawDeg: number): string
	return string.format("%s%.4f,%.4f,%.4f,%.4f", MarkerCodec.PREFIX, pos.X, pos.Y, pos.Z, yawDeg)
end

function MarkerCodec.encodeAxisAngle(pos: Vector3, axis: Vector3, angleDeg: number): string
	return string.format(
		"%s%.4f,%.4f,%.4f,%.5f,%.5f,%.5f,%.4f",
		MarkerCodec.PREFIX,
		pos.X,
		pos.Y,
		pos.Z,
		axis.X,
		axis.Y,
		axis.Z,
		angleDeg
	)
end

function MarkerCodec.encodeMatrix(cf: CFrame): string
	local x, y, z, m11, m12, m13, m21, m22, m23, m31, m32, m33 = cf:GetComponents()
	return string.format(
		"%s%.4f,%.4f,%.4f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f,%.6f",
		MarkerCodec.PREFIX,
		x,
		y,
		z,
		m11,
		m12,
		m13,
		m21,
		m22,
		m23,
		m31,
		m32,
		m33
	)
end

return MarkerCodec
