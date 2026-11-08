-- Client-only rendering: pooled parts, bulk moves, short-lived effects, sounds.
local SoundService = game:GetService("SoundService")
local Config = require(script.Parent.Config)

local V = {}

local FAR = CFrame.new(0, -3000, 0)
local UP = CFrame.Angles(0, 0, math.pi / 2) -- cylinder axis to world Y
local SHAPES = { Ball = Enum.PartType.Ball, Block = Enum.PartType.Block, Cyl = Enum.PartType.Cylinder }

local folder
local bulkParts, bulkCf, bulkN = {}, {}, 0

function V.make(shape, size, color, neon, parent)
	local p = Instance.new("Part")
	-- Roblox draws Ball parts as perfect spheres, so stretched balls need a mesh to keep their shape.
	if shape == "Oval" or (shape == "Ball" and (size.X ~= size.Y or size.Y ~= size.Z)) then
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = p
	else
		p.Shape = SHAPES[shape]
	end
	p.Size = size
	p.Color = color
	p.Material = neon and Enum.Material.Neon or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CFrame = FAR
	p.Parent = parent or folder
	return p
end

-- Multi-part objects: the extra parts follow their main part wherever it is queued.
local attached = {}

function V.queue(part, cf)
	bulkN += 1
	bulkParts[bulkN] = part
	bulkCf[bulkN] = cf
	local list = attached[part]
	if list then
		for i = 1, #list do
			local a = list[i]
			bulkN += 1
			bulkParts[bulkN] = a.p
			bulkCf[bulkN] = cf * a.off
		end
	end
end

