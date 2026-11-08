-- LAST LANTERN: main game loop.
-- Each player's run is simulated on their own client, so enemies can number in
-- the hundreds and the level-up menu can pause time. See Config for all tuning.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")
local StarterGui = game:GetService("StarterGui")
local ContextActionService = game:GetService("ContextActionService")

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local shared = ReplicatedStorage:WaitForChild("LastLantern")
local Config = require(shared:WaitForChild("Config"))
local V = require(shared:WaitForChild("Visuals"))
local Hud = require(shared:WaitForChild("Hud"))
local Meta = require(shared:WaitForChild("Meta"))
local Lobby = require(shared:WaitForChild("Lobby"))
local ApiRemote = shared:WaitForChild("Api")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local sqrt, sin, cos, atan2, pi, random = math.sqrt, math.sin, math.cos, math.atan2, math.pi, math.random
local ARENA = Config.ArenaHalf

local phase = "menu"
local camPos
local S -- state of the current run
local hrp, humanoid
local timeScale = 1
local godMode = false
local noXp = false
local frame = 0
local px, pz = 0, 16
local shakeAmount = 0
local slowmoLeft = 0
local source = "ember" -- What is dealing damage right now, for the damage breakdown.
local findSpawn, hurt, hurtPlayer

local function addShake(amount)
	shakeAmount = math.min(3, math.max(shakeAmount, amount))
end