function V.flush()
	if bulkN > 0 then
		workspace:BulkMoveTo(bulkParts, bulkCf, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(bulkParts)
		table.clear(bulkCf)
		bulkN = 0
	end
end

---------------------------------------------------------------- enemy rigs
local rigPools = {}

function V.acquireRig(typeName)
	local pool = rigPools[typeName]
	if not pool then
		pool = {}
		rigPools[typeName] = pool
	end
	local rig = table.remove(pool)
	if rig then
		return rig
	end
	local def = Config.Enemies[typeName]
	rig = { type = typeName, parts = {}, offs = {}, base = def.parts[1].color }
	for i, s in def.parts do
		local p = V.make(s.shape, s.size, s.color, s.neon)
		p.Name = typeName
		rig.parts[i] = p
		rig.offs[i] = s.shape == "Cyl" and (CFrame.new(s.pos) * UP) or CFrame.new(s.pos)
	end
	-- A soft shadow grounds every enemy; elites and bosses also stand on a warning glow.
	local d = def.radius * 2.5
	local shadow = V.make("Cyl", Vector3.new(0.1, d, d), Color3.new(0, 0, 0), false)
	shadow.Name = typeName .. "_shadow"
	shadow.Transparency = 0.55
	table.insert(rig.parts, shadow)
	table.insert(rig.offs, CFrame.new(0, 0.28, 0) * UP)
	if def.elite or def.boss then
		local ring = V.make("Cyl", Vector3.new(0.1, d * 1.35, d * 1.35), def.elite and Color3.fromRGB(190, 90, 255) or Color3.fromRGB(255, 60, 70), true)
		ring.Name = typeName .. "_ring"
		ring.Transparency = 0.8
		table.insert(rig.parts, ring)
		table.insert(rig.offs, CFrame.new(0, 0.22, 0) * UP)
	end
	return rig
end

function V.placeRig(rig, cf)
	local parts, offs = rig.parts, rig.offs
	for i = 1, #parts do
		bulkN += 1
		bulkParts[bulkN] = parts[i]
		bulkCf[bulkN] = cf * offs[i]
	end
end

function V.releaseRig(rig)
	rig.parts[1].Color = rig.base
	for _, p in rig.parts do
		p.CFrame = FAR
	end
	table.insert(rigPools[rig.type], rig)
end

---------------------------------------------------------------- simple object pool
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local HOT = rgb(255, 240, 200)
local WOOD, WOOD_DARK, GOLD = rgb(112, 66, 34), rgb(78, 44, 24), rgb(255, 196, 70)
local function at(x, y, z)
	return CFrame.new(x, y, z)
end

-- { shape, size, color, transparency, matte = not glowing, extra = { { shape, size, color, offset, transparency, matte } } }
-- Bolts point along -Z, so their tails sit at +Z.
local ORBS = {
	ember = { "Oval", Vector3.new(1.3, 1.3, 2.8), rgb(255, 120, 30), extra = {
		{ "Oval", Vector3.new(0.7, 0.7, 1.7), HOT, at(0, 0, -0.35) },
		{ "Oval", Vector3.new(1.1, 1.1, 5.5), rgb(255, 90, 20), at(0, 0, 2.6), 0.6 },
	} },
	sunspear = { "Oval", Vector3.new(1, 1, 5), rgb(255, 150, 20), extra = {
		{ "Oval", Vector3.new(0.5, 0.5, 3.8), rgb(255, 245, 200), at(0, 0, -0.5) },
		{ "Oval", Vector3.new(1.7, 1.7, 7), rgb(255, 130, 20), at(0, 0, 2), 0.78 },
	} },
	wisp = { "Ball", Vector3.one * 1.9, rgb(50, 170, 255), extra = {
		{ "Ball", Vector3.one * 0.9, rgb(225, 248, 255), at(0, 0, 0) },
		{ "Ball", Vector3.one * 3.4, rgb(40, 150, 255), at(0, 0, 0), 0.72 },
	} },
	halo = { "Ball", Vector3.one * 2.8, rgb(70, 120, 255), extra = {
		{ "Ball", Vector3.one * 1.4, rgb(230, 245, 255), at(0, 0, 0) },
		{ "Ball", Vector3.one * 5, rgb(90, 110, 255), at(0, 0, 0), 0.76 },
	} },
	tarPool = { "Cyl", Vector3.new(0.2, Config.Evolutions.mortar.poolRadius * 2, Config.Evolutions.mortar.poolRadius * 2), Config.Evolutions.mortar.color, 0.55 },
	lob = { "Ball", Vector3.one * 2.2, rgb(52, 34, 84), matte = true, extra = {
		{ "Ball", Vector3.one * 3.5, rgb(170, 80, 255), at(0, 0, 0), 0.72 },
		{ "Ball", Vector3.one * 0.8, rgb(255, 210, 110), at(0, 1.3, 0) },
	} },
	spit = { "Ball", Vector3.one * 1.6, rgb(150, 235, 30), extra = {
		{ "Ball", Vector3.one * 2.8, rgb(110, 210, 20), at(0, 0, 0), 0.7 },
	} },
	bossShot = { "Ball", Vector3.one * 1.9, rgb(255, 50, 40), extra = {
		{ "Ball", Vector3.one * 0.9, rgb(255, 225, 200), at(0, 0, 0) },
		{ "Ball", Vector3.one * 3.5, rgb(255, 40, 30), at(0, 0, 0), 0.7 },
	} },
	-- Enemy shots are warm and bright with a pale core, so they stand out as danger.
	thorn = { "Oval", Vector3.new(0.8, 0.8, 3), rgb(235, 220, 40), extra = {
		{ "Oval", Vector3.new(1.5, 1.5, 4.2), rgb(220, 200, 30), at(0, 0, 0.4), 0.72 },
	} },
	arrow = { "Block", Vector3.new(0.35, 0.35, 3.4), rgb(255, 120, 60), extra = {
		{ "Block", Vector3.new(0.9, 0.2, 0.9), rgb(255, 235, 200), at(0, 0, -1.7) },
		{ "Oval", Vector3.new(1.1, 1.1, 4.4), rgb(255, 90, 40), at(0, 0, 0.4), 0.74 },
	} },
	sniperBolt = { "Oval", Vector3.new(1, 1, 8), rgb(255, 40, 40), extra = {
		{ "Oval", Vector3.new(0.45, 0.45, 6.4), rgb(255, 235, 220), at(0, 0, 0) },
		{ "Oval", Vector3.new(2, 2, 10), rgb(255, 30, 30), at(0, 0, 1), 0.74 },
	} },
	badLob = { "Ball", Vector3.one * 2.2, rgb(40, 34, 30), matte = true, extra = {
		{ "Ball", Vector3.one * 3.6, rgb(255, 80, 30), at(0, 0, 0), 0.7 },
		{ "Ball", Vector3.one * 0.8, rgb(255, 200, 90), at(0, 1.3, 0) },
	} },
	-- Mother Glowcap's poison patches: an ugly, dangerous purple-red.
	badSpore = { "Cyl", Vector3.new(0.2, 14, 14), rgb(150, 30, 70), 0.42, matte = true },
	-- Chapter abilities and relics.
	spore = { "Cyl", Vector3.new(0.2, 16, 16), rgb(96, 150, 50), 0.62, matte = true },
	skullShot = { "Ball", Vector3.one * 1.9, rgb(230, 225, 240), matte = true, extra = {
		{ "Ball", Vector3.one * 0.55, rgb(150, 60, 255), at(-0.42, 0.25, -0.75) },
		{ "Ball", Vector3.one * 0.55, rgb(150, 60, 255), at(0.42, 0.25, -0.75) },
		{ "Oval", Vector3.new(1.5, 1.5, 4.6), rgb(170, 120, 255), at(0, 0, 1.6), 0.72 },
	} },
	spiritBolt = { "Oval", Vector3.new(0.9, 0.9, 2.6), rgb(255, 210, 110), extra = {
		{ "Oval", Vector3.new(0.45, 0.45, 1.8), rgb(255, 250, 225), at(0, 0, -0.2) },
		{ "Oval", Vector3.new(0.9, 0.9, 4.4), rgb(255, 180, 70), at(0, 0, 2), 0.66 },
	} },
	spiritPet = { "Oval", Vector3.new(2.2, 2.8, 2.2), rgb(255, 225, 140), extra = {
		{ "Ball", Vector3.one * 0.5, rgb(90, 40, 10), at(-0.45, 0.35, -0.95) },
		{ "Ball", Vector3.one * 0.5, rgb(90, 40, 10), at(0.45, 0.35, -0.95) },
		{ "Ball", Vector3.one * 4.4, rgb(255, 190, 80), at(0, 0, 0), 0.8 },
	} },
	-- Pickups face the camera; gems are thin squares turned 45 degrees into diamonds.
	-- XP is hot pink with a dark outline: no other thing in the game, map included, uses this color.
	gem1 = { "Block", Vector3.new(1.6, 1.6, 0.3), rgb(255, 30, 150), extra = {
		{ "Block", Vector3.new(0.75, 0.75, 0.3), rgb(255, 215, 235), at(0.14, 0.14, -0.08) },
		{ "Block", Vector3.new(2.2, 2.2, 0.2), rgb(26, 8, 22), at(0, 0, 0.14), nil, true },
	} },
	gem2 = { "Block", Vector3.new(2.1, 2.1, 0.35), rgb(255, 30, 150), extra = {
		{ "Block", Vector3.new(1, 1, 0.35), rgb(255, 235, 150), at(0.18, 0.18, -0.08) },
		{ "Block", Vector3.new(2.8, 2.8, 0.2), rgb(26, 8, 22), at(0, 0, 0.16), nil, true },
	} },
	gem3 = { "Block", Vector3.new(2.8, 2.8, 0.4), rgb(255, 30, 150), extra = {
		{ "Block", Vector3.new(1.3, 1.3, 0.4), rgb(255, 255, 255), at(0.22, 0.22, -0.08) },
		{ "Block", Vector3.new(3.6, 3.6, 0.2), rgb(26, 8, 22), at(0, 0, 0.18), nil, true },
	} },
	heal = { "Block", Vector3.new(1, 3, 0.45), rgb(255, 45, 70), extra = {
		{ "Block", Vector3.new(3, 1, 0.45), rgb(255, 45, 70), at(0, 0, 0) },
		{ "Ball", Vector3.one * 4.6, rgb(255, 90, 110), at(0, 0, 0), 0.8 },
	} },
	magnet = { "Block", Vector3.new(3, 0.9, 0.55), rgb(230, 45, 60), extra = {
		{ "Block", Vector3.new(0.9, 2.4, 0.55), rgb(230, 45, 60), at(-1.05, 1.1, 0) },
		{ "Block", Vector3.new(0.9, 2.4, 0.55), rgb(230, 45, 60), at(1.05, 1.1, 0) },
		{ "Block", Vector3.new(0.9, 0.7, 0.57), rgb(235, 240, 250), at(-1.05, 2, 0) },
		{ "Block", Vector3.new(0.9, 0.7, 0.57), rgb(235, 240, 250), at(1.05, 2, 0) },
		{ "Ball", Vector3.one * 5, rgb(90, 245, 215), at(0, 0.8, 0), 0.82 },
	} },
	flare = { "Ball", Vector3.one * 1.7, rgb(255, 250, 215), extra = {
		{ "Block", Vector3.new(0.4, 5, 0.3), rgb(255, 225, 120), at(0, 0, 0) },
		{ "Block", Vector3.new(5, 0.4, 0.3), rgb(255, 225, 120), at(0, 0, 0) },
		{ "Ball", Vector3.one * 3.4, rgb(255, 215, 90), at(0, 0, 0), 0.72 },
	} },
	-- An altar: four stones round a glowing circle, under a beam of light.
	altar = { "Block", Vector3.one * 0.2, rgb(120, 225, 255), 1, extra = {
		{ "Cyl", Vector3.new(0.2, Config.Altar.radius * 2, Config.Altar.radius * 2), rgb(70, 180, 255), at(0, 0.32, 0) * UP, 0.8 },
		{ "Cyl", Vector3.new(14, 2, 2), rgb(120, 220, 255), at(0, 7, 0) * UP, 0.78 },
		{ "Block", Vector3.new(1.8, 5, 1.8), rgb(84, 88, 104), at(-Config.Altar.radius, 2.5, 0), nil, true },
		{ "Block", Vector3.new(1.8, 5, 1.8), rgb(84, 88, 104), at(Config.Altar.radius, 2.5, 0), nil, true },
		{ "Block", Vector3.new(1.8, 5, 1.8), rgb(84, 88, 104), at(0, 2.5, -Config.Altar.radius), nil, true },
		{ "Block", Vector3.new(1.8, 5, 1.8), rgb(84, 88, 104), at(0, 2.5, Config.Altar.radius), nil, true },
		{ "Block", Vector3.new(1, 1, 1.9), rgb(120, 225, 255), at(-Config.Altar.radius, 4, 0) },
		{ "Block", Vector3.new(1, 1, 1.9), rgb(120, 225, 255), at(Config.Altar.radius, 4, 0) },
		{ "Block", Vector3.new(1.9, 1, 1), rgb(120, 225, 255), at(0, 4, -Config.Altar.radius) },
		{ "Block", Vector3.new(1.9, 1, 1), rgb(120, 225, 255), at(0, 4, Config.Altar.radius) },
	} },
	-- A real chest, with a beam of light so it can be found across the screen.
	chest = { "Block", Vector3.new(4.6, 2.2, 3), WOOD, matte = true, extra = {
		{ "Block", Vector3.new(4.9, 1.1, 3.3), WOOD_DARK, at(0, 1.6, 0), nil, true },
		{ "Block", Vector3.new(0.6, 3.5, 3.45), GOLD, at(-1.5, 0.55, 0), nil, true },
		{ "Block", Vector3.new(0.6, 3.5, 3.45), GOLD, at(1.5, 0.55, 0), nil, true },
		{ "Block", Vector3.new(1, 1, 0.3), GOLD, at(0, 0.95, 1.65) },
		{ "Cyl", Vector3.new(13, 2.2, 2.2), GOLD, at(0, 6.5, 0) * UP, 0.78 },
		{ "Cyl", Vector3.new(0.2, 9, 9), GOLD, at(0, -1.2, 0) * UP, 0.6 },
	} },
}
local orbPools = {}

-- Facing for each pickup, so every placement of it looks the same.
local FACE = CFrame.lookAt(Vector3.zero, Config.Camera.Offset).Rotation
local DIAMOND = FACE * CFrame.Angles(0, 0, math.pi / 4)
local PICKUP_ROT = { gem1 = DIAMOND, gem2 = DIAMOND, gem3 = DIAMOND, heal = FACE, magnet = FACE, flare = FACE, chest = CFrame.new() }

function V.placePickup(part, kind, x, y, z)
	V.queue(part, CFrame.new(x, y, z) * PICKUP_ROT[kind])
end

function V.acquire(kind)
	local pool = orbPools[kind]
	if not pool then
		pool = {}
		orbPools[kind] = pool
	end
	local p = table.remove(pool)
	if p then
		return p
	end
	local s = ORBS[kind]
	p = V.make(s[1], s[2], s[3], not s.matte)
	p.Name = kind
	p.Transparency = s[4] or 0
	if s.extra then
		local list = {}
		for _, e in s.extra do
			local x = V.make(e[1], e[2], e[3], not e[6])
			x.Name = kind .. "_x"
			x.Transparency = e[5] or 0
			table.insert(list, { p = x, off = e[4] })
		end
		attached[p] = list
	end
	return p
end

function V.release(kind, part)
	part.CFrame = FAR
	local list = attached[part]
	if list then
		for i = 1, #list do
			list[i].p.CFrame = FAR
		end
	end
	table.insert(orbPools[kind], part)
end

---------------------------------------------------------------- short-lived effects
local fxActive = {}
local fxFree = { Ball = {}, Cyl = {}, Block = {} }

local fxLimit = 200
local numberSkip, numberCount = 1, 0
local fliesOn = true

local function spawnFx(shape, cf, color, fromSize, toSize, fromT, toT, dur, vel, spin)
	if #fxActive > fxLimit then
		return
	end
	local p = table.remove(fxFree[shape]) or V.make(shape, Vector3.one, color, true)
	p.Color = color
	p.Size = fromSize
	p.Transparency = fromT
	p.CFrame = cf
	table.insert(fxActive, { p = p, shape = shape, a = fromSize, b = toSize, ta = fromT, tb = toT, t = 0, dur = dur, vel = vel, spin = spin, pos = cf.Position })
end

local function discCf(x, z, y)
	return CFrame.new(x, y or 0.35, z) * UP
end

function V.ring(x, z, r, color, dur)
	spawnFx("Cyl", discCf(x, z), color, Vector3.new(0.2, r * 0.5, r * 0.5), Vector3.new(0.2, r * 2, r * 2), 0.55, 1, dur or 0.35)
end

function V.burst(x, y, z, color, size)
	size = size or 3
	-- Bursts are kept faint: many overlap in a big fight, and they must never hide the player.
	spawnFx("Ball", CFrame.new(x, y, z), color, Vector3.one * size * 0.4, Vector3.one * size * 1.1, 0.72, 1, 0.18)
end

-- Lightning: a jagged line of three segments with a white-hot core.
function V.bolt(x1, z1, x2, z2, color)
	local a, b = Vector3.new(x1, 3, z1), Vector3.new(x2, 3, z2)
	local span = b - a
	if span.Magnitude < 0.1 then
		return
	end
	local side = Vector3.new(-span.Z, 0, span.X).Unit
	local jag = math.min(3, span.Magnitude * 0.14)
	local from = a
	for i = 1, 3 do
		local to = i == 3 and b or (a + span * (i / 3) + side * (math.random() * 2 - 1) * jag)
		local len = (to - from).Magnitude
		if len > 0.05 then
			local cf = CFrame.lookAt((from + to) / 2, to)
			spawnFx("Block", cf, color, Vector3.new(0.6, 0.6, len), Vector3.new(0.1, 0.1, len), 0.15, 0.9, 0.16)
			spawnFx("Block", cf, Color3.new(1, 1, 1), Vector3.new(0.2, 0.2, len), Vector3.new(0.05, 0.05, len), 0, 0.9, 0.1)
		end
		from = to
	end
end

-- An enemy dies: a flash, flying shards, and a dark mark that fades from the ground.
function V.death(x, z, color, radius)
	if #fxActive < 70 then
		V.burst(x, 2, z, color:Lerp(Color3.new(1, 1, 1), 0.2), radius * 1.5)
	end
	if #fxActive > 130 then
		return
	end
	local bright = color:Lerp(Color3.new(1, 1, 1), 0.2)
	for _ = 1, math.clamp(math.floor(3 + radius), 4, 9) do
		local a = math.random() * 2 * math.pi
		local speed = 8 + math.random() * 12
		local size = Vector3.one * (0.4 + math.random() * radius * 0.3)
		spawnFx("Block", CFrame.new(x, 2, z), bright, size, size * 0.2, 0, 0.6, 0.45, Vector3.new(math.cos(a) * speed, 10 + math.random() * 12, math.sin(a) * speed), 9)
	end
	spawnFx("Cyl", discCf(x, z, 0.26), Color3.new(0, 0, 0), Vector3.new(0.1, radius * 1.6, radius * 1.6), Vector3.new(0.1, radius * 2.8, radius * 2.8), 0.55, 1, 2.4)
end

-- Danger markers that fill up, warning of a boss attack.
function V.teleCircle(x, z, r, dur, color)
	spawnFx("Cyl", discCf(x, z, 0.3), color or Color3.fromRGB(255, 50, 50), Vector3.new(0.2, r * 0.3, r * 0.3), Vector3.new(0.2, r * 2, r * 2), color and 0.86 or 0.7, color and 0.68 or 0.45, dur)
end

-- A fan of flame for the whip.
function V.sweep(x, z, angle, r, arc, color)
	for i = -3, 3 do
		local a = angle + i / 3 * arc / 2
		local to = Vector3.new(x + math.cos(a) * r, 2.5, z + math.sin(a) * r)
		local from = Vector3.new(x, 2.5, z)
		spawnFx("Block", CFrame.lookAt((from + to) / 2, to), color, Vector3.new(1, 0.5, r), Vector3.new(0.1, 0.1, r), 0.25, 1, 0.16)
	end
end

-- A column of light or water bursting upward.
function V.column(x, z, h, r, color)
	spawnFx("Cyl", CFrame.new(x, h / 2, z) * UP, color, Vector3.new(h, r, r), Vector3.new(h, r * 0.2, r * 0.2), 0.3, 1, 0.35)
end

function V.teleLine(x, z, dirX, dirZ, len, width, dur)
	local a = Vector3.new(x, 0.3, z)
	local b = a + Vector3.new(dirX, 0, dirZ) * len
	spawnFx("Block", CFrame.lookAt((a + b) / 2, b), Color3.fromRGB(255, 50, 50), Vector3.new(width, 0.2, len), Vector3.new(width, 0.2, len), 0.82, 0.55, dur)
end

---------------------------------------------------------------- floating damage numbers
local numbers, numberIdx, numbersLive = {}, 0, {}

local function initNumbers()
	for i = 1, 36 do
		local holder = V.make("Block", Vector3.one * 0.1, Color3.new(), false)
		holder.Transparency = 1
		local bb = Instance.new("BillboardGui")
		bb.Size = UDim2.fromOffset(70, 28)
		bb.AlwaysOnTop = true
		bb.LightInfluence = 0
		bb.Enabled = false
		bb.Parent = holder
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextStrokeTransparency = 0.25
		label.Parent = bb
		numbers[i] = { part = holder, bb = bb, label = label, t = 1, dur = 0, x = 0, y = 0, z = 0, live = false }
	end
end

function V.number(x, y, z, text, color, big)
	-- Low detail shows only some damage numbers (always the critical hits).
	numberCount += 1
	if not big and numberCount % numberSkip ~= 0 then
		return
	end
	numberIdx = numberIdx % #numbers + 1
	local n = numbers[numberIdx]
	n.x, n.y, n.z = x + math.random() * 1.6 - 0.8, y, z
	n.t, n.dur = 0, big and 0.8 or 0.55
	n.big = big
	n.label.Text = text
	n.label.TextColor3 = color or Color3.new(1, 1, 1)
	n.label.TextTransparency = 0
	n.label.TextStrokeTransparency = 0.25
	n.bb.Enabled = true
	if not n.live then
		n.live = true
		table.insert(numbersLive, n)
	end
end

local updateMusic

function V.update(dt)
	updateMusic(dt)
	for i = #fxActive, 1, -1 do
		local f = fxActive[i]
		f.t += dt
		local k = math.min(f.t / f.dur, 1)
		f.p.Size = f.a:Lerp(f.b, k)
		f.p.Transparency = f.ta + (f.tb - f.ta) * k
		if f.vel and k < 1 then
			f.vel -= Vector3.new(0, 70 * dt, 0)
			f.pos += f.vel * dt
			f.p.CFrame = CFrame.new(f.pos) * CFrame.Angles(f.t * f.spin, f.t * f.spin * 0.7, 0)
		end
		if k >= 1 then
			f.p.CFrame = FAR
			table.insert(fxFree[f.shape], f.p)
			fxActive[i] = fxActive[#fxActive]
			fxActive[#fxActive] = nil
		end
	end
	for i = #numbersLive, 1, -1 do
		local n = numbersLive[i]
		n.t += dt
		local k = n.t / n.dur
		if k >= 1 then
			n.bb.Enabled = false
			n.live = false
			n.part.CFrame = FAR
			numbersLive[i] = numbersLive[#numbersLive]
			numbersLive[#numbersLive] = nil
		else
			n.part.CFrame = CFrame.new(n.x, n.y + k * 4, n.z)
			-- Numbers pop in larger, then settle. Critical hits stay big.
			local pop = 1 + math.max(0, 1 - k * 5) * 0.5
			local base = n.big and 1.65 or 1
			n.bb.Size = UDim2.fromOffset(70 * base * pop, 28 * base * pop)
			if k > 0.5 then
				local fade = (k - 0.5) * 2
				n.label.TextTransparency = fade
				n.label.TextStrokeTransparency = 0.25 + 0.75 * fade
			end
		end
	end
end

---------------------------------------------------------------- sounds (built-in Roblox sound files)
local sounds = {}
local lastPlayed = {}
-- { file, volume, minimum gap in seconds, random pitch spread }
local SOUND_FILES = {
	pick = { "rbxasset://sounds/electronicpingshort.wav", 0.12, 0.05, 0 },
	level = { "rbxasset://sounds/victory.wav", 0.4, 0.2, 0 },
	boom = { "rbxasset://sounds/collide.wav", 0.24, 0.12, 0.12 },
	click = { "rbxasset://sounds/button.wav", 0.5, 0.05, 0 },
	hurt = { "rbxasset://sounds/snap.mp3", 0.5, 0.2, 0.1 },
	shoot = { "rbxasset://sounds/swordlunge.wav", 0.1, 0.12, 0.18 },
	hit = { "rbxasset://sounds/hit.wav", 0.07, 0.07, 0.25 },
	kill = { "rbxasset://sounds/splat.wav", 0.12, 0.08, 0.22 },
	zap = { "rbxasset://sounds/flashbulb.wav", 0.2, 0.25, 0.15 },
	nova = { "rbxasset://sounds/bass.wav", 0.32, 0.2, 0.08 },
	chest = { "rbxasset://sounds/unsheath.wav", 0.4, 0.2, 0 },
	tick = { "rbxasset://sounds/switch.wav", 0.22, 0.04, 0.1 },
	deny = { "rbxasset://sounds/Kerplunk.wav", 0.3, 0.2, 0 },
	boss = { "rbxassetid://9116329922", 0.65, 0.5, 0 },
	slam = { "rbxassetid://9116907950", 0.42, 0.3, 0.06 },
}
local muted = false

function V.play(name, speed)
	local s = sounds[name]
	if not s or muted then
		return
	end
	local spec = SOUND_FILES[name]
	local now = os.clock()
	if now - (lastPlayed[name] or 0) < spec[3] then
		return
	end
	lastPlayed[name] = now
	s.PlaybackSpeed = (speed or 1) * (1 + (math.random() - 0.5) * spec[4])
	s:Play()
end

---------------------------------------------------------------- music (licensed tracks from the Roblox audio library)
local TRACKS = {
	lobby = { "rbxassetid://9042798478", 0.32 }, -- "Defender Of Men", APM Music
	battle = { "rbxassetid://9042799548", 0.26 }, -- "Protector Of The Sky", APM Music
}
local tracks = {}
local currentTrack
local musicOn = true

-- Called every frame: eases each track toward its volume, and pauses tracks that have faded out.
updateMusic = function(dt)
	for name, s in tracks do
		local target = (name == currentTrack and musicOn) and TRACKS[name][2] or 0
		local step = dt * 0.45
		if s.Volume < target then
			s.Volume = math.min(target, s.Volume + step)
		elseif s.Volume > target then
			s.Volume = math.max(target, s.Volume - step)
		end
		if name == currentTrack and musicOn then
			if not s.IsPlaying then
				s:Resume()
			end
		elseif s.IsPlaying and s.Volume <= 0 then
			s:Pause()
		end
	end
end

function V.music(id)
	currentTrack = id
end

function V.setSoundOn(on)
	muted = not on
	musicOn = on
end

function V.isSoundOn()
	return musicOn
end

---------------------------------------------------------------- fireflies around the camera
local flies = {}
local FLY_SPREAD = 62

local function initFlies()
	for i = 1, 26 do
		local p = V.make("Ball", Vector3.one * (0.35 + math.random() * 0.3), Color3.fromRGB(255, 225, 130), true)
		p.Name = "Firefly"
		flies[i] = { p = p, x = (math.random() - 0.5) * FLY_SPREAD * 2, z = (math.random() - 0.5) * FLY_SPREAD * 2, y = 2 + math.random() * 9, phase = math.random() * 6.28, rate = 0.5 + math.random() }
	end
end

function V.setFlyColor(color)
	for _, f in flies do
		f.p.Color = color
	end
end

-- Fewer effects for slower devices.
function V.setLowDetail(low)
	fxLimit = low and 70 or 200
	numberSkip = low and 3 or 1
	fliesOn = not low
	if low then
		for _, f in flies do
			f.p.CFrame = FAR
		end
	end
end

function V.updateFlies(cx, cz, t)
	if not fliesOn then
		return
	end
	for _, f in flies do
		-- Wrap around the view so they are always nearby without being re-spawned.
		local x = (f.x + math.sin(t * 0.3 * f.rate + f.phase) * 7 - cx + FLY_SPREAD) % (FLY_SPREAD * 2) - FLY_SPREAD + cx
		local z = (f.z + math.cos(t * 0.23 * f.rate + f.phase) * 7 - cz + FLY_SPREAD) % (FLY_SPREAD * 2) - FLY_SPREAD + cz
		f.p.Transparency = 0.25 + 0.75 * (0.5 + 0.5 * math.sin(t * 1.7 * f.rate + f.phase))
		V.queue(f.p, CFrame.new(x, f.y + math.sin(t * f.rate + f.phase), z))
	end
end

function V.init()
	folder = Instance.new("Folder")
	folder.Name = "LanternLocal"
	folder.Parent = workspace
	initNumbers()
	initFlies()
	for name, spec in SOUND_FILES do
		local s = Instance.new("Sound")
		s.Name = "LL_" .. name
		s.SoundId = spec[1]
		s.Volume = spec[2]
		s.Parent = SoundService
		sounds[name] = s
	end
	for name, spec in TRACKS do
		local s = Instance.new("Sound")
		s.Name = "LL_music_" .. name
		s.SoundId = spec[1]
		s.Volume = 0
		s.Looped = true
		s.Parent = SoundService
		tracks[name] = s
	end
end

V.FAR = FAR
V.UP = UP
V.folder = function()
	return folder
end

return V