---------------------------------------------------------------- obstacles (circle colliders)
local OB_CELL = 20
local obstacles = {}
local function obKey(x, z)
	return (x // OB_CELL + 64) * 1000 + (z // OB_CELL + 64)
end
local function buildObstacles()
	table.clear(obstacles)
	for _, c in CollectionService:GetTagged("LanternObstacle") do
		local r = c:GetAttribute("Radius")
		if r then
			local o = { x = c.Position.X, z = c.Position.Z, r = r }
			local pad = r + 8
			for cx = (o.x - pad) // OB_CELL, (o.x + pad) // OB_CELL do
				for cz = (o.z - pad) // OB_CELL, (o.z + pad) // OB_CELL do
					local key = (cx + 64) * 1000 + (cz + 64)
					local list = obstacles[key]
					if not list then
						list = {}
						obstacles[key] = list
					end
					table.insert(list, o)
				end
			end
		end
	end
end

---------------------------------------------------------------- stats
local function recomputeStats()
	local keeper = S.keeper
	local class = S.classDef
	local st = {
		dmg = 1 + S.shards * 0.04 + keeper.dmg + (class.dmg or 0), cd = 1, speed = 1 + keeper.speed + (class.speed or 0), pickup = 1 + keeper.pickup,
		regen = keeper.regen + (class.regen or 0), bonusHp = keeper.hp + (class.hp or 0),
	}
	for id, lvl in S.passives do
		local p = Config.Passives[id]
		st.dmg += (p.dmg or 0) * lvl
		st.cd -= (p.cd or 0) * lvl
		st.speed += (p.speed or 0) * lvl
		st.pickup += (p.pickup or 0) * lvl
		st.regen += (p.regen or 0) * lvl
		st.bonusHp += (p.hp or 0) * lvl
	end
	S.stats = st
	if humanoid then
		humanoid.WalkSpeed = Config.Player.WalkSpeed * st.speed
	end
	local newMax = math.floor((Config.Player.MaxHp + st.bonusHp) * S.maxHpMul)
	if newMax > S.maxHp then
		S.hp += newMax - S.maxHp
	end
	S.maxHp = newMax
	S.hp = math.min(S.hp, S.maxHp)
end

local function setFrozen(frozen)
	if hrp then
		hrp.Anchored = frozen
	end
end

local function bindCharacter(char)
	humanoid = char:WaitForChild("Humanoid")
	hrp = char:WaitForChild("HumanoidRootPart")
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	-- A bright outline that shows through everything, so you can always find yourself in a fight.
	local outline = Instance.new("Highlight")
	outline.Name = "PlayerOutline"
	outline.FillColor = Color3.fromRGB(255, 225, 150)
	outline.FillTransparency = 0.75
	outline.OutlineColor = Color3.fromRGB(255, 245, 210)
	outline.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	outline.Parent = char
	Hud.setAdornee(hrp)
	setFrozen(phase ~= "play")
	if S then
		humanoid.WalkSpeed = Config.Player.WalkSpeed * S.stats.speed
	end
end

-- A chapter's extra difficulty builds over the first minutes, so every run has time to get going.
local function ramped(value)
	return 1 + (value - 1) * math.clamp(S.time / Config.DifficultyRampTime, 0, 1)
end

-- In Endless Night, enemies keep getting stronger for as long as you last.
local function endlessFactor()
	if S.endless and S.time > Config.RunLength then
		return 1 + (S.time - Config.RunLength) / Config.EndlessRamp
	end
	return 1
end

---------------------------------------------------------------- spawning
local function spawnEnemy(typeName, x, z)
	local def = Config.Enemies[typeName]
	if not def.boss and not def.elite and #S.enemies >= Config.MaxEnemies then
		return nil
	end
	S.nextId += 1
	local scale = (def.boss or def.elite) and 1 or Config.HpScale(S.time)
	local hp = def.hp * scale * ramped(S.hpMul) * endlessFactor()
	local e = {
		id = S.nextId, def = def, rig = V.acquireRig(typeName),
		x = x, z = z, hp = hp, maxHp = hp, radius = def.radius, speed = def.speed * S.enemySpeed,
		kx = 0, kz = 0, flash = 0, slowUntil = 0, slowK = 0.6, frozenUntil = 0, touchAt = 0, orbAt = 0,
		shootT = def.shootEvery and random() * def.shootEvery or 0,
		aiState = "chase", aiT = 3, aiT2 = def.summonEvery or 6, dirX = 0, dirZ = 0, life = def.life,
		dead = false,
	}
	table.insert(S.enemies, e)
	return e
end

local function ringPoint(radius)
	for _ = 1, 8 do
		local a = random() * 2 * pi
		local x, z = px + cos(a) * radius, pz + sin(a) * radius
		if math.abs(x) <= ARENA and math.abs(z) <= ARENA then
			return x, z
		end
	end
	local a = random() * 2 * pi
	return math.clamp(px + cos(a) * radius, -ARENA, ARENA), math.clamp(pz + sin(a) * radius, -ARENA, ARENA)
end

local function spawnAtEdge(typeName)
	local x, z = ringPoint(Config.SpawnRadius)
	return spawnEnemy(typeName, x, z)
end

---------------------------------------------------------------- pickups
local function dropPickup(kind, x, z, value)
	local isGem = value ~= nil
	if isGem and S.gemCount >= Config.MaxGems then
		-- Too many gems out: add the value to an existing one instead.
		for _ = 1, 12 do
			local other = S.pickups[random(1, #S.pickups)]
			if other.value then
				other.value += value
				return
			end
		end
	end
	local part = V.acquire(kind)
	local y = (kind == "chest") and 1.6 or 2
	V.placePickup(part, kind, x, y, z)
	if isGem then
		S.gemCount += 1
	end
	table.insert(S.pickups, { kind = kind, x = x, z = z, y = y, value = value, part = part, pull = false, pullSpeed = 22 })
end

local function dropGem(x, z, xp)
	local kind = xp >= 8 and "gem3" or (xp >= 3 and "gem2" or "gem1")
	dropPickup(kind, x, z, xp)
end

---------------------------------------------------------------- damage
-- A kill feeds the streak and charges the Lantern Flare.
local function onKill()
	S.streak += 1
	S.streakT = Config.StreakWindow(S.streak)
	S.bestStreak = math.max(S.bestStreak, S.streak)
	local wasReady = S.charge >= 1
	S.charge = math.min(1, S.charge + S.flareMul / Config.Flare.killsToCharge)
	if S.charge >= 1 and not wasReady then
		V.play("chest")
	end
	local goal = Config.Streak.milestones[S.streakStep]
	if goal and S.streak >= goal then
		S.streakStep += 1
		S.frenzyUntil = S.time + Config.Streak.frenzyTime
		Hud.banner(goal .. " STREAK: FRENZY!", Color3.fromRGB(255, 120, 60))
		V.ring(px, pz, 24, Color3.fromRGB(255, 110, 50), 0.4)
		V.play("chest")
	end
end

-- A Cinder Tick going off. If it detonated by itself, the player can be caught in it too.
local function tickBlast(e, detonated)
	local def = e.def
	local color = Color3.fromRGB(255, 130, 40)
	V.ring(e.x, e.z, def.blastRadius, color, 0.3)
	V.burst(e.x, 2, e.z, color, def.blastRadius)
	V.play("boom")
	addShake(0.5)
	local previous = source
	source = "tick"
	for _, o in S.enemies do
		if not o.dead then
			local dx, dz = o.x - e.x, o.z - e.z
			local r = def.blastRadius + o.radius
			if dx * dx + dz * dz < r * r then
				hurt(o, def.friendlyDmg, nil, nil, color)
			end
		end
	end
	source = previous
	if detonated then
		local dx, dz = px - e.x, pz - e.z
		if dx * dx + dz * dz < def.blastRadius * def.blastRadius then
			hurtPlayer(def.blastDmg)
		end
	end
end

local function killEnemy(e, detonated)
	e.dead = true
	S.kills += 1
	local def = e.def
	V.death(e.x, e.z, def.parts[1].color, e.radius)
	V.play("kill")
	onKill()
	if def.blastRadius then
		tickBlast(e, detonated)
	end
	if def.splitInto then
		for i = 1, def.splitCount do
			local a = i / def.splitCount * 2 * pi
			table.insert(S.deferred, { def.splitInto, e.x + cos(a) * 3, e.z + sin(a) * 3 })
		end
	end
	if def.treasure then
		S.treasures += 1
		if S.treasure == e then
			S.treasure = nil
		end
		local gold = math.floor(Config.TreasureGold * Meta.Chapters[S.chapter].gold)
		Hud.banner("TREASURE! +" .. gold .. " GOLD", Color3.fromRGB(255, 215, 90))
		V.ring(e.x, e.z, 22, Color3.fromRGB(255, 215, 90), 0.5)
		V.play("chest")
		addShake(1)
		dropPickup("chest", e.x, e.z)
		for i = 1, 6 do
			local a = i / 6 * 2 * pi
			dropGem(e.x + cos(a) * 6, e.z + sin(a) * 6, 4)
		end
		return
	end
	if def.elite then
		addShake(0.9)
	end
	if def.boss then
		S.counts.bosses += 1
		if e.beams then
			for _, b in e.beams do
				b:Destroy()
			end
			e.beams = nil
		end
		V.ring(e.x, e.z, 34, Color3.fromRGB(255, 200, 110), 0.7)
		V.play("boss")
		addShake(3)
		slowmoLeft = 0.9
		Hud.banner(def.name .. " FALLS", Color3.fromRGB(255, 200, 110))
		if S.boss == e then
			S.boss = nil
			Hud.setBoss(nil)
		end
		dropPickup("chest", e.x, e.z)
		for i = 1, 10 do
			local a = i / 10 * 2 * pi
			dropGem(e.x + cos(a) * 9, e.z + sin(a) * 9, def.xp // 10)
		end
		return
	end
	if def.elite then
		dropPickup("chest", e.x, e.z)
	end
	dropGem(e.x, e.z, def.xp)
	local roll = random()
	if roll < 0.012 then
		dropPickup("heal", e.x + 1.5, e.z)
	elseif roll < 0.016 then
		dropPickup("magnet", e.x + 1.5, e.z)
	elseif roll < 0.019 then
		dropPickup("flare", e.x + 1.5, e.z)
	end
end

hurt = function(e, amount, kbX, kbZ, numColor)
	if e.dead then
		return
	end
	amount *= S.stats.dmg
	local crit = random() < Config.Player.CritChance
	if crit then
		amount *= Config.Player.CritMultiplier
	end
	e.hp -= amount
	S.dealt += amount
	S.dmgBy[source] = (S.dmgBy[source] or 0) + amount
	if e.def.treasure then
		-- Every hit pins the wisp for a moment, so landing shots wins the chase.
		e.slowUntil = S.time + 0.7
		e.slowK = 0.35
	end
	e.flash = 0.08
	e.rig.parts[1].Color = Color3.new(1, 1, 1)
	if kbX and not e.def.boss then
		e.kx += kbX
		e.kz += kbZ
	end
	V.play("hit")
	if crit then
		V.number(e.x, e.radius * 2 + 3, e.z, math.ceil(amount) .. "!", Color3.fromRGB(255, 235, 90), true)
	else
		V.number(e.x, e.radius * 2 + 2, e.z, tostring(math.ceil(amount)), numColor)
	end
	if e.hp <= 0 then
		killEnemy(e)
	end
end

hurtPlayer = function(amount)
	if godMode or S.iframe > 0 or phase ~= "play" then
		return
	end
	S.hp -= amount * ramped(S.dmgMul) * endlessFactor()
	S.iframe = Config.Player.HitIFrames
	Hud.flashHurt()
	V.play("hurt")
	addShake(0.7)
end

local function nearestEnemy(maxR)
	local best, bestD = nil, maxR * maxR
	for _, e in S.enemies do
		if not e.dead then
			local dx, dz = e.x - px, e.z - pz
			local d = dx * dx + dz * dz
			if d < bestD then
				best, bestD = e, d
			end
		end
	end
	return best
end

local function randomEnemy(maxR)
	local r2 = maxR * maxR
	local n, pick = 0, nil
	for _, e in S.enemies do
		if not e.dead then
			local dx, dz = e.x - px, e.z - pz
			if dx * dx + dz * dz < r2 then
				n += 1
				if random(1, n) == 1 then
					pick = e
				end
			end
		end
	end
	return pick
end

---------------------------------------------------------------- weapons
local function spawnBolt(angle, speed, reach, dmg, pierce, kind, color, blast, src)
	table.insert(S.shots, {
		src = src,
		x = px, z = pz, vx = cos(angle) * speed, vz = sin(angle) * speed, rot = CFrame.Angles(0, atan2(-cos(angle), -sin(angle)), 0),
		dmg = dmg, pierce = pierce, life = reach / speed, hits = {}, kind = kind, color = color, blast = blast, part = V.acquire(kind),
	})
end

local WeaponUpdate = {}

function WeaponUpdate.ember(w, dt)
	local spec = Config.Weapons.ember
	local evo = w.evolved and Config.Evolutions.ember
	w.timer -= dt
	if w.timer > 0 then
		return
	end
	local target = nearestEnemy(evo and evo.reach or spec.reach)
	if not target then
		return
	end
	w.timer = (evo and evo.cd or spec.cd[w.level]) * S.stats.cd
	local base = atan2(target.z - pz, target.x - px)
	V.play("shoot")
	local count = evo and evo.count or spec.count[w.level]
	for i = 1, count do
		local angle = base + (i - (count + 1) / 2) * 0.17
		if evo then
			spawnBolt(angle, evo.speed, evo.reach, evo.dmg, evo.pierce, "sunspear", evo.color, evo.blast)
		else
			spawnBolt(angle, spec.speed, spec.reach, spec.dmg[w.level], spec.pierce[w.level], "ember", spec.color)
		end
	end
end

function WeaponUpdate.orbit(w, dt)
	local base = Config.Weapons.orbit
	local evo = w.evolved and Config.Evolutions.orbit
	local spec = evo or base
	local count = evo and evo.count or base.count[w.level]
	local radius = evo and (evo.radius + sin(S.time * 1.6) * evo.sway) or base.radius[w.level]
	local dmg = evo and evo.dmg or base.dmg[w.level]
	local touchR = evo and 2.6 or 1.6
	w.orbKind = evo and "halo" or "wisp"
	w.angle = (w.angle or 0) + spec.spin * dt
	w.orbs = w.orbs or {}
	while #w.orbs < count do
		table.insert(w.orbs, V.acquire(w.orbKind))
	end
	for i = 1, count do
		local a = w.angle + (i - 1) / count * 2 * pi
		local ox, oz = px + cos(a) * radius, pz + sin(a) * radius
		V.queue(w.orbs[i], CFrame.new(ox, 3, oz))
		for _, e in S.enemies do
			if not e.dead and S.time >= e.orbAt then
				local dx, dz = e.x - ox, e.z - oz
				local rr = e.radius + touchR
				if dx * dx + dz * dz < rr * rr then
					e.orbAt = S.time + spec.hitEvery
					local d = sqrt(dx * dx + dz * dz) + 0.01
					hurt(e, dmg, dx / d * 10, dz / d * 10, spec.color)
				end
			end
		end
	end
end

local function forkChain(cur, dmg, jumps, jumpRange, color, slowTime)
	local seen = {}
	local fromX, fromZ = px, pz
	for _ = 0, jumps do
		seen[cur] = true
		V.bolt(fromX, fromZ, cur.x, cur.z, color)
		fromX, fromZ = cur.x, cur.z
		if slowTime then
			cur.slowUntil = S.time + slowTime
			cur.slowK = 0.6
		end
		hurt(cur, dmg, nil, nil, color)
		dmg *= 0.9
		local nextE, bestD = nil, jumpRange ^ 2
		for _, e in S.enemies do
			if not e.dead and not seen[e] then
				local dx, dz = e.x - fromX, e.z - fromZ
				local d = dx * dx + dz * dz
				if d < bestD then
					nextE, bestD = e, d
				end
			end
		end
		if not nextE then
			break
		end
		cur = nextE
	end
end

function WeaponUpdate.fork(w, dt)
	local spec = Config.Weapons.fork
	local evo = w.evolved and Config.Evolutions.fork
	w.timer -= dt
	if w.timer > 0 then
		return
	end
	local first = randomEnemy(62)
	if not first then
		return
	end
	w.timer = (evo and evo.cd or spec.cd[w.level]) * S.stats.cd
	V.play("zap")
	if evo then
		forkChain(first, evo.dmg, evo.jumps, evo.jumpRange, evo.color, evo.slowTime)
		for _ = 2, evo.casts do
			local start = randomEnemy(62)
			if start then
				forkChain(start, evo.dmg, evo.jumps, evo.jumpRange, evo.color, evo.slowTime)
			end
		end
	else
		forkChain(first, spec.dmg[w.level], spec.jumps[w.level], spec.jumpRange, spec.color)
	end
end

local function novaPulse(radius, dmg, color, evo)
	V.ring(px, pz, radius, color, 0.3)
	V.play("nova")
	addShake(0.35)
	local hits = 0
	for _, e in S.enemies do
		if not e.dead then
			local dx, dz = e.x - px, e.z - pz
			local d = sqrt(dx * dx + dz * dz) + 0.01
			if d < radius + e.radius then
				hits += 1
				hurt(e, dmg, dx / d * 26, dz / d * 26, color)
			end
		end
	end
	if evo and hits > 0 then
		S.hp = math.min(S.maxHp, S.hp + math.min(hits * evo.heal, evo.healCap))
	end
end

function WeaponUpdate.nova(w, dt)
	local spec = Config.Weapons.nova
	local evo = w.evolved and Config.Evolutions.nova
	if evo and w.echoT then
		w.echoT -= dt
		if w.echoT <= 0 then
			w.echoT = nil
			novaPulse(evo.radius, evo.dmg, evo.color, evo)
		end
	end
	w.timer -= dt
	if w.timer > 0 then
		return
	end
	local radius = evo and evo.radius or spec.radius[w.level]
	if not nearestEnemy(radius) then
		return
	end
	w.timer = (evo and evo.cd or spec.cd[w.level]) * S.stats.cd
	if evo then
		w.echoT = evo.echoDelay
		novaPulse(radius, evo.dmg, evo.color, evo)
	else
		novaPulse(radius, spec.dmg[w.level], spec.color)
	end
end

function WeaponUpdate.mortar(w, dt)
	local spec = Config.Weapons.mortar
	local evo = w.evolved and Config.Evolutions.mortar
	w.timer -= dt
	if w.timer > 0 then
		return
	end
	if not randomEnemy(60) then
		return
	end
	w.timer = (evo and evo.cd or spec.cd[w.level]) * S.stats.cd
	for _ = 1, evo and evo.count or spec.count[w.level] do
		local target = randomEnemy(60)
		if target then
			local lob = {
				sx = px, sz = pz, tx = target.x, tz = target.z, t = 0, dur = 0.7,
				dmg = evo and evo.dmg or spec.dmg[w.level], r = evo and evo.radius or spec.radius[w.level], part = V.acquire("lob"),
				color = evo and evo.color or spec.color, leavesPool = evo and true or false,
			}
			table.insert(S.lobs, lob)
		end
	end
end

function WeaponUpdate.ward(w, dt)
	local spec = Config.Weapons.ward
	local evo = w.evolved and Config.Evolutions.ward
	local radius = evo and evo.radius or spec.radius[w.level]
	if not w.disc then
		w.disc = V.make("Cyl", Vector3.new(0.2, 2, 2), spec.color, true)
		w.disc.Transparency = 0.78
	end
	if evo then
		w.disc.Color = evo.color
		w.freezeT = (w.freezeT or evo.freezeEvery) - dt
		if w.freezeT <= 0 then
			w.freezeT = evo.freezeEvery
			V.ring(px, pz, radius, evo.color, 0.5)
			for _, e in S.enemies do
				if not e.dead and not e.def.boss then
					local dx, dz = e.x - px, e.z - pz
					local rr = radius + e.radius
					if dx * dx + dz * dz < rr * rr then
						e.frozenUntil = S.time + evo.freezeTime
					end
				end
			end
		end
	end
	w.disc.Size = Vector3.new(0.2, radius * 2, radius * 2)
	V.queue(w.disc, CFrame.new(px, 0.45, pz) * V.UP)
	w.timer -= dt
	if w.timer > 0 then
		return
	end
	w.timer = evo and evo.tick or spec.tick
	local dmg = evo and evo.dmg or spec.dmg[w.level]
	local color = evo and evo.color or spec.color
	for _, e in S.enemies do
		if not e.dead then
			local dx, dz = e.x - px, e.z - pz
			local rr = radius + e.radius
			if dx * dx + dz * dz < rr * rr then
				e.slowUntil = S.time + 0.5
				e.slowK = evo and evo.slowK or 0.6
				hurt(e, dmg, nil, nil, color)
			end
		end
	end
end

---------------------------------------------------------------- chapter abilities
function WeaponUpdate.whip(w, dt)
	local spec = Config.Weapons.whip
	local evo = w.evolved and Config.Evolutions.whip
	w.timer -= dt
	if w.timer > 0 then
		return
	end
	local reach = evo and evo.reach or spec.reach[w.level]
	local arc = evo and evo.arc or spec.arc
	local color = evo and evo.color or spec.color
	local dmg = evo and evo.dmg or spec.dmg[w.level]
	local target = nearestEnemy(reach)
	if not target then
		return
	end
	w.timer = (evo and evo.cd or spec.cd[w.level]) * S.stats.cd
	local base = atan2(target.z - pz, target.x - px)
	V.sweep(px, pz, base, reach, arc, color)
	V.play("shoot", 0.8)
	for _, e in S.enemies do
		if not e.dead then
			local dx, dz = e.x - px, e.z - pz
			local d = sqrt(dx * dx + dz * dz) + 0.01
			if d < reach + e.radius then
				local off = (atan2(dz, dx) - base + pi) % (2 * pi) - pi
				if math.abs(off) < arc / 2 then
					hurt(e, dmg, dx / d * 16, dz / d * 16, color)
				end
			end
		end
	end
end

function WeaponUpdate.spore(w, dt)
	local spec = Config.Weapons.spore
	local evo = w.evolved and Config.Evolutions.spore
	w.timer -= dt
	if w.timer > 0 then
		return
	end
	w.timer = (evo and evo.cd or spec.cd[w.level]) * S.stats.cd
	local r = evo and evo.radius or spec.radius[w.level]
	if #S.zones >= (evo and evo.maxZones or 4) then
		V.release("spore", S.zones[1].part)
		table.remove(S.zones, 1)
	end
	local part = V.acquire("spore")
	part.Size = Vector3.new(0.2, r * 2, r * 2)
	part.CFrame = CFrame.new(px, 0.38, pz) * V.UP
	table.insert(S.zones, { x = px, z = pz, r = r, life = evo and evo.life or spec.life, tick = 0, dmg = evo and evo.dmg or spec.dmg[w.level], slowK = evo and evo.slowK or 0.6, part = part })
end

local function updateZones(dt)
	local spec = Config.Weapons.spore
	source = "spore"
	for i = #S.zones, 1, -1 do
		local z = S.zones[i]
		z.life -= dt
		z.tick -= dt
		if z.life <= 0 then
			V.release("spore", z.part)
			table.remove(S.zones, i)
		elseif z.tick <= 0 then
			z.tick = spec.tick
			for _, e in S.enemies do
				if not e.dead then
					local dx, dz = e.x - z.x, e.z - z.z
					local rr = z.r + e.radius
					if dx * dx + dz * dz < rr * rr then
						e.slowUntil = S.time + 0.7
						e.slowK = z.slowK
						hurt(e, z.dmg, nil, nil, spec.color)
					end
				end
			end
		end
	end
end

function WeaponUpdate.geyser(w, dt)
	local spec = Config.Weapons.geyser
	local evo = w.evolved and Config.Evolutions.geyser
	w.timer -= dt
	if w.timer > 0 then
		return
	end
	if not randomEnemy(58) then
		return
	end
	w.timer = (evo and evo.cd or spec.cd[w.level]) * S.stats.cd
	local radius = evo and evo.radius or spec.radius[w.level]
	local color = evo and evo.color or spec.color
	for _ = 1, evo and evo.count or spec.count[w.level] do
		local target = randomEnemy(58)
		if target then
			V.teleCircle(target.x, target.z, radius, 0.4, color)
			table.insert(S.strikes, { x = target.x, z = target.z, t = 0.4, r = radius, dmg = evo and evo.dmg or spec.dmg[w.level], color = color, stun = evo and evo.stun or 0.5, src = "geyser", height = 12 })
		end
	end
end

-- Geysers and falling stars: a warning, then a blast at that spot.
local function updateStrikes(dt)
	for i = #S.strikes, 1, -1 do
		local s = S.strikes[i]
		s.t -= dt
		if s.t <= 0 then
			table.remove(S.strikes, i)
			source = s.src
			V.column(s.x, s.z, s.height, s.r * 0.8, s.color)
			V.ring(s.x, s.z, s.r, s.color, 0.28)
			V.play("boom")
			for _, e in S.enemies do
				if not e.dead then
					local dx, dz = e.x - s.x, e.z - s.z
					local rr = s.r + e.radius
					if dx * dx + dz * dz < rr * rr then
						if not e.def.boss then
							e.frozenUntil = math.max(e.frozenUntil, S.time + s.stun)
						end
						hurt(e, s.dmg, nil, nil, s.color)
					end
				end
			end
		end
	end
end

function WeaponUpdate.skulls(w, dt)
	local spec = Config.Weapons.skulls
	local evo = w.evolved and Config.Evolutions.skulls
	w.timer -= dt
	if w.timer > 0 then
		return
	end
	if not nearestEnemy(60) then
		return
	end
	w.timer = (evo and evo.cd or spec.cd[w.level]) * S.stats.cd
	V.play("zap", 0.7)
	for i = 1, evo and evo.count or spec.count[w.level] do
		local a = random() * 2 * pi
		table.insert(S.homers, { x = px, z = pz, a = a + i, life = evo and evo.life or spec.life, speed = evo and evo.speed or spec.speed, dmg = evo and evo.dmg or spec.dmg[w.level], part = V.acquire("skullShot") })
	end
end

local function updateHomers(dt)
	local spec = Config.Weapons.skulls
	source = "skulls"
	for i = #S.homers, 1, -1 do
		local h = S.homers[i]
		h.life -= dt
		-- Turn toward the closest foe to this skull.
		local best, bestD = nil, math.huge
		for _, e in S.enemies do
			if not e.dead then
				local dx, dz = e.x - h.x, e.z - h.z
				local d = dx * dx + dz * dz
				if d < bestD then
					best, bestD = e, d
				end
			end
		end
		local hit = false
		if best then
			local want = atan2(best.z - h.z, best.x - h.x)
			local off = (want - h.a + pi) % (2 * pi) - pi
			h.a += math.clamp(off, -6 * dt, 6 * dt)
			local rr = best.radius + 1.2
			if bestD < rr * rr then
				hit = true
				hurt(best, h.dmg, cos(h.a) * 8, sin(h.a) * 8, spec.color)
				V.burst(h.x, 3, h.z, spec.color, 3)
			end
		end
		if hit or h.life <= 0 then
			V.release("skullShot", h.part)
			S.homers[i] = S.homers[#S.homers]
			S.homers[#S.homers] = nil
		else
			h.x += cos(h.a) * h.speed * dt
			h.z += sin(h.a) * h.speed * dt
			V.queue(h.part, CFrame.new(h.x, 3.2, h.z) * CFrame.Angles(0, atan2(-cos(h.a), -sin(h.a)), 0))
		end
	end
end

function WeaponUpdate.beam(w, dt)
	local spec = Config.Weapons.beam
	local evo = w.evolved and Config.Evolutions.beam
	local count = evo and evo.count or spec.count[w.level]
	local len = evo and evo.length or spec.length[w.level]
	local dmg = evo and evo.dmg or spec.dmg[w.level]
	local hitEvery = evo and evo.hitEvery or spec.hitEvery
	w.parts = w.parts or {}
	w.angle = (w.angle or 0) + (evo and evo.spin or spec.spin) * dt
	while #w.parts < count do
		local outer = V.make("Block", Vector3.new(len, 1.1, 1.1), spec.color, true)
		outer.Name = "RuneBeam"
		local inner = V.make("Block", Vector3.new(len, 0.4, 0.4), Color3.new(1, 1, 1), true)
		inner.Name = "RuneBeam"
		table.insert(w.parts, { outer = outer, inner = inner })
	end
	for i = 1, count do
		local a = w.angle + (i - 1) / count * 2 * pi
		local cx, cz = px + cos(a) * len / 2, pz + sin(a) * len / 2
		local cf = CFrame.new(cx, 2.6, cz) * CFrame.Angles(0, -a, 0)
		local b = w.parts[i]
		b.outer.Size = Vector3.new(len, 1.1, 1.1)
		b.inner.Size = Vector3.new(len, 0.4, 0.4)
		V.queue(b.outer, cf)
		V.queue(b.inner, cf)
		local ax, az = cos(a), sin(a)
		for _, e in S.enemies do
			if not e.dead and S.time >= (e.beamAt or 0) then
				local dx, dz = e.x - px, e.z - pz
				local along = dx * ax + dz * az
				if along > 0 and along < len + e.radius then
					local sideways = math.abs(dx * az - dz * ax)
					if sideways < e.radius + 1 then
						e.beamAt = S.time + hitEvery
						hurt(e, dmg, nil, nil, spec.color)
					end
				end
			end
		end
	end
end

local function updateShots(dt)
	local shots = S.shots
	for i = #shots, 1, -1 do
		local s = shots[i]
		s.x += s.vx * dt
		s.z += s.vz * dt
		s.life -= dt
		local alive = s.life > 0
		if alive then
			for _, e in S.enemies do
				if not e.dead and not s.hits[e] then
					local dx, dz = e.x - s.x, e.z - s.z
					local rr = e.radius + 1
					if dx * dx + dz * dz < rr * rr then
						s.hits[e] = true
						source = s.src or "ember"
						local speed = sqrt(s.vx * s.vx + s.vz * s.vz)
						hurt(e, s.dmg, s.vx / speed * 7, s.vz / speed * 7, s.color)
						V.burst(s.x, 3, s.z, s.color, 2)
						if s.blast then
							V.ring(s.x, s.z, s.blast, s.color, 0.2)
							for _, o in S.enemies do
								if not o.dead and o ~= e then
									local bx, bz = o.x - s.x, o.z - s.z
									local br = s.blast + o.radius
									if bx * bx + bz * bz < br * br then
										hurt(o, s.dmg * 0.5, nil, nil, s.color)
									end
								end
							end
						end
						s.pierce -= 1
						if s.pierce < 0 then
							alive = false
							break
						end
					end
				end
			end
		end
		if alive then
			V.queue(s.part, CFrame.new(s.x, 3, s.z) * s.rot)
		else
			V.release(s.kind, s.part)
			shots[i] = shots[#shots]
			shots[#shots] = nil
		end
	end

	source = "mortar"
	local lobs = S.lobs
	for i = #lobs, 1, -1 do
		local l = lobs[i]
		l.t += dt
		local k = l.t / l.dur
		if k >= 1 then
			V.ring(l.tx, l.tz, l.r, l.color, 0.3)
			if l.leavesPool and #S.tarPools < 8 then
				local evo = Config.Evolutions.mortar
				local part = V.acquire("tarPool")
				part.CFrame = CFrame.new(l.tx, 0.4, l.tz) * V.UP
				table.insert(S.tarPools, { x = l.tx, z = l.tz, life = evo.poolLife, tick = 0, part = part })
			end
			V.burst(l.tx, 2, l.tz, Color3.fromRGB(255, 190, 255), l.r)
			V.play("boom")
			for _, e in S.enemies do
				if not e.dead then
					local dx, dz = e.x - l.tx, e.z - l.tz
					local rr = l.r + e.radius
					if dx * dx + dz * dz < rr * rr then
						hurt(e, l.dmg, nil, nil, l.color)
					end
				end
			end
			V.release("lob", l.part)
			lobs[i] = lobs[#lobs]
			lobs[#lobs] = nil
		else
			local x = l.sx + (l.tx - l.sx) * k
			local z = l.sz + (l.tz - l.sz) * k
			V.queue(l.part, CFrame.new(x, 3 + sin(k * pi) * 16, z))
		end
	end
end

local function updateTarPools(dt)
	local evo = Config.Evolutions.mortar
	local pools = S.tarPools
	for i = #pools, 1, -1 do
		local p = pools[i]
		p.life -= dt
		p.tick -= dt
		if p.life <= 0 then
			V.release("tarPool", p.part)
			pools[i] = pools[#pools]
			pools[#pools] = nil
		elseif p.tick <= 0 then
			p.tick = evo.poolTick
			for _, e in S.enemies do
				if not e.dead then
					local dx, dz = e.x - p.x, e.z - p.z
					local rr = evo.poolRadius + e.radius
					if dx * dx + dz * dz < rr * rr then
						e.slowUntil = S.time + 0.6
						e.slowK = 0.6
						hurt(e, evo.poolDmg, nil, nil, evo.color)
					end
				end
			end
		end
	end
end

---------------------------------------------------------------- enemy bullets
local function fireBullet(x, z, angle, speed, dmg, kind)
	if #S.bullets >= 140 then
		return
	end
	table.insert(S.bullets, {
		x = x, z = z, vx = cos(angle) * speed, vz = sin(angle) * speed, dmg = dmg, life = 4.2, kind = kind, part = V.acquire(kind),
		rot = CFrame.Angles(0, atan2(-cos(angle), -sin(angle)), 0),
	})
end

local function updateBullets(dt)
	local list = S.bullets
	for i = #list, 1, -1 do
		local b = list[i]
		b.x += b.vx * dt
		b.z += b.vz * dt
		b.life -= dt
		local dx, dz = b.x - px, b.z - pz
		local hit = dx * dx + dz * dz < 5.5
		if hit then
			hurtPlayer(b.dmg)
		end
		if hit or b.life <= 0 then
			V.release(b.kind, b.part)
			list[i] = list[#list]
			list[#list] = nil
		else
			V.queue(b.part, CFrame.new(b.x, 3, b.z) * b.rot)
		end
	end
end

-- A delayed blast at a spot, thrown from the boss, with a red warning circle.
local function bossLob(e, x, z, r, delay, dmg)
	V.teleCircle(x, z, r, delay)
	table.insert(S.badLobs, { sx = e.x, sz = e.z, tx = x, tz = z, t = 0, dur = delay, r = r, dmg = dmg, part = V.acquire("badLob") })
end

-- Poison on the ground: hurts the player while standing in it.
local function updateBadZones(dt)
	for i = #S.badZones, 1, -1 do
		local z = S.badZones[i]
		z.life -= dt
		z.tick -= dt
		if z.life <= 0 then
			V.release("badSpore", z.part)
			table.remove(S.badZones, i)
		elseif z.tick <= 0 then
			local dx, dz = px - z.x, pz - z.z
			if dx * dx + dz * dz < z.r * z.r then
				z.tick = 0.5
				hurtPlayer(z.dmg)
			end
		end
	end
end

local function radialBurst(e, count)
	local start = random() * 2 * pi
	for i = 1, count do
		fireBullet(e.x, e.z, start + i / count * 2 * pi, e.def.bulletSpeed, e.def.bulletDmg, "bossShot")
	end
end

---------------------------------------------------------------- boss behaviour: returns a move vector
local function bossMove(e, dt, dx, dz, d)
	local kind = e.def.boss
	e.aiT -= dt
	e.aiT2 -= dt
	local cx, cz = dx / d * e.speed, dz / d * e.speed
	local def = e.def

	if kind == "king" and e.aiT2 <= 0 then
		-- A ring of strikes around the player, with a gap in the middle to stand in.
		e.aiT2 = 7
		for i = 1, 8 do
			local a = i / 8 * 2 * pi
			bossLob(e, px + cos(a) * 16, pz + sin(a) * 16, 8, 1.2, def.dmg)
		end
		for i = 1, 4 do
			local a = i / 4 * 2 * pi
			table.insert(S.deferred, { "Mote", e.x + cos(a) * 12, e.z + sin(a) * 12 })
		end
		V.play("slam")
	elseif kind == "mother" then
		if e.aiT <= 0 then
			e.aiT = 3.2
			local start = random() * 2 * pi
			for i = 1, 14 do
				fireBullet(e.x, e.z, start + i / 14 * 2 * pi, def.bulletSpeed, def.bulletDmg, "spit")
			end
			V.ring(e.x, e.z, 14, Color3.fromRGB(150, 255, 225), 0.3)
		end
		if e.aiT2 <= 0 then
			e.aiT2 = 5
			for i = 1, 3 do
				local a = random() * 2 * pi
				local x, z = px + cos(a) * random(0, 14), pz + sin(a) * random(0, 14)
				local part = V.acquire("badSpore")
				part.CFrame = CFrame.new(x, 0.42, z) * V.UP
				table.insert(S.badZones, { x = x, z = z, r = 7, life = 7, tick = 0.8, dmg = def.bulletDmg * 0.6, part = part })
			end
			V.play("zap", 0.6)
		end
		return cx, cz
	elseif kind == "leviathan" then
		if e.aiT <= 0 then
			-- A wall of water across the player's path, with one gap in it.
			e.aiT = 4
			local aim = atan2(dz, dx)
			local gap = random(-3, 3)
			for i = -7, 7 do
				if math.abs(i - gap) > 1 then
					local sx = e.x + cos(aim + pi / 2) * i * 5
					local sz = e.z + sin(aim + pi / 2) * i * 5
					fireBullet(sx, sz, aim, def.bulletSpeed, def.bulletDmg, "spit")
				end
			end
			V.play("slam")
		end
		if e.aiT2 <= 0 then
			e.aiT2 = 6
			for _ = 1, 3 do
				local a = random() * 2 * pi
				local r = random(0, 12)
				bossLob(e, px + cos(a) * r, pz + sin(a) * r, 8, 1, def.dmg * 0.8)
			end
		end
		return cx, cz
	elseif kind == "gravelord" then
		if e.aiT <= 0 then
			e.aiT = 2.6
			local aim = atan2(dz, dx)
			for i = -3, 3 do
				fireBullet(e.x, e.z, aim + i * 0.2, def.bulletSpeed, def.bulletDmg, def.bulletKind)
			end
			V.play("shoot", 0.7)
		end
		if e.aiT2 <= 0 then
			-- Vanish, reappear near the player, and raise Leapers.
			e.aiT2 = 9
			V.burst(e.x, 6, e.z, Color3.fromRGB(190, 90, 255), 16)
			local a = random() * 2 * pi
			e.x = math.clamp(px + cos(a) * 26, -ARENA, ARENA)
			e.z = math.clamp(pz + sin(a) * 26, -ARENA, ARENA)
			V.ring(e.x, e.z, 18, Color3.fromRGB(190, 90, 255), 0.4)
			V.play("slam")
			for i = 1, 4 do
				local b = i / 4 * 2 * pi
				table.insert(S.deferred, { "Leaper", e.x + cos(b) * 10, e.z + sin(b) * 10 })
			end
		end
		return cx, cz
	elseif kind == "colossus" then
		-- Two beams: warned by faint lines first, then deadly while spinning.
		e.beamAngle = (e.beamAngle or 0) + dt * ((e.beamOn or 0) > 0 and 0.75 or 0)
		e.beams = e.beams or {}
		while #e.beams < 2 do
			local b = V.make("Block", Vector3.new(def.beamLength, 1.6, 2), Color3.fromRGB(110, 225, 255), true)
			b.Name = "ColossusBeam"
			table.insert(e.beams, b)
		end
		e.beamOn = (e.beamOn or 0) - dt
		e.beamWarn = (e.beamWarn or 0) - dt
		if e.aiT <= 0 then
			e.aiT = 11
			e.beamWarn = 1.2
			e.beamOn = 6.2
			V.play("slam")
		end
		local active = e.beamOn > 0
		local deadly = active and e.beamWarn <= 0
		for i, b in e.beams do
			local a = e.beamAngle + (i - 1) * pi
			if active then
				b.Transparency = deadly and 0.1 or 0.75
				V.queue(b, CFrame.new(e.x + cos(a) * def.beamLength / 2, 4, e.z + sin(a) * def.beamLength / 2) * CFrame.Angles(0, -a, 0))
				if deadly then
					local rx, rz = px - e.x, pz - e.z
					local along = rx * cos(a) + rz * sin(a)
					if along > 0 and along < def.beamLength and math.abs(rx * sin(a) - rz * cos(a)) < 2.4 then
						hurtPlayer(def.beamDmg)
					end
				end
			else
				b.CFrame = V.FAR
			end
		end
		if e.slamT then
			e.slamT -= dt
			if e.slamT <= 0 then
				e.slamT = nil
				V.ring(e.x, e.z, 30, Color3.fromRGB(110, 225, 255), 0.45)
				V.play("boss")
				addShake(1.6)
				if d < 30 then
					hurtPlayer(def.dmg)
				end
				radialBurst(e, 20)
			end
			return 0, 0
		end
		if e.aiT2 <= 0 and not deadly then
			e.aiT2 = 8
			e.slamT = 1.3
			V.teleCircle(e.x, e.z, 30, 1.3)
			return 0, 0
		end
		return cx, cz
	end

	if kind == "charge" or kind == "bell" or kind == "king" then
		if e.aiState == "aim" then
			if e.aiT <= 0 then
				e.aiState, e.aiT = "charge", 0.85
				V.play("slam")
				addShake(1.2)
			end
			return 0, 0
		elseif e.aiState == "charge" then
			if e.aiT <= 0 then
				e.aiState, e.aiT = "chase", (kind == "bell") and 8 or 4
			end
			return e.dirX * 62, e.dirZ * 62
		elseif e.aiT <= 0 then
			e.aiState, e.aiT = "aim", 0.9
			e.dirX, e.dirZ = dx / d, dz / d
			V.teleLine(e.x, e.z, e.dirX, e.dirZ, 54, e.radius * 2, 0.9)
			return 0, 0
		end
	end

	if kind == "radial" then
		if e.aiT <= 0 then
			e.aiT = 3.4
			radialBurst(e, 18)
			V.ring(e.x, e.z, 12, Color3.fromRGB(255, 90, 210), 0.3)
		end
		if e.aiT2 <= 0 then
			e.aiT2 = 8
			for i = 1, 6 do
				local a = i / 6 * 2 * pi
				spawnEnemy("Mote", e.x + cos(a) * 10, e.z + sin(a) * 10)
			end
		end
	elseif kind == "bell" then
		-- Tolling slam: a ring of danger around the bell, then a bullet burst.
		if e.slamT then
			e.slamT -= dt
			if e.slamT <= 0 then
				e.slamT = nil
				V.ring(e.x, e.z, 26, Color3.fromRGB(110, 240, 255), 0.45)
				V.play("slam")
				addShake(1.6)
				if d < 26 then
					hurtPlayer(e.def.dmg)
				end
				radialBurst(e, 22)
			end
			return 0, 0
		end
		if e.aiT2 <= 0 then
			e.aiT2 = 6.5
			e.slamT = 1.2
			V.teleCircle(e.x, e.z, 26, 1.2)
			return 0, 0
		end
	end
	return cx, cz
end

---------------------------------------------------------------- special enemy behaviour: returns a move vector
local EnemyAI = {}

function EnemyAI.weave(e, _, dx, dz, d, speed)
	local wobble = sin(S.time * 5 + e.id) * 0.9
	local nx, nz = dx / d, dz / d
	return (nx - nz * wobble) * speed, (nz + nx * wobble) * speed
end

function EnemyAI.bomber(e, dt, dx, dz, d, speed)
	local def = e.def
	if e.fuse then
		e.fuse -= dt
		e.rig.parts[1].Color = sin(S.time * 30) > 0 and Color3.fromRGB(255, 240, 200) or e.rig.base
		if e.fuse <= 0 then
			killEnemy(e, true)
		end
		return 0, 0
	end
	if d < def.blastRadius * 0.9 then
		e.fuse = 0.9
		V.teleCircle(e.x, e.z, def.blastRadius, 0.9)
		return 0, 0
	end
	return dx / d * speed, dz / d * speed
end

function EnemyAI.leaper(e, dt, dx, dz, d, speed)
	e.aiT -= dt
	if e.aiState == "aim" then
		if e.aiT <= 0 then
			e.aiState, e.aiT = "leap", 0.45
			V.play("shoot", 0.7)
		end
		return 0, 0
	elseif e.aiState == "leap" then
		if e.aiT <= 0 then
			e.aiState, e.aiT = "chase", 2.5 + random() * 1.5
			V.ring(e.x, e.z, 5, e.rig.base, 0.25)
		end
		return e.dirX * e.def.leapSpeed, e.dirZ * e.def.leapSpeed
	elseif e.aiT <= 0 and d < 42 then
		e.aiState, e.aiT = "aim", 0.7
		e.dirX, e.dirZ = dx / d, dz / d
		V.teleLine(e.x, e.z, e.dirX, e.dirZ, e.def.leapSpeed * 0.45, e.radius * 2, 0.7)
		return 0, 0
	end
	return dx / d * speed, dz / d * speed
end

-- Keeps roughly this far from the player.
local function holdDistance(dx, dz, d, speed, near, far)
	if d < near then
		return -dx / d * speed, -dz / d * speed
	elseif d > far then
		return dx / d * speed, dz / d * speed
	end
	return 0, 0
end

-- Lobs a bomb at where the player is standing. A red circle shows where it will land.
function EnemyAI.lobber(e, dt, dx, dz, d, speed)
	local def = e.def
	e.aiT -= dt
	if e.aiT <= 0 and d < 56 then
		e.aiT = def.lobEvery
		V.teleCircle(px, pz, def.lobRadius, def.lobTime)
		V.play("shoot", 0.6)
		table.insert(S.badLobs, { sx = e.x, sz = e.z, tx = px, tz = pz, t = 0, dur = def.lobTime, r = def.lobRadius, dmg = def.lobDmg, part = V.acquire("badLob") })
	end
	return holdDistance(dx, dz, d, speed, 30, 46)
end

-- Aims a line for a moment, then fires along it, so sidestepping the line dodges the shot.
function EnemyAI.sniper(e, dt, dx, dz, d, speed)
	local def = e.def
	e.aiT -= dt
	if e.aiState == "aim" then
		if e.aiT <= 0 then
			e.aiState, e.aiT = "chase", def.shootEvery
			fireBullet(e.x, e.z, e.aimAngle, def.bulletSpeed, def.bulletDmg, "sniperBolt")
			V.play("zap", 1.3)
		end
		return 0, 0
	elseif e.aiT <= 0 and d < 72 then
		e.aiState, e.aiT = "aim", 0.95
		e.aimAngle = atan2(dz, dx)
		V.teleLine(e.x, e.z, dx / d, dz / d, 90, 1.8, 0.95)
		return 0, 0
	end
	return holdDistance(dx, dz, d, speed, 34, 54)
end

local function updateBadLobs(dt)
	for i = #S.badLobs, 1, -1 do
		local l = S.badLobs[i]
		l.t += dt
		local k = l.t / l.dur
		if k >= 1 then
			V.ring(l.tx, l.tz, l.r, Color3.fromRGB(255, 110, 40), 0.3)
			V.burst(l.tx, 2, l.tz, Color3.fromRGB(255, 130, 50), l.r)
			V.play("boom")
			local dx, dz = px - l.tx, pz - l.tz
			if dx * dx + dz * dz < l.r * l.r then
				hurtPlayer(l.dmg)
			end
			V.release("badLob", l.part)
			table.remove(S.badLobs, i)
		else
			V.queue(l.part, CFrame.new(l.sx + (l.tx - l.sx) * k, 3 + sin(k * pi) * 18, l.sz + (l.tz - l.sz) * k))
		end
	end
end

-- Beams belong to a boss that may still be alive when a run ends.
local function clearBossBeams()
	for _, e in S.enemies do
		if e.beams then
			for _, b in e.beams do
				b:Destroy()
			end
			e.beams = nil
		end
	end
end

function EnemyAI.mender(e, dt, dx, dz, d, speed)
	local def = e.def
	e.aiT -= dt
	if e.aiT <= 0 then
		e.aiT = def.healEvery
		V.ring(e.x, e.z, def.healRadius, Color3.fromRGB(110, 255, 150), 0.45)
		for _, o in S.enemies do
			if not o.dead and o ~= e and not o.def.boss then
				local ox, oz = o.x - e.x, o.z - e.z
				if ox * ox + oz * oz < def.healRadius * def.healRadius then
					o.hp = math.min(o.maxHp, o.hp + o.maxHp * def.healShare)
				end
			end
		end
	end
	return holdDistance(dx, dz, d, speed, 24, 34)
end

function EnemyAI.summoner(e, dt, dx, dz, d, speed)
	local def = e.def
	e.aiT2 -= dt
	if e.aiT2 <= 0 then
		e.aiT2 = def.summonEvery
		V.ring(e.x, e.z, 12, Color3.fromRGB(190, 110, 255), 0.4)
		V.play("zap", 0.6)
		for i = 1, def.summonCount do
			local a = i / def.summonCount * 2 * pi
			table.insert(S.deferred, { def.summonType, e.x + cos(a) * 6, e.z + sin(a) * 6 })
		end
	end
	return holdDistance(dx, dz, d, speed, 30, 44)
end

function EnemyAI.flee(e, dt, dx, dz, d, speed)
	e.life -= dt
	if e.life <= 0 then
		-- It got away: no kill and no reward.
		e.dead = true
		V.burst(e.x, 2, e.z, Color3.fromRGB(255, 215, 90), 6)
		if S.treasure == e then
			S.treasure = nil
		end
		Hud.banner("The treasure got away...", Color3.fromRGB(200, 190, 170))
		return 0, 0
	end
	local wobble = sin(S.time * 2 + e.id) * 0.5
	local nx, nz = -dx / d, -dz / d
	return (nx - nz * wobble) * speed, (nz + nx * wobble) * speed
end

---------------------------------------------------------------- enemy simulation
local function updateEnemies(dt)
	local en = S.enemies
	local n = #en

	-- Keep the horde from stacking into one point (half the pairs per frame).
	for i = 1 + frame % 2, n, 2 do
		local a = en[i]
		for j = 1, n do
			if j ~= i then
				local b = en[j]
				local dx = a.x - b.x
				if dx > -9 and dx < 9 then
					local dz = a.z - b.z
					if dz > -9 and dz < 9 then
						local min = a.radius + b.radius
						local d2 = dx * dx + dz * dz
						if d2 < min * min and d2 > 0.0001 and not a.def.boss then
							local d = sqrt(d2)
							local push = (min - d) * 0.28
							a.x += dx / d * push
							a.z += dz / d * push
						end
					end
				end
			end
		end
	end

	for i = 1, n do
		local e = en[i]
		if not e.dead then
			local def = e.def
			local dx, dz = px - e.x, pz - e.z
			local d = sqrt(dx * dx + dz * dz) + 0.001

			if d > Config.RecycleRadius and not def.treasure then
				e.x, e.z = ringPoint(Config.SpawnRadius)
				dx, dz = px - e.x, pz - e.z
				d = sqrt(dx * dx + dz * dz) + 0.001
			end

			local mvX, mvZ
			if def.boss then
				if S.time < S.stillUntil then
					mvX, mvZ = 0, 0
				else
					mvX, mvZ = bossMove(e, dt, dx, dz, d)
				end
			else
				local speed = e.speed
				local frozen = S.time < e.frozenUntil
				if frozen then
					speed = 0
				elseif S.time < e.slowUntil then
					speed *= e.slowK
				end
				if def.range then
					e.shootT -= dt
					if d < def.range and e.shootT <= 0 and not frozen then
						e.shootT = def.shootEvery
						local aim = atan2(dz, dx)
						local shots = def.shots or 1
						for si = 1, shots do
							fireBullet(e.x, e.z, aim + (si - (shots + 1) / 2) * (def.spread or 0), def.bulletSpeed, def.bulletDmg, def.bulletKind or "spit")
						end
					end
					if d < def.range * 0.8 then
						speed = 0
					end
				end
				mvX, mvZ = dx / d * speed, dz / d * speed
				if def.ai and not frozen then
					mvX, mvZ = EnemyAI[def.ai](e, dt, dx, dz, d, speed)
				end
			end

			e.x += (mvX + e.kx) * dt
			e.z += (mvZ + e.kz) * dt
			local decay = math.max(0, 1 - 7 * dt)
			e.kx *= decay
			e.kz *= decay

			-- Slide around obstacles (a charging boss smashes through them).
			if e.aiState ~= "charge" then
				local list = obstacles[obKey(e.x, e.z)]
				if list then
					for _, o in list do
						local ox, oz = e.x - o.x, e.z - o.z
						local rr = o.r + e.radius * 0.8
						local od2 = ox * ox + oz * oz
						if od2 < rr * rr then
							local od = sqrt(od2) + 0.001
							local side = (e.id % 2 == 0) and 1 or -1
							e.x = o.x + ox / od * rr - oz / od * side * e.speed * dt * 0.7
							e.z = o.z + oz / od * rr + ox / od * side * e.speed * dt * 0.7
						end
					end
				end
			end
			e.x = math.clamp(e.x, -ARENA, ARENA)
			e.z = math.clamp(e.z, -ARENA, ARENA)

			-- Touch damage.
			local tx, tz = px - e.x, pz - e.z
			local touch = e.radius + 1.7
			if def.dmg > 0 and not e.dead and tx * tx + tz * tz < touch * touch and S.time >= e.touchAt then
				e.touchAt = S.time + 0.6
				hurtPlayer(def.dmg)
			end

			if e.flash > 0 then
				e.flash -= dt
				if e.flash <= 0 and not e.fuse then
					e.rig.parts[1].Color = e.rig.base
				end
			end
			if S.time < e.frozenUntil then
				e.iced = true
				e.rig.parts[1].Color = Color3.fromRGB(150, 225, 255)
			elseif e.iced then
				e.iced = false
				e.rig.parts[1].Color = e.rig.base
			end

			local hop = math.abs(sin(S.time * 7 + e.id)) * def.bob
			local yaw = atan2(-tx, -tz)
			V.placeRig(e.rig, CFrame.new(e.x, hop, e.z) * CFrame.Angles(0, yaw, 0))
		end
	end
end

local function sweepDead()
	local en = S.enemies
	for i = #en, 1, -1 do
		local e = en[i]
		if e.dead then
			V.releaseRig(e.rig)
			en[i] = en[#en]
			en[#en] = nil
		end
	end
end

---------------------------------------------------------------- level-ups
local STAT_LABELS = { { "dmg", "Damage" }, { "count", "Count" }, { "cd", "Cooldown" }, { "radius", "Area" }, { "reach", "Reach" }, { "length", "Length" }, { "pierce", "Pierce" }, { "jumps", "Leaps" } }

local function upgradeText(spec, nextLevel)
	local lines = {}
	for _, pair in STAT_LABELS do
		local list = spec[pair[1]]
		if type(list) == "table" and list[nextLevel] ~= list[nextLevel - 1] then
			table.insert(lines, pair[2] .. " " .. list[nextLevel - 1] .. " > " .. list[nextLevel])
		end
	end
	return table.concat(lines, "\n")
end

local function evolutionReady(id)
	local evo = Config.Evolutions[id]
	local w = S.weapons[id]
	return evo and w and w.level >= Config.MaxLevel and not w.evolved and (S.passives[evo.needs] or 0) >= 1
end

-- Card hints so players can discover which charm evolves which weapon.
local function weaponHint(id)
	if not Config.Evolutions[id] then
		return ""
	end
	return "\nEvolves with " .. Config.Passives[Config.Evolutions[id].needs].name
end

local function charmHint(charmId)
	-- A charm can evolve two weapons; only mention ones this chapter can actually offer.
	local names = {}
	for _, weaponId in Config.AllWeaponOrder do
		local evo = Config.Evolutions[weaponId]
		local spec = Config.Weapons[weaponId]
		if evo and evo.needs == charmId and (S.weapons[weaponId] or not spec.chapter or spec.chapter <= S.chapter) then
			table.insert(names, spec.name)
		end
	end
	return #names > 0 and ("\nEvolves " .. table.concat(names, " or ")) or ""
end

local function rollChoices()
	local pool = {}
	local weaponCount, passiveCount = 0, 0
	for _ in S.weapons do
		weaponCount += 1
	end
	for _ in S.passives do
		passiveCount += 1
	end
	for _, id in Config.AllWeaponOrder do
		local spec = Config.Weapons[id]
		local w = S.weapons[id]
		if not w and spec.chapter and spec.chapter > S.chapter then
			continue
		end
		if w and w.level < Config.MaxLevel then
			table.insert(pool, { kind = "weapon", id = id, name = spec.name, glyph = spec.glyph, color = spec.color,
				icon = spec.icon, tag = "LEVEL " .. (w.level + 1), desc = upgradeText(spec, w.level + 1) .. weaponHint(id), weight = 3 })
		elseif not w and weaponCount < Config.MaxWeapons then
			table.insert(pool, { kind = "weapon", id = id, name = spec.name, glyph = spec.glyph, color = spec.color,
				icon = spec.icon, tag = spec.chapter and "CHAPTER ABILITY" or "NEW WEAPON", desc = spec.desc .. weaponHint(id), weight = spec.chapter and 3 or 2 })
		end
	end
	for _, id in Config.PassiveOrder do
		local spec = Config.Passives[id]
		local lvl = S.passives[id]
		if lvl and lvl < Config.MaxLevel then
			table.insert(pool, { kind = "passive", id = id, name = spec.name, glyph = spec.glyph, color = spec.color,
				icon = spec.icon, tag = "LEVEL " .. (lvl + 1), desc = spec.desc .. charmHint(id), weight = 2 })
		elseif not lvl and passiveCount < Config.MaxPassives then
			table.insert(pool, { kind = "passive", id = id, name = spec.name, glyph = spec.glyph, color = spec.color,
				icon = spec.icon, tag = "NEW CHARM", desc = spec.desc .. charmHint(id), weight = 1 })
		end
	end

	local choices = {}
	-- Ready evolutions always take a card.
	for _, id in Config.AllWeaponOrder do
		if #choices < 3 and evolutionReady(id) then
			local evo = Config.Evolutions[id]
			table.insert(choices, { kind = "evolve", id = id, name = evo.name, glyph = evo.glyph, color = evo.color,
				icon = evo.icon, tag = "EVOLUTION!", desc = Config.Weapons[id].name .. " + " .. Config.Passives[evo.needs].name .. "\n" .. evo.desc })
		end
	end
	while #choices < 3 and #pool > 0 do
		local total = 0
		for _, c in pool do
			total += c.weight
		end
		local roll = random() * total
		for i, c in pool do
			roll -= c.weight
			if roll <= 0 then
				table.insert(choices, c)
				table.remove(pool, i)
				break
			end
		end
	end
	if #choices < 3 then
		for _, id in { "broth", "shard" } do
			if #choices < 3 then
				local spec = Config.Fallbacks[id]
				table.insert(choices, { kind = "fallback", id = id, name = spec.name, glyph = spec.glyph, color = spec.color, icon = spec.icon, tag = "BONUS", desc = spec.desc })
			end
		end
	end
	return choices
end

local function buildSlots()
	local weapons, passives = {}, {}
	for _, id in Config.AllWeaponOrder do
		local w = S.weapons[id]
		if w then
			local spec = w.evolved and Config.Evolutions[id] or Config.Weapons[id]
			table.insert(weapons, { color = spec.color, glyph = spec.glyph, icon = spec.icon, level = w.level, evolved = w.evolved })
		end
	end
	for _, id in Config.PassiveOrder do
		local lvl = S.passives[id]
		if lvl then
			local spec = Config.Passives[id]
			table.insert(passives, { color = spec.color, glyph = spec.glyph, icon = spec.icon, level = lvl })
		end
	end
	return weapons, passives
end

local function refreshSlots()
	Hud.setSlots(buildSlots())
end

local function setPhase(p)
	phase = p
	setFrozen(p ~= "play")
	Hud.setPhase(p)
	Lobby.setVisible(p == "menu")
	if p == "menu" then
		V.music("lobby")
	elseif p == "play" then
		V.music("battle")
	elseif p == "end" then
		V.music(nil)
	end
end

local choices
local function openPick()
	local title = "LEVEL UP!"
	if S.chestPicks > 0 then
		title = "LANTERN CHEST!"
	end
	choices = rollChoices()
	if choices[1] and choices[1].kind == "evolve" then
		title = "EVOLUTION READY!"
	end
	S.pickTitle = title
	Hud.showPick(title, choices, S.rerolls)
	setPhase("pick")
	V.play("level")
end

local function rerollChoices()
	if phase ~= "pick" or S.rerolls < 1 then
		return
	end
	S.rerolls -= 1
	choices = rollChoices()
	Hud.showPick(S.pickTitle, choices, S.rerolls)
	V.play("click")
end

local function applyChoice(i)
	if phase ~= "pick" or not choices or not choices[i] then
		return
	end
	local c = choices[i]
	choices = nil
	if c.kind == "evolve" then
		local w = S.weapons[c.id]
		w.evolved = true
		w.timer = 0
		if c.id == "orbit" and w.orbs then
			-- Swap the small wisps for the evolved ones; orbit rebuilds them next step.
			for _, o in w.orbs do
				V.release(w.orbKind or "wisp", o)
			end
			w.orbs = {}
		end
		V.ring(px, pz, 34, c.color, 0.6)
		V.play("boss")
		addShake(1.6)
		Hud.banner(c.name .. " AWAKENS", c.color)
	elseif c.kind == "weapon" then
		local w = S.weapons[c.id]
		if w then
			w.level += 1
		else
			S.weapons[c.id] = { level = 1, timer = 0 }
		end
	elseif c.kind == "passive" then
		S.passives[c.id] = (S.passives[c.id] or 0) + 1
	elseif c.id == "broth" then
		S.hp = math.min(S.maxHp, S.hp + S.maxHp * 0.3)
	else
		S.shards += 1
	end
	recomputeStats()
	refreshSlots()
	V.play("click")
	if S.chestPicks > 0 then
		S.chestPicks -= 1
	else
		S.pendingPicks -= 1
	end
	if S.chestPicks > 0 or S.pendingPicks > 0 then
		openPick()
	else
		setPhase("play")
	end
end

local function addXp(amount)
	if noXp then
		return
	end
	S.xp += amount * S.xpMul
	while S.xp >= S.xpNext do
		S.xp -= S.xpNext
		S.level += 1
		S.xpNext = Config.XpToNext(S.level)
		S.pendingPicks += 1
		V.ring(px, pz, 16, Color3.fromRGB(120, 225, 255), 0.45)
	end
end

---------------------------------------------------------------- pickups update
local function collect(p)
	if p.value then
		S.gemCount -= 1
		addXp(p.value)
		-- Quick pickups climb in pitch, so sweeping a trail of gems sounds rewarding.
		S.gemStreak = S.time - (S.gemAt or -9) < 0.7 and (S.gemStreak or 0) + 1 or 0
		S.gemAt = S.time
		V.play("pick", 1 + math.min(S.gemStreak, 18) * 0.035)
	elseif p.kind == "heal" then
		S.hp = math.min(S.maxHp, S.hp + S.maxHp * 0.3)
		V.burst(px, 3, pz, Color3.fromRGB(255, 120, 130), 8)
	elseif p.kind == "magnet" then
		for _, o in S.pickups do
			if o.value then
				o.pull = true
			end
		end
		V.ring(px, pz, 40, Color3.fromRGB(110, 255, 225), 0.5)
	elseif p.kind == "flare" then
		V.ring(px, pz, 70, Color3.fromRGB(255, 255, 200), 0.6)
		V.play("boss")
		addShake(2)
		for _, e in S.enemies do
			if not e.dead and not e.def.boss and not e.def.elite then
				local dx, dz = e.x - px, e.z - pz
				if dx * dx + dz * dz < 4900 then
					killEnemy(e)
				end
			end
		end
	elseif p.kind == "chest" then
		S.chestPicks += noXp and 0 or 1
		V.ring(px, pz, 20, Color3.fromRGB(255, 200, 70), 0.5)
		V.play("chest")
	end
end

local function updatePickups(dt)
	local list = S.pickups
	local range = Config.Player.PickupRange * S.stats.pickup
	local i = #list
	while i >= 1 do
		local p = list[i]
		local dx, dz = px - p.x, pz - p.z
		local d2 = dx * dx + dz * dz
		if not p.pull and d2 < range * range then
			p.pull = true
		end
		local taken = false
		if p.pull then
			p.pullSpeed += 90 * dt
			local d = sqrt(d2) + 0.001
			local step = p.pullSpeed * dt
			if d <= 2.6 + step then
				taken = true
			else
				p.x += dx / d * step
				p.z += dz / d * step
				V.placePickup(p.part, p.kind, p.x, p.y, p.z)
			end
		end
		if taken then
			V.release(p.kind, p.part)
			-- A flare or magnet can change the list, so remove this entry first.
			list[i] = list[#list]
			list[#list] = nil
			collect(p)
		end
		i -= 1
		if i > #list then
			i = #list
		end
	end
end

---------------------------------------------------------------- timeline
local function runEvent(ev)
	if ev.kind == "boss" then
		local x, z = ringPoint(58)
		-- The last boss in a chapter's list is its final boss, whenever it arrives.
		local typeName
		if ev.final then
			typeName = S.bosses[#S.bosses]
		else
			S.bossIdx += 1
			typeName = S.bossIdx < #S.bosses and S.bosses[S.bossIdx] or ev.type
		end
		local e = spawnEnemy(typeName, x, z)
		-- A boss already on the health bar stays there until it dies.
		if not S.boss or S.boss.dead then
			S.boss = e
		end
		Hud.banner((e.def.final and "FINAL BOSS: " or "!! ") .. e.def.name .. (e.def.final and "" or " !!"), Color3.fromRGB(255, 110, 110))
		V.play("boss")
		addShake(1.8)
	elseif ev.kind == "treasure" then
		local x, z = ringPoint(46)
		S.treasure = spawnEnemy("Gilded", x, z)
		Hud.banner("A Gilded Wisp! Catch it!", Color3.fromRGB(255, 215, 90))
		V.play("chest")
	elseif ev.kind == "elite" then
		spawnAtEdge("Elite")
		Hud.banner("An elite shade approaches", Color3.fromRGB(205, 150, 255))
		V.play("slam")
	elseif ev.kind == "ring" then
		Hud.banner("They surround you!", Color3.fromRGB(255, 180, 90))
		for i = 1, ev.count do
			local a = i / ev.count * 2 * pi
			spawnEnemy(ev.type, math.clamp(px + cos(a) * 52, -ARENA, ARENA), math.clamp(pz + sin(a) * 52, -ARENA, ARENA))
		end
	end
end

local function updateSpawns(dt)
	for _, ev in Config.Events do
		if not S.eventsDone[ev] and S.time >= (ev.final and S.finalBossAt or ev.at) then
			S.eventsDone[ev] = true
			runEvent(ev)
		end
	end
	-- Past the normal end of a run, Endless Night keeps sending bosses and swarms.
	if S.endless and S.time >= S.nextEndless then
		S.nextEndless = S.time + 75
		local bosses = S.bosses
		runEvent({ kind = "boss", type = bosses[random(1, #bosses)] })
		runEvent({ kind = "ring", type = random() < 0.5 and "Tick" or "Hound", count = 24 })
	end
	-- Waves that end at the normal finish keep running in Endless Night.
	local waveTime = S.endless and math.min(S.time, Config.RunLength - 1) or S.time
	for i, w in Config.Waves do
		-- Later chapters bring waves in sooner, but every run gets a calm first minute.
		local start = w.early and math.max(60, w.start - (S.chapter - 1) * 25) or w.start
		if waveTime >= start and waveTime < w.stop and S.chapter >= (w.minChapter or 1) then
			S.waveT[i] = (S.waveT[i] or 0) - dt
			if S.waveT[i] <= 0 then
				S.waveT[i] = w.every / ramped(S.spawnMul)
				for _ = 1, w.batch do
					spawnAtEdge(w.type)
				end
			end
		end
	end
end

---------------------------------------------------------------- run lifecycle
local altarFill
local function clearAltar()
	if S and S.altar then
		V.release("altar", S.altar.part)
		S.altar = nil
	end
	if altarFill then
		altarFill.CFrame = V.FAR
	end
end

-- Everything the chapter abilities, ranged enemies and relics have out in the world.
local function clearExtras()
	for _, z in S.zones do
		V.release("spore", z.part)
	end
	table.clear(S.zones)
	for _, h in S.homers do
		V.release("skullShot", h.part)
	end
	table.clear(S.homers)
	for _, l in S.badLobs do
		V.release("badLob", l.part)
	end
	table.clear(S.badLobs)
	table.clear(S.strikes)
	for _, z in S.badZones do
		V.release("badSpore", z.part)
	end
	table.clear(S.badZones)
	clearBossBeams()
	if S.pet then
		V.release("spiritPet", S.pet)
		S.pet = nil
	end
	local beam = S.weapons.beam
	if beam and beam.parts then
		for _, b in beam.parts do
			b.outer:Destroy()
			b.inner:Destroy()
		end
		beam.parts = nil
	end
end

local function cleanupRun()
	if not S then
		return
	end
	clearAltar()
	clearExtras()
	for _, e in S.enemies do
		V.releaseRig(e.rig)
	end
	for _, s in S.shots do
		V.release(s.kind, s.part)
	end
	for _, p in S.tarPools do
		V.release("tarPool", p.part)
	end
	for _, l in S.lobs do
		V.release("lob", l.part)
	end
	for _, b in S.bullets do
		V.release(b.kind, b.part)
	end
	for _, p in S.pickups do
		V.release(p.kind, p.part)
	end
	local orbit = S.weapons.orbit
	if orbit and orbit.orbs then
		for _, o in orbit.orbs do
			V.release(orbit.orbKind or "wisp", o)
		end
	end
	local ward = S.weapons.ward
	if ward and ward.disc then
		ward.disc:Destroy()
	end
	S = nil
end

local function endRun(won)
	if phase == "end" then
		return
	end
	-- The final build, shown as a row of icons.
	local slots, passiveSlots = buildSlots()
	for _, p in passiveSlots do
		table.insert(slots, p)
	end
	local evolutions = 0
	for _, w in S.weapons do
		if w.evolved then
			evolutions += 1
		end
	end
	clearAltar()
	local t = math.floor(S.time)
	local previousBest = Lobby.getBest(S.chapter)
	-- The line under the title: best streak and the weapon that did the most.
	local topId, topDamage = nil, 0
	for id in S.weapons do
		if (S.dmgBy[id] or 0) > topDamage then
			topId, topDamage = id, S.dmgBy[id]
		end
	end
	local summary = "Best streak: " .. S.bestStreak
	if topId then
		local spec = S.weapons[topId].evolved and Config.Evolutions[topId] or Config.Weapons[topId]
		summary ..= "     Top weapon: " .. spec.name .. " (" .. math.floor(topDamage / math.max(S.dealt, 1) * 100 + 0.5) .. "%)"
	end
	Hud.showEnd(
		won,
		summary,
		{ seconds = t, level = S.level, kills = S.kills, newBest = previousBest ~= nil and t > previousBest },
		slots
	)
	local trialDef = S.relicTrial and Config.Relics[S.relic]
	Hud.setEndOffer(trialDef and S.relic or nil, trialDef and trialDef.name or nil)
	-- The server decides the payout.
	local seconds, kills, treasures = S.time, S.kills, S.treasures
	local runStats = { bosses = S.counts.bosses, altars = S.counts.altars, flares = S.counts.flares, dashes = S.counts.dashes, streak = S.bestStreak }
	task.spawn(function()
		local ok, res = pcall(ApiRemote.InvokeServer, ApiRemote, "FinishRun", seconds, kills, evolutions, won, treasures, runStats)
		if ok and res and res.ok then
			Lobby.applyResult(res)
			local news = res.unlockedEndless and "Endless Night unlocked! Find it in Run Setup." or (res.unlockedChapter and ("New chapter unlocked: " .. res.unlockedChapter) or nil)
			Hud.setEndRewards(res.gold, news)
		else
			Hud.setEndRewards(nil)
		end
	end)
	Hud.setBoss(nil)
	setPhase("end")
	clearExtras()
	for _, p in S.tarPools do
		V.release("tarPool", p.part)
	end
	table.clear(S.tarPools)
	if won then
		V.play("level")
		for _, e in S.enemies do
			if not e.dead then
				V.burst(e.x, 2, e.z, Color3.fromRGB(255, 230, 170), 4)
				e.dead = true
			end
		end
	end
end

-- Each chapter has its own light. Passing nil restores the lobby's look.
local defaultLook = { clock = Lighting.ClockTime, brightness = Lighting.Brightness }
local colorEffect = Lighting:FindFirstChildOfClass("ColorCorrectionEffect")
if colorEffect then
	defaultLook.tint = colorEffect.TintColor
end

local function applyLook(ch)
	local look = ch or defaultLook
	Lighting.ClockTime = look.clock
	Lighting.Brightness = look.brightness
	if colorEffect and look.tint then
		colorEffect.TintColor = look.tint
	end
	V.setFlyColor(look.fly or Color3.fromRGB(255, 225, 130))
end

-- Nearest open ground to the chapter's start point, clear of trees, ponds and graves.
findSpawn = function(target)
	for radius = 0, 80, 4 do
		local steps = math.max(1, radius)
		for i = 1, steps do
			local a = i / steps * 2 * pi
			local x, z = target.X + cos(a) * radius, target.Y + sin(a) * radius
			local blocked = false
			for _, o in obstacles[obKey(x, z)] or {} do
				local dx, dz = x - o.x, z - o.z
				if dx * dx + dz * dz < (o.r + 6) ^ 2 then
					blocked = true
					break
				end
			end
			if not blocked then
				return Vector3.new(x, 4, z)
			end
		end
	end
	return Vector3.new(target.X, 4, target.Y)
end

local tippedChapters = {} -- The "new ability" tip shows once per chapter each session.

local function modValue(mods, key)
	local value = 1
	for id in mods or {} do
		local m = Meta.Modifiers[id]
		value *= m and m[key] or 1
	end
	return value
end

local function startRun(params)
	params = params or {}
	cleanupRun()
	local ch = Meta.Chapters[params.chapter or 1]
	local boosts = params.boosts or {}
	S = {
		chapter = params.chapter or 1,
		finalBossAt = ch.finalBossAt,
		relicTrial = params.relicTrial == true,
		hpMul = ch.hp, dmgMul = ch.dmg, spawnMul = ch.spawn * modValue(params.mods, "spawnMul"), bosses = ch.bosses, bossIdx = 0,
		classDef = Meta.Classes[params.class or "lantern"] or Meta.Classes.lantern,
		maxHpMul = modValue(params.mods, "hpMul"), enemySpeed = modValue(params.mods, "enemySpeed"), xpMul = modValue(params.mods, "xpMul"),
		endless = params.endless == true, nextEndless = Config.RunLength + 5,
		keeper = Meta.keeperStats(params.upgrades or {}),
		revives = boosts.secondflame and 1 or 0, rerolls = boosts.reroll and 3 or 0,
		time = 0, kills = 0, level = 1, xp = 0, xpNext = Config.XpToNext(1),
		hp = Config.Player.MaxHp, maxHp = Config.Player.MaxHp, iframe = 0,
		weapons = { [params.weapon or "ember"] = { level = 1, timer = 0 } }, passives = {}, shards = 0,
		enemies = {}, shots = {}, lobs = {}, bullets = {}, pickups = {}, tarPools = {}, gemCount = 0,
		waveT = {}, eventsDone = {}, nextId = 0,
		pendingPicks = boosts.headstart and 2 or 0, chestPicks = 0, boss = nil, dealt = 0, dmgBy = {},
		deferred = {}, treasures = 0, treasure = nil, altar = nil, nextAltar = Config.Altar.first,
		streak = 0, streakT = 0, streakStep = 1, bestStreak = 0, frenzyUntil = 0,
		charge = 0, dashCd = 0, dashT = 0, dashX = 0, dashZ = 0, dashHits = {},
		counts = { bosses = 0, altars = 0, flares = 0, dashes = 0 }, badZones = {},
		zones = {}, homers = {}, strikes = {}, badLobs = {}, relic = params.relic, relicCd = 0, stillUntil = 0, spiritT = 0, pet = nil, meteorsLeft = 0, meteorT = 0,
	}
	S.dashMul = S.classDef.dashMul or 1
	S.flareMul = S.classDef.flareMul or 1
	recomputeStats()
	S.hp = S.maxHp
	refreshSlots()
	Hud.setBoss(nil)
	Hud.setRelic(S.relic and Config.Relics[S.relic])
	if hrp then
		hrp.Anchored = false
		local spawnAt = findSpawn(ch.spawnAt)
		hrp.CFrame = CFrame.new(spawnAt)
		hrp.AssemblyLinearVelocity = Vector3.zero
		px, pz = spawnAt.X, spawnAt.Z
	end
	applyLook(ch)
	camPos = nil
	setPhase("play")
	V.play("click")
	Hud.banner(S.endless and "The Endless Night: there is no dawn" or (ch.name .. ": survive until dawn"))
	local profile = Lobby.getProfile()
	local chapterAbility = Config.Weapons[Config.ChapterWeapons[S.chapter]]
	if S.chapter > 1 and chapterAbility and not tippedChapters[S.chapter] then
		tippedChapters[S.chapter] = true
		Hud.tip("New ability in this chapter: " .. chapterAbility.name .. ". Look for it on your level-up cards!\nWatch out: enemies here hit harder, and more of them shoot.")
	elseif profile and profile.runs <= 1 then
		local move = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled and "Drag the left side of the screen to move." or "Move with WASD or the arrow keys."
		Hud.tip(move .. " Your weapons fire on their own.\nCollect gems to level up, and survive for 8 minutes.")
	end
end

local function backToLobby()
	cleanupRun()
	choices = nil
	applyLook(nil)
	camPos = nil
	setPhase("menu")
end

---------------------------------------------------------------- abilities
local function tryDash()
	if phase ~= "play" or not S or S.dashCd > 0 or not hrp then
		return
	end
	local dir = humanoid and humanoid.MoveDirection or Vector3.zero
	if dir.Magnitude < 0.1 then
		dir = hrp.CFrame.LookVector
	end
	dir = Vector3.new(dir.X, 0, dir.Z)
	if dir.Magnitude < 0.01 then
		return
	end
	dir = dir.Unit
	S.dashX, S.dashZ = dir.X, dir.Z
	S.dashT = Config.Dash.time
	S.dashCd = Config.Dash.cooldown * S.dashMul
	S.counts.dashes += 1
	S.iframe = math.max(S.iframe, Config.Dash.invincible)
	table.clear(S.dashHits)
	V.ring(px, pz, 7, Color3.fromRGB(255, 200, 110), 0.25)
	V.play("shoot", 0.75)
end

local function updateDash(dt)
	S.dashCd = math.max(0, S.dashCd - dt)
	if S.dashT <= 0 then
		return
	end
	S.dashT -= dt
	local cfg = Config.Dash
	local nx = math.clamp(px + S.dashX * cfg.speed * dt, -ARENA, ARENA)
	local nz = math.clamp(pz + S.dashZ * cfg.speed * dt, -ARENA, ARENA)
	for _, o in obstacles[obKey(nx, nz)] or {} do
		-- Slide around anything in the way rather than losing the dash.
		local ox, oz = nx - o.x, nz - o.z
		local clear = o.r + 2
		if ox * ox + oz * oz < clear * clear then
			local od = sqrt(ox * ox + oz * oz) + 0.001
			nx, nz = o.x + ox / od * clear, o.z + oz / od * clear
		end
	end
	hrp.CFrame += Vector3.new(nx - px, 0, nz - pz)
	px, pz = nx, nz
	V.burst(px, 2.5, pz, Color3.fromRGB(255, 190, 90), 3)
	source = "dash"
	for _, e in S.enemies do
		if not e.dead and not S.dashHits[e] then
			local dx, dz = e.x - px, e.z - pz
			local r = cfg.hitRadius + e.radius
			if dx * dx + dz * dz < r * r then
				S.dashHits[e] = true
				hurt(e, cfg.dmg, S.dashZ * 18, -S.dashX * 18, Color3.fromRGB(255, 200, 110))
			end
		end
	end
end

---------------------------------------------------------------- relics (Robux abilities)
local function tryRelic()
	if phase ~= "play" or not S or not S.relic or S.relicCd > 0 then
		return
	end
	local cfg = Config.Relics[S.relic]
	S.relicCd = cfg.cooldown
	source = "relic"
	if S.relic == "starfall" then
		S.meteorsLeft = cfg.meteors
		S.meteorT = 0
		Hud.banner("STARFALL!", cfg.color)
		V.play("boss")
	elseif S.relic == "stillhour" then
		S.stillUntil = S.time + cfg.duration
		for _, e in S.enemies do
			if not e.dead and not e.def.boss then
				e.frozenUntil = math.max(e.frozenUntil, S.time + cfg.duration)
			end
		end
		for _, b in S.bullets do
			V.release(b.kind, b.part)
		end
		table.clear(S.bullets)
		V.ring(px, pz, 70, cfg.color, 0.6)
		Hud.banner("TIME STOPS", cfg.color)
		V.play("slam")
		addShake(1)
	elseif S.relic == "spirit" then
		local start = random() * 2 * pi
		for i = 1, cfg.surgeShots do
			spawnBolt(start + i / cfg.surgeShots * 2 * pi, 60, 55, cfg.surgeDmg, 2, "spiritBolt", cfg.color, nil, "relic")
		end
		V.ring(px, pz, 22, cfg.color, 0.35)
		Hud.banner("SPIRIT SURGE!", cfg.color)
		V.play("chest")
	end
end

local function updateRelic(dt)
	if not S.relic then
		return
	end
	local cfg = Config.Relics[S.relic]
	S.relicCd = math.max(0, S.relicCd - dt)
	if S.relic == "starfall" and S.meteorsLeft > 0 then
		S.meteorT -= dt
		if S.meteorT <= 0 then
			S.meteorT = 0.18
			S.meteorsLeft -= 1
			local target = randomEnemy(60)
			local x, z
			if target then
				x, z = target.x, target.z
			else
				local a = random() * 2 * pi
				x, z = px + cos(a) * 25, pz + sin(a) * 25
			end
			V.teleCircle(x, z, cfg.radius, 0.35, cfg.color)
			table.insert(S.strikes, { x = x, z = z, t = 0.35, r = cfg.radius, dmg = cfg.dmg + cfg.dmgPerLevel * S.level, color = cfg.color, stun = 0, src = "relic", height = 30 })
		end
	elseif S.relic == "spirit" then
		-- The spirit drifts around the player and shoots at the nearest foe.
		S.pet = S.pet or V.acquire("spiritPet")
		local a = S.time * 1.6
		V.queue(S.pet, CFrame.new(px + cos(a) * 6, 5 + sin(S.time * 3) * 0.5, pz + sin(a) * 6))
		S.spiritT -= dt
		if S.spiritT <= 0 then
			local target = nearestEnemy(50)
			if target then
				S.spiritT = cfg.shootEvery
				spawnBolt(atan2(target.z - pz, target.x - px), 66, 55, cfg.dmg + cfg.dmgPerLevel * S.level, 0, "spiritBolt", cfg.color, nil, "relic")
			end
		end
	end
end

local function tryFlare()
	if phase ~= "play" or not S or S.charge < 1 then
		return
	end
	S.charge = 0
	S.counts.flares += 1
	local cfg = Config.Flare
	local color = Color3.fromRGB(255, 200, 90)
	V.ring(px, pz, cfg.radius, color, 0.55)
	V.ring(px, pz, cfg.radius * 0.5, Color3.fromRGB(255, 245, 210), 0.3)
	V.play("boss")
	addShake(2.4)
	slowmoLeft = math.max(slowmoLeft, 0.35)
	Hud.banner("LANTERN FLARE!", color)
	S.iframe = math.max(S.iframe, 1)
	source = "flare"
	local dmg = cfg.dmg + cfg.dmgPerLevel * S.level
	for _, e in S.enemies do
		if not e.dead then
			local dx, dz = e.x - px, e.z - pz
			local d = sqrt(dx * dx + dz * dz) + 0.01
			if d < cfg.radius + e.radius then
				if not e.def.boss then
					e.frozenUntil = S.time + cfg.freeze
				end
				hurt(e, dmg, dx / d * 40, dz / d * 40, color)
			end
		end
	end
end

---------------------------------------------------------------- altars
local function altarReward(a)
	S.counts.altars += 1
	local cyan = Color3.fromRGB(120, 225, 255)
	local roll = random(1, 4)
	if roll == 1 then
		S.hp = math.min(S.maxHp, S.hp + S.maxHp * 0.4)
		V.burst(px, 3, pz, Color3.fromRGB(255, 120, 130), 8)
		Hud.banner("Altar of Life: healed!", cyan)
	elseif roll == 2 then
		S.frenzyUntil = S.time + 10
		Hud.banner("Altar of Fury: FRENZY!", cyan)
	elseif roll == 3 then
		dropPickup("chest", a.x, a.z)
		Hud.banner("Altar of Plenty: a chest!", cyan)
	else
		S.charge = math.min(1, S.charge + 0.5)
		Hud.banner("Altar of Light: Flare charged!", cyan)
	end
	V.ring(a.x, a.z, 24, cyan, 0.5)
	V.play("chest")
end

local function updateAltar(dt)
	local cfg = Config.Altar
	if not S.altar then
		if S.time >= S.nextAltar then
			S.nextAltar = S.time + cfg.every
			local a = random() * 2 * pi
			local limit = ARENA - 14
			local spot = findSpawn(Vector2.new(math.clamp(px + cos(a) * cfg.distance, -limit, limit), math.clamp(pz + sin(a) * cfg.distance, -limit, limit)))
			local part = V.acquire("altar")
			V.queue(part, CFrame.new(spot.X, 0, spot.Z))
			S.altar = { x = spot.X, z = spot.Z, part = part, life = cfg.life, charge = 0 }
		end
		return
	end
	local a = S.altar
	a.life -= dt
	local dx, dz = px - a.x, pz - a.z
	if dx * dx + dz * dz < cfg.radius * cfg.radius then
		a.charge += dt
	else
		a.charge = math.max(0, a.charge - dt * 0.4)
	end
	if a.charge >= cfg.charge then
		altarReward(a)
		clearAltar()
	elseif a.life <= 0 then
		clearAltar()
	else
		-- The circle fills from the middle as the player stands in it.
		local k = a.charge / cfg.charge
		local size = math.max(0.1, k * cfg.radius * 2)
		altarFill.Size = Vector3.new(0.3, size, size)
		altarFill.CFrame = CFrame.new(a.x, 0.42, a.z) * V.UP
	end
end

---------------------------------------------------------------- pause menu
local function buildPauseData()
	local rows = {}
	local total = math.max(S.dealt, 1)
	for _, id in Config.AllWeaponOrder do
		local w = S.weapons[id]
		if w then
			local spec = w.evolved and Config.Evolutions[id] or Config.Weapons[id]
			local evo = Config.Evolutions[id]
			local note
			if not evo then
				note = "Level " .. w.level .. "  -  chapter ability"
			elseif w.evolved then
				note = "Evolved"
			else
				local charm = Config.Passives[evo.needs].name
				if w.level >= Config.MaxLevel then
					note = "Max level  -  " .. ((S.passives[evo.needs] or 0) >= 1 and "evolution ready at your next level-up" or ("get " .. charm .. " to evolve"))
				else
					note = "Level " .. w.level .. "  -  evolves at level " .. Config.MaxLevel .. " with " .. charm
				end
			end
			table.insert(rows, { icon = spec.icon, color = spec.color, name = spec.name, note = note, share = (S.dmgBy[id] or 0) / total })
		end
	end
	if S.relic then
		local relic = Config.Relics[S.relic]
		table.insert(rows, { icon = relic.icon, color = relic.color, name = relic.name, note = "Relic", share = (S.dmgBy.relic or 0) / total })
	end
	local other = (S.dmgBy.dash or 0) + (S.dmgBy.flare or 0) + (S.dmgBy.tick or 0)
	if other > 0 and #rows < 5 then
		table.insert(rows, { color = Color3.fromRGB(255, 200, 110), name = "Dash, Flare and blasts", note = "", share = other / total })
	end
	local _, passives = buildSlots()
	return rows, passives, string.format("Kills %d     Best streak %d     Level %d     Treasures %d", S.kills, S.bestStreak, S.level, S.treasures)
end

local function togglePause()
	if phase == "play" and S then
		Hud.showPause(buildPauseData())
		setPhase("paused")
		V.play("click")
	elseif phase == "paused" then
		setPhase("play")
		V.play("click")
	end
end

---------------------------------------------------------------- arrows to things off screen
local chestTarget
local function updateArrows()
	if phase ~= "play" or not S then
		Hud.setArrows(nil)
		return
	end
	if frame % 8 == 0 then
		chestTarget = nil
		local best = math.huge
		for _, p in S.pickups do
			if p.kind == "chest" then
				local dx, dz = p.x - px, p.z - pz
				local d = dx * dx + dz * dz
				if d < best then
					best, chestTarget = d, p
				end
			end
		end
	end
	local list = {}
	if S.boss and not S.boss.dead then
		table.insert(list, { x = S.boss.x, z = S.boss.z, color = Color3.fromRGB(255, 80, 90) })
	end
	if S.treasure and not S.treasure.dead then
		table.insert(list, { x = S.treasure.x, z = S.treasure.z, color = Color3.fromRGB(255, 205, 60) })
	end
	if S.altar then
		table.insert(list, { x = S.altar.x, z = S.altar.z, color = Color3.fromRGB(110, 215, 255) })
	end
	if chestTarget then
		table.insert(list, { x = chestTarget.x, z = chestTarget.z, color = Color3.fromRGB(255, 165, 70) })
	end
	Hud.setArrows(list)
end

local function step(dt)
	frame += 1
	px, pz = hrp.Position.X, hrp.Position.Z
	updateDash(dt)
	for _, d in S.deferred do
		spawnEnemy(d[1], d[2], d[3])
	end
	table.clear(S.deferred)
	if S.streak > 0 then
		S.streakT -= dt
		if S.streakT <= 0 then
			S.streak = 0
			S.streakStep = 1
		end
	end
	updateRelic(dt)
	updateZones(dt)
	updateStrikes(dt)
	updateHomers(dt)
	updateBadLobs(dt)
	updateBadZones(dt)
	S.time += dt
	S.iframe = math.max(0, S.iframe - dt)
	if S.stats.regen > 0 then
		S.hp = math.min(S.maxHp, S.hp + S.stats.regen * dt)
	end

	updateSpawns(dt)
	local frenzy = S.time < S.frenzyUntil
	local weaponDt = frenzy and dt * Config.Streak.frenzyRate or dt
	for id, w in S.weapons do
		source = id
		WeaponUpdate[id](w, weaponDt)
	end
	source = "ember"
	updateShots(dt)
	updateAltar(dt)
	updateTarPools(dt)
	updateEnemies(dt)
	updateBullets(dt)
	updatePickups(dt)

	Hud.setHp(S.hp, S.maxHp)
	Hud.setXp(S.level, S.xp, S.xpNext)
	Hud.setTimer(S.endless and S.time or (Config.RunLength - S.time))
	Hud.setKills(S.kills)
	Hud.setAbilities(1 - S.dashCd / (Config.Dash.cooldown * S.dashMul), S.charge, S.relic and (1 - S.relicCd / Config.Relics[S.relic].cooldown) or nil)
	Hud.setStreak(S.streak, S.streakT / Config.StreakWindow(S.streak), frenzy)
	if S.boss then
		Hud.setBoss(S.boss.def.name, S.boss.hp / S.boss.maxHp)
	end

	if S.hp <= 0 and S.revives > 0 then
		-- Second Flame: back to half health, with a blast to clear some space.
		S.revives -= 1
		S.hp = S.maxHp * 0.5
		S.iframe = 2
		V.ring(px, pz, 34, Color3.fromRGB(255, 170, 90), 0.6)
		V.play("level")
		Hud.banner("The flame returns!", Color3.fromRGB(255, 170, 90))
		for _, e in S.enemies do
			if not e.dead and not e.def.boss then
				local dx, dz = e.x - px, e.z - pz
				if dx * dx + dz * dz < 34 * 34 then
					killEnemy(e)
				end
			end
		end
		Hud.setHp(S.hp, S.maxHp)
	elseif S.hp <= 0 then
		S.hp = 0
		Hud.setHp(0, S.maxHp)
		endRun(false)
	elseif S.time >= Config.RunLength and not S.endless then
		endRun(true)
	elseif S.pendingPicks > 0 or S.chestPicks > 0 then
		openPick()
	end
end

---------------------------------------------------------------- camera + lantern light
local lantern, lanternGlow, lanternHalo, aura
local function initLantern()
	lantern = V.make("Ball", Vector3.one * 1.1, Color3.fromRGB(255, 225, 150), true)
	lantern.Name = "PlayerLantern"
	lanternHalo = V.make("Ball", Vector3.one * 2.2, Color3.fromRGB(255, 165, 50), true)
	lanternHalo.Name = "PlayerLanternHalo"
	lanternHalo.Transparency = 0.65
	-- A pool of lantern light on the ground, so the player is easy to find in a crowd.
	aura = V.make("Cyl", Vector3.new(0.1, 13, 13), Color3.fromRGB(255, 180, 80), true)
	aura.Name = "PlayerAura"
	aura.Transparency = 0.93
	altarFill = V.make("Cyl", Vector3.new(0.3, 1, 1), Color3.fromRGB(170, 240, 255), true)
	altarFill.Name = "AltarFill"
	altarFill.Transparency = 0.45
	lanternGlow = Instance.new("PointLight")
	lanternGlow.Range = 26
	lanternGlow.Brightness = 1.6
	lanternGlow.Color = Color3.fromRGB(255, 196, 120)
	lanternGlow.Parent = lantern
end

local function updateCamera(dt)
	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Scriptable
	cam.FieldOfView = Config.Camera.Fov
	local target
	if phase == "menu" and not S then
		local a = os.clock() * 0.08
		target = Vector3.new(cos(a) * 18, 0, sin(a) * 18)
	elseif hrp then
		target = Vector3.new(hrp.Position.X, 0, hrp.Position.Z)
	else
		return
	end
	camPos = camPos and camPos:Lerp(target, math.min(1, dt * 10)) or target
	local shake = Vector3.zero
	if shakeAmount > 0.01 then
		shake = Vector3.new(random() - 0.5, 0, random() - 0.5) * shakeAmount * 1.6
		shakeAmount *= math.max(0, 1 - dt * 7)
	else
		shakeAmount = 0
	end
	cam.CFrame = CFrame.lookAt(camPos + Config.Camera.Offset + shake, camPos + shake)
	if hrp and lantern then
		local lit = hrp.CFrame * CFrame.new(1.8, 0.2, -0.6)
		lantern.CFrame = lit
		lanternHalo.CFrame = lit
		aura.CFrame = phase == "menu" and V.FAR or (CFrame.new(hrp.Position.X, 0.2, hrp.Position.Z) * V.UP)
		aura.Color = (S and S.time < S.frenzyUntil) and Color3.fromRGB(255, 80, 40) or (S and S.classDef.color or Color3.fromRGB(255, 180, 80))
	end
end

---------------------------------------------------------------- startup
V.init()
Hud.init({
	onPick = applyChoice,
	onReroll = rerollChoices,
	onAgain = function()
		if not Lobby.requestRun() then
			backToLobby()
		end
	end,
	onLobby = backToLobby,
	onDash = tryDash,
	onFlare = tryFlare,
	onRelic = tryRelic,
	onBuyRelic = function(id)
		Lobby.buyRelic(id)
	end,
	onPause = togglePause,
	onGiveUp = function()
		if phase == "paused" then
			endRun(false)
		end
	end,
})
-- Low detail removes ground scatter, shadows and most lights, and thins out effects.
local mapDecor = workspace:WaitForChild("HollowMap"):WaitForChild("Decor")
local function applyQuality(low)
	V.setLowDetail(low)
	mapDecor.Parent = not low and workspace.HollowMap or nil
	Lighting.GlobalShadows = not low
	for _, d in workspace.HollowMap:GetDescendants() do
		if d:IsA("PointLight") and d.Parent.Parent.Name ~= "LanternShrine" then
			d.Enabled = not low
		end
	end
	pcall(function()
		workspace.Terrain.Decoration = not low
	end)
end

Lobby.init({
	onQuality = applyQuality,
	api = function(...)
		local ok, res = pcall(ApiRemote.InvokeServer, ApiRemote, ...)
		return ok and res or nil
	end,
	onRun = startRun,
})
buildObstacles()
initLantern()

task.spawn(function()
	-- SetCore can fail until Roblox's core scripts have registered it, so retry briefly.
	for _ = 1, 40 do
		if pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
			StarterGui:SetCore("ResetButtonCallback", false)
		end) then
			break
		end
		task.wait(0.25)
	end
end)

player.CharacterAdded:Connect(bindCharacter)
if player.Character then
	task.spawn(bindCharacter, player.Character)
end

-- Bound above the default character controls, so Space dashes instead of trying to jump.
local function bindKey(name, fn, ...)
	ContextActionService:BindActionAtPriority(name, function(_, state)
		if phase ~= "play" and not (name == "LL_Pause" and phase == "paused") then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			fn()
		end
		return Enum.ContextActionResult.Sink
	end, false, 3000, ...)
end
bindKey("LL_Dash", tryDash, Enum.KeyCode.Space, Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonX)
bindKey("LL_Flare", tryFlare, Enum.KeyCode.E, Enum.KeyCode.ButtonY)
bindKey("LL_Relic", tryRelic, Enum.KeyCode.Q, Enum.KeyCode.ButtonB)
bindKey("LL_Pause", togglePause, Enum.KeyCode.P, Enum.KeyCode.Tab, Enum.KeyCode.ButtonStart)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed or phase ~= "pick" then
		return
	end
	if input.KeyCode == Enum.KeyCode.R then
		rerollChoices()
	elseif input.KeyCode == Enum.KeyCode.One then
		applyChoice(1)
	elseif input.KeyCode == Enum.KeyCode.Two then
		applyChoice(2)
	elseif input.KeyCode == Enum.KeyCode.Three then
		applyChoice(3)
	end
end)

setPhase("menu")

RunService:BindToRenderStep("LanternCamera", Enum.RenderPriority.Camera.Value + 1, updateCamera)

RunService.Heartbeat:Connect(function(dt)
	dt = math.min(dt, 0.05)
	V.update(dt)
	local simDt = dt
	if slowmoLeft > 0 then
		slowmoLeft -= dt
		simDt = dt * 0.3
	end
	-- Whole steps rather than a bigger dt, so bolts can't skip past enemies at test speeds.
	for _ = 1, timeScale do
		if phase == "play" and S and hrp and hrp.Parent then
			step(simDt)
		end
	end
	if camPos then
		V.updateFlies(camPos.X, camPos.Z, os.clock())
	end
	updateArrows()
	V.flush()
	if S then
		sweepDead()
		-- After the flush: moves queued this frame would otherwise bring bullets back into view.
		if phase == "end" and #S.bullets > 0 then
			for _, b in S.bullets do
				V.release(b.kind, b.part)
			end
			table.clear(S.bullets)
		end
	end
end)

---------------------------------------------------------------- Studio-only test controls
-- Set attributes on the LocalPlayer during a playtest: LL_Cmd ("start", "pick1", "xp:N", "time:N",
-- "die", "hp:N", "maxw:id", "maxw:all", "charm:id", "only:id", "only:id+"), LL_Speed (time multiplier),
-- LL_God (no damage), LL_NoXp (no level-ups). Also "start:N" (chapter, no server run), "lobby", "lplay",
-- "ltab:shop", "lch:N", "reroll". Ignored in live games.
if RunService:IsStudio() then
	player:GetAttributeChangedSignal("LL_Speed"):Connect(function()
		timeScale = player:GetAttribute("LL_Speed") or 1
	end)
	player:GetAttributeChangedSignal("LL_God"):Connect(function()
		godMode = player:GetAttribute("LL_God") == true
	end)
	player:GetAttributeChangedSignal("LL_NoXp"):Connect(function()
		noXp = player:GetAttribute("LL_NoXp") == true
	end)
	player:GetAttributeChangedSignal("LL_Cmd"):Connect(function()
		local cmd = player:GetAttribute("LL_Cmd")
		if not cmd or cmd == "" then
			return
		end
		player:SetAttribute("LL_Cmd", "")
		local name, arg = cmd:match("^(%w+):?(.*)$")
		if name == "start" then
			-- start:3 or start:3,5 (every Keeper upgrade at level 5, to test a developed character).
			local ch, lvl = arg:match("^(%d+),?(%d*)$")
			local upgrades = {}
			for _, id in Meta.UpgradeOrder do
				upgrades[id] = tonumber(lvl) or 0
			end
			startRun({ chapter = tonumber(ch) or 1, upgrades = upgrades, class = player:GetAttribute("LL_Class"), endless = player:GetAttribute("LL_Endless") == true, mods = player:GetAttribute("LL_Mod") and { [player:GetAttribute("LL_Mod")] = true } or nil })
		elseif name == "lobby" then
			backToLobby()
		elseif name == "lplay" then
			Lobby.requestRun()
		elseif name == "lsec" then
			Lobby.setSection(arg)
		elseif name == "lsheet" then
			Lobby.openSheet(arg)
		elseif name == "lsetup" then
			Lobby.openSetup(arg == "1")
		elseif name == "quality" then
			applyQuality(arg == "low")
		elseif name == "ltab" then
			Lobby.setTab(arg)
		elseif name == "lboost" then
			Lobby.setBoost(arg, true)
		elseif name == "lrefresh" then
			Lobby.refresh()
		elseif name == "lch" then
			Lobby.setChapter(tonumber(arg) or 1)
		elseif name == "reroll" then
			rerollChoices()
		elseif name == "pick1" then
			applyChoice(1)
		elseif name == "xp" and S then
			addXp(tonumber(arg) or 10)
		elseif name == "time" and S then
			S.time = tonumber(arg) or S.time
		elseif name == "die" and S then
			S.hp = -1e9
		elseif name == "only" and S then
			-- only:nova = just that weapon at level 5; only:nova+ = evolved. Both get its charm.
			local id, plus = arg:match("^(%a+)(%+?)$")
			S.weapons = { [id] = { level = Config.MaxLevel, timer = 0, evolved = plus == "+" } }
			S.passives = { [Config.Evolutions[id].needs] = 1 }
			recomputeStats()
			refreshSlots()
			S.dealt = 0
		elseif name == "dummies" and S then
			-- Near-unkillable, frozen targets around the player, for measuring true damage per second.
			local rng = Random.new(7)
			for _ = 1, tonumber(arg) or 40 do
				local a, r = rng:NextNumber(0, 2 * pi), rng:NextNumber(6, 40)
				local e = spawnEnemy("Husk", px + cos(a) * r, pz + sin(a) * r)
				if e then
					e.hp, e.maxHp = 1e7, 1e7
					e.speed = 0
				end
			end
			S.dealt = 0
		elseif name == "spawn" and S then
			-- spawn:Tick,3 puts that many enemies 30 studs away.
			local kind, count = arg:match("^(%a+),?(%d*)$")
			for i = 1, Config.Enemies[kind] and tonumber(count) or 0 do
				local a = i * 2.4
				local e = spawnEnemy(kind, px + cos(a) * 30, pz + sin(a) * 30)
				if kind == "Gilded" then
					S.treasure = e
				end
			end
		elseif name == "noweapons" and S then
			S.weapons = {}
			refreshSlots()
		elseif name == "dump" and S then
			local rows = {}
			for _, e in S.enemies do
				if not e.dead then
					table.insert(rows, string.format("%s hp=%.0f/%.0f d=%.1f state=%s fuse=%s", e.def.name, e.hp, e.maxHp, sqrt((e.x - px) ^ 2 + (e.z - pz) ^ 2), e.aiState, tostring(e.fuse)))
				end
			end
			player:SetAttribute("LL_Dump", table.concat(rows, "|"))
		elseif name == "treasures" and S then
			S.treasures = tonumber(arg) or 0
		elseif name == "relic" and S then
			-- relic:starfall equips it for this test run; "relicuse" fires it.
			S.relic = arg
			S.relicCd = 0
			Hud.setRelic(Config.Relics[arg])
		elseif name == "relicuse" then
			tryRelic()
		elseif name == "give" and S then
			-- give:spore,5 adds a chapter ability at that level.
			local id, lvl = arg:match("^(%a+),?(%d*)$")
			S.weapons[id] = { level = tonumber(lvl) or 1, timer = 0 }
			refreshSlots()
		elseif name == "bossnow" and S then
			S.boss = spawnEnemy(arg, px + 45, pz)
			Hud.banner("FINAL BOSS: " .. S.boss.def.name, Color3.fromRGB(255, 110, 110))
		elseif name == "bosshp" and S and S.boss then
			S.boss.hp = tonumber(arg) or 1
		elseif name == "altarnow" and S then
			S.nextAltar = 0
		elseif name == "dash" then
			tryDash()
		elseif name == "flare" then
			tryFlare()
		elseif name == "charge" and S then
			S.charge = 1
		elseif name == "pause" then
			togglePause()
		elseif name == "giveup" then
			if phase == "paused" then
				endRun(false)
			end
		elseif name == "hp" and S then
			S.hp = tonumber(arg) or S.hp
		elseif name == "maxw" and S then
			-- maxw:ember = level-5 weapon, no charm. maxw:all = every weapon and charm, evolutions ready.
			local ids = arg == "all" and Config.WeaponOrder or { arg }
			for _, id in ids do
				S.weapons[id] = S.weapons[id] or { level = 1, timer = 0 }
				S.weapons[id].level = Config.MaxLevel
				if arg == "all" then
					S.passives[Config.Evolutions[id].needs] = 1
				end
			end
			recomputeStats()
			refreshSlots()
			S.pendingPicks += arg == "all" and #ids or 1
		elseif name == "charm" and S then
			S.passives[arg] = 1
			recomputeStats()
			refreshSlots()
			S.pendingPicks += 1
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.25)
			player:SetAttribute("LL_Phase", phase)
			if choices then
				local names = {}
				for _, c in choices do
					table.insert(names, c.kind .. ":" .. c.name)
				end
				player:SetAttribute("LL_Choices", table.concat(names, ", "))
			end
			if S then
				player:SetAttribute("LL_Stats", string.format("t=%.0f hp=%.0f/%d lvl=%d kills=%d enemies=%d shots=%d bullets=%d pickups=%d boss=%s dealt=%.0f bestStreak=%d frenzySteps=%d",
					S.time, S.hp, S.maxHp, S.level, S.kills, #S.enemies, #S.shots, #S.bullets, #S.pickups, S.boss and S.boss.def.name or "-", S.dealt, S.bestStreak, S.streakStep - 1))
			end
		end
	end)
end
