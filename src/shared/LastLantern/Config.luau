-- LAST LANTERN: all tunable game data lives here.
local C = {}

C.Title = "LAST LANTERN"
C.RunLength = 480 -- seconds to survive for a win
C.DifficultyRampTime = 150 -- seconds for a chapter's difficulty multipliers to reach full strength
C.EndlessRamp = 150 -- in Endless Night, enemies gain 100% health and damage every this many seconds past the normal end
C.EndlessMaxSeconds = 7200 -- the longest an Endless Night run can count for
C.ArenaHalf = 188 -- playable half-width of the square arena
C.SpawnRadius = 78 -- just outside the camera's view
C.RecycleRadius = 125 -- enemies farther than this are moved back near the player
C.MaxEnemies = 180
C.MaxGems = 220
C.MaxWeapons = 4
C.MaxPassives = 4
C.MaxLevel = 5

C.Player = {
	MaxHp = 100,
	WalkSpeed = 20,
	PickupRange = 9,
	HitIFrames = 0.18,
	CritChance = 0.1,
	CritMultiplier = 1.75,
}

C.Camera = {
	Offset = Vector3.new(0, 62, 30),
	Fov = 50,
}

function C.XpToNext(level)
	return math.floor(4 + level * 2.2 + level * level * 0.08)
end

-- Non-boss enemy health grows with time survived.
function C.HpScale(t)
	return 1 + t / 85
end

local Ball, Block, Cyl = "Ball", "Block", "Cyl"

local function eyes(x, y, z, s, color)
	color = color or Color3.fromRGB(255, 214, 120)
	return { shape = Ball, size = Vector3.one * s, pos = Vector3.new(-x, y, z), color = color, neon = true },
		{ shape = Ball, size = Vector3.one * s, pos = Vector3.new(x, y, z), color = color, neon = true }
end

-- Each enemy is a small rig of parts. pos is relative to ground point; -Z is forward.
-- The first part is the "body" and flashes white when hit.
local function rig(...)
	return { ... }
end

local shade = Color3.fromRGB(58, 38, 92)
local moss = Color3.fromRGB(46, 92, 72)
local rust = Color3.fromRGB(124, 56, 44)
local bone = Color3.fromRGB(150, 140, 126)
local toxin = Color3.fromRGB(96, 150, 44)
local royal = Color3.fromRGB(150, 40, 110)
local abyss = Color3.fromRGB(24, 26, 56)

local e1, e2

C.Enemies = {}

e1, e2 = eyes(0.42, 1.8, -1.05, 0.5)
C.Enemies.Mote = {
	name = "Mote", hp = 9, dmg = 5, speed = 8.5, radius = 1.4, xp = 1, bob = 0.35,
	parts = rig({ shape = Ball, size = Vector3.new(2.6, 2.6, 2.6), pos = Vector3.new(0, 1.5, 0), color = shade }, e1, e2),
}

e1, e2 = eyes(0.55, 2.3, -1.25, 0.55, Color3.fromRGB(190, 255, 170))
C.Enemies.Creeper = {
	name = "Creeper", hp = 22, dmg = 8, speed = 9.5, radius = 1.9, xp = 1, bob = 0.2,
	parts = rig(
		{ shape = Ball, size = Vector3.new(3.4, 3, 3.4), pos = Vector3.new(0, 1.8, 0), color = moss },
		{ shape = Ball, size = Vector3.new(1.3, 1.3, 1.3), pos = Vector3.new(-1.6, .7, 0), color = moss },
		{ shape = Ball, size = Vector3.new(1.3, 1.3, 1.3), pos = Vector3.new(1.6, .7, 0), color = moss },
		e1, e2
	),
}

e1, e2 = eyes(0.45, 1.9, -2, 0.5, Color3.fromRGB(255, 120, 70))
C.Enemies.Hound = {
	name = "Gloomhound", hp = 16, dmg = 7, speed = 15.5, radius = 1.7, xp = 1, bob = 0.45,
	parts = rig(
		{ shape = Block, size = Vector3.new(1.8, 1.8, 3.8), pos = Vector3.new(0, 1.6, .2), color = rust },
		{ shape = Block, size = Vector3.new(1.5, 1.4, 1.5), pos = Vector3.new(0, 2, -1.4), color = rust },
		{ shape = Block, size = Vector3.new(.5, 1.1, .5), pos = Vector3.new(-.5, 3, -1.2), color = rust },
		{ shape = Block, size = Vector3.new(.5, 1.1, .5), pos = Vector3.new(.5, 3, -1.2), color = rust },
		e1, e2
	),
}

e1, e2 = eyes(0.8, 4.2, -1.9, 0.75, Color3.fromRGB(255, 80, 80))
C.Enemies.Husk = {
	name = "Bone Husk", hp = 70, dmg = 14, speed = 6.5, radius = 3, xp = 3, bob = 0.12,
	parts = rig(
		{ shape = Ball, size = Vector3.new(5.6, 5.4, 5), pos = Vector3.new(0, 3, 0), color = bone },
		{ shape = Block, size = Vector3.new(1.6, 2.6, 1.6), pos = Vector3.new(-3.2, 2, -.3), color = bone },
		{ shape = Block, size = Vector3.new(1.6, 2.6, 1.6), pos = Vector3.new(3.2, 2, -.3), color = bone },
		e1, e2
	),
}

e1, e2 = eyes(0.5, 3.1, -1.25, 0.55, Color3.fromRGB(230, 255, 90))
C.Enemies.Spitter = {
	name = "Bog Spitter", hp = 28, dmg = 6, speed = 7.5, radius = 1.9, xp = 2, bob = 0.2,
	range = 36, shootEvery = 2.6, bulletDmg = 8, bulletSpeed = 27,
	parts = rig(
		{ shape = Ball, size = Vector3.new(3.2, 4, 3.2), pos = Vector3.new(0, 2.2, 0), color = toxin },
		{ shape = Ball, size = Vector3.new(1.3, 1.3, 1.3), pos = Vector3.new(0, 2.4, -1.5), color = Color3.fromRGB(190, 240, 60), neon = true },
		e1, e2
	),
}

e1, e2 = eyes(1.1, 5.2, -2.8, 1, Color3.fromRGB(255, 240, 150))
C.Enemies.Elite = {
	name = "Shade Elite", hp = 340, dmg = 16, speed = 9, radius = 3.8, xp = 10, bob = 0.25, elite = true,
	parts = rig(
		{ shape = Ball, size = Vector3.new(7.4, 7.4, 7.4), pos = Vector3.new(0, 3.8, 0), color = Color3.fromRGB(96, 40, 150) },
		{ shape = Block, size = Vector3.new(.9, 3, .9), pos = Vector3.new(-2, 8, 0), color = Color3.fromRGB(255, 180, 90), neon = true },
		{ shape = Block, size = Vector3.new(.9, 3, .9), pos = Vector3.new(2, 8, 0), color = Color3.fromRGB(255, 180, 90), neon = true },
		e1, e2
	),
}

e1, e2 = eyes(1.6, 7, -3.6, 1.4, Color3.fromRGB(255, 90, 60))
C.Enemies.Warden = {
	name = "The Bog Warden", hp = 1500, dmg = 22, speed = 8.5, radius = 5.2, xp = 30, bob = 0.15, boss = "charge",
	parts = rig(
		{ shape = Ball, size = Vector3.new(11, 10, 10), pos = Vector3.new(0, 5, 0), color = Color3.fromRGB(60, 88, 58) },
		{ shape = Block, size = Vector3.new(3, 5, 3), pos = Vector3.new(-6.4, 3.4, -1), color = Color3.fromRGB(70, 60, 48) },
		{ shape = Block, size = Vector3.new(3, 5, 3), pos = Vector3.new(6.4, 3.4, -1), color = Color3.fromRGB(70, 60, 48) },
		{ shape = Block, size = Vector3.new(1.2, 4.5, 1.2), pos = Vector3.new(-3.4, 10.5, 0), color = bone },
		{ shape = Block, size = Vector3.new(1.2, 4.5, 1.2), pos = Vector3.new(3.4, 10.5, 0), color = bone },
		e1, e2
	),
}

e1, e2 = eyes(1.5, 7.2, -3.3, 1.3, Color3.fromRGB(255, 170, 240))
C.Enemies.Matriarch = {
	name = "The Dusk Matriarch", hp = 5000, dmg = 24, speed = 7, radius = 5.2, xp = 60, bob = 0.5, boss = "radial",
	bulletDmg = 12, bulletSpeed = 22,
	parts = rig(
		{ shape = Ball, size = Vector3.new(8.5, 10.5, 8.5), pos = Vector3.new(0, 6, 0), color = royal },
		{ shape = Block, size = Vector3.new(8.5, .7, 7.5), pos = Vector3.new(-8, 7, 1), color = Color3.fromRGB(150, 70, 136) },
		{ shape = Block, size = Vector3.new(8.5, .7, 7.5), pos = Vector3.new(8, 7, 1), color = Color3.fromRGB(150, 70, 136) },
		{ shape = Block, size = Vector3.new(.5, 3.8, .5), pos = Vector3.new(-1.5, 12.5, -1), color = royal },
		{ shape = Block, size = Vector3.new(.5, 3.8, .5), pos = Vector3.new(1.5, 12.5, -1), color = royal },
		e1, e2
	),
}

e1, e2 = eyes(2, 7.5, -6.5, 1.8, Color3.fromRGB(110, 240, 255))
C.Enemies.Bell = {
	name = "The Drowned Bell", hp = 11000, dmg = 28, speed = 8, radius = 6.5, xp = 100, bob = 0.2, boss = "bell",
	bulletDmg = 14, bulletSpeed = 24,
	parts = rig(
		{ shape = Cyl, size = Vector3.new(11, 13, 13), pos = Vector3.new(0, 5.5, 0), color = abyss },
		{ shape = Ball, size = Vector3.new(11, 9, 11), pos = Vector3.new(0, 11.5, 0), color = abyss },
		{ shape = Cyl, size = Vector3.new(1, 15, 15), pos = Vector3.new(0, .7, 0), color = Color3.fromRGB(70, 210, 230), neon = true },
		{ shape = Block, size = Vector3.new(1.4, 4, 1.4), pos = Vector3.new(0, 16.5, 0), color = Color3.fromRGB(70, 210, 230), neon = true },
		e1, e2
	),
}

-- Enemies with special behaviour. `ai` names a routine in LanternGame's EnemyAI table.
e1, e2 = eyes(0.3, 1.9, -0.75, 0.38, Color3.fromRGB(255, 240, 150))
C.Enemies.Moth = {
	name = "Duskmoth", hp = 7, dmg = 4, speed = 17, radius = 1.2, xp = 1, bob = 0.6, ai = "weave",
	desc = "Fast and fragile. Flutters toward you in a zigzag.",
	parts = rig(
		{ shape = Ball, size = Vector3.new(1.6, 1.6, 1.6), pos = Vector3.new(0, 1.8, 0), color = Color3.fromRGB(120, 92, 60) },
		{ shape = Block, size = Vector3.new(1.7, 0.2, 1.6), pos = Vector3.new(-1.45, 2, 0.1), color = Color3.fromRGB(176, 122, 62) },
		{ shape = Block, size = Vector3.new(1.7, 0.2, 1.6), pos = Vector3.new(1.45, 2, 0.1), color = Color3.fromRGB(176, 122, 62) },
		e1, e2
	),
}

e1, e2 = eyes(0.45, 1.8, -1.2, 0.42, Color3.fromRGB(255, 255, 200))
C.Enemies.Tick = {
	name = "Cinder Tick", hp = 14, dmg = 0, speed = 13, radius = 1.6, xp = 2, bob = 0.15, ai = "bomber", blastRadius = 10, blastDmg = 24, friendlyDmg = 45,
	desc = "Runs up and explodes. Kill it near others to blow them up too.",
	parts = rig(
		{ shape = Ball, size = Vector3.new(3, 2.4, 3), pos = Vector3.new(0, 1.5, 0), color = Color3.fromRGB(92, 34, 26) },
		{ shape = Ball, size = Vector3.new(1.3, 1.3, 1.3), pos = Vector3.new(0, 2.6, 0.3), color = Color3.fromRGB(255, 120, 30), neon = true },
		{ shape = Block, size = Vector3.new(0.4, 0.9, 0.4), pos = Vector3.new(0, 3.5, 0.3), color = Color3.fromRGB(40, 30, 30) },
		e1, e2
	),
}

e1, e2 = eyes(0.8, 3.1, -2.15, 0.7, Color3.fromRGB(240, 255, 170))
C.Enemies.Blob = {
	name = "Bog Blob", hp = 55, dmg = 10, speed = 6.5, radius = 3, xp = 2, bob = 0.3, splitInto = "Bloblet", splitCount = 3,
	desc = "Splits into three smaller blobs when it dies.",
	parts = rig(
		{ shape = Ball, size = Vector3.new(6, 5, 6), pos = Vector3.new(0, 2.6, 0), color = Color3.fromRGB(70, 130, 96) },
		{ shape = Ball, size = Vector3.new(1.6, 1.6, 1.6), pos = Vector3.new(-1.4, 4.5, 1), color = Color3.fromRGB(120, 200, 140) },
		e1, e2
	),
}

e1, e2 = eyes(0.36, 1.45, -1, 0.34, Color3.fromRGB(240, 255, 170))
C.Enemies.Bloblet = {
	name = "Bloblet", hp = 12, dmg = 5, speed = 11, radius = 1.5, xp = 1, bob = 0.4,
	desc = "What is left of a Bog Blob. Quick, and easy to kill.",
	parts = rig({ shape = Ball, size = Vector3.new(2.9, 2.4, 2.9), pos = Vector3.new(0, 1.3, 0), color = Color3.fromRGB(86, 150, 112) }, e1, e2),
}

e1, e2 = eyes(0.45, 2.4, -1.45, 0.45, Color3.fromRGB(255, 70, 90))
C.Enemies.Leaper = {
	name = "Grave Leaper", hp = 30, dmg = 12, speed = 7, radius = 2, xp = 2, bob = 0.1, ai = "leaper", leapSpeed = 52,
	desc = "Marks a line on the ground, then leaps along it. Step aside.",
	parts = rig(
		{ shape = Ball, size = Vector3.new(3.4, 2.8, 3.4), pos = Vector3.new(0, 2.2, 0), color = Color3.fromRGB(94, 88, 112) },
		{ shape = Block, size = Vector3.new(0.7, 2.2, 0.7), pos = Vector3.new(-1.9, 1.1, 0.5), color = Color3.fromRGB(58, 52, 72) },
		{ shape = Block, size = Vector3.new(0.7, 2.2, 0.7), pos = Vector3.new(1.9, 1.1, 0.5), color = Color3.fromRGB(58, 52, 72) },
		e1, e2
	),
}

e1, e2 = eyes(0.45, 3.5, -1.1, 0.42, Color3.fromRGB(160, 255, 170))
C.Enemies.Mender = {
	name = "Hollow Mender", hp = 45, dmg = 6, speed = 6, radius = 2, xp = 4, bob = 0.25, ai = "mender", healEvery = 3.5, healRadius = 24, healShare = 0.25,
	desc = "Hangs back and heals everything near it. Take it out first.",
	parts = rig(
		{ shape = Cyl, size = Vector3.new(4.6, 3.2, 3.2), pos = Vector3.new(0, 2.3, 0), color = Color3.fromRGB(42, 88, 64) },
		{ shape = Ball, size = Vector3.new(2.3, 2.3, 2.3), pos = Vector3.new(0, 3.9, 0), color = Color3.fromRGB(60, 120, 88) },
		{ shape = Ball, size = Vector3.new(1, 1, 1), pos = Vector3.new(0, 6, 0), color = Color3.fromRGB(120, 255, 150), neon = true },
		e1, e2
	),
}

e1, e2 = eyes(0.55, 4.5, -1.15, 0.5, Color3.fromRGB(205, 130, 255))
C.Enemies.Caller = {
	name = "Gravecaller", hp = 90, dmg = 8, speed = 5, radius = 2.4, xp = 5, bob = 0.2, ai = "summoner", summonEvery = 6, summonCount = 3, summonType = "Mote",
	desc = "Stays at a distance and keeps raising more shades.",
	parts = rig(
		{ shape = Cyl, size = Vector3.new(6, 3.8, 3.8), pos = Vector3.new(0, 3, 0), color = Color3.fromRGB(38, 28, 56) },
		{ shape = Ball, size = Vector3.new(2.7, 2.7, 2.7), pos = Vector3.new(0, 5, 0), color = Color3.fromRGB(120, 112, 130) },
		{ shape = Block, size = Vector3.new(0.4, 7, 0.4), pos = Vector3.new(2.5, 3.5, -0.6), color = Color3.fromRGB(70, 50, 34) },
		{ shape = Ball, size = Vector3.new(1.1, 1.1, 1.1), pos = Vector3.new(2.5, 7.2, -0.6), color = Color3.fromRGB(190, 110, 255), neon = true },
		e1, e2
	),
}

e1, e2 = eyes(0.5, 2.3, -1.3, 0.45, Color3.fromRGB(90, 50, 10))
C.Enemies.Gilded = {
	name = "Gilded Wisp", hp = 80, dmg = 0, speed = 15, radius = 1.8, xp = 8, bob = 0.5, ai = "flee", treasure = true, life = 16,
	desc = "Runs from you, carrying treasure. Hits slow it. Catch it before it vanishes!",
	parts = rig(
		{ shape = Ball, size = Vector3.new(3.2, 3.2, 3.2), pos = Vector3.new(0, 2.2, 0), color = Color3.fromRGB(255, 190, 40), neon = true },
		{ shape = Block, size = Vector3.new(0.6, 2, 0.6), pos = Vector3.new(0, 4.2, 0), color = Color3.fromRGB(255, 235, 140), neon = true },
		{ shape = Block, size = Vector3.new(2, 0.6, 0.6), pos = Vector3.new(-2.2, 2.2, 0), color = Color3.fromRGB(255, 235, 140), neon = true },
		{ shape = Block, size = Vector3.new(2, 0.6, 0.6), pos = Vector3.new(2.2, 2.2, 0), color = Color3.fromRGB(255, 235, 140), neon = true },
		e1, e2
	),
}

-- Final bosses: one for each chapter, arriving at 7:00.
e1, e2 = eyes(1.5, 8.2, -3.4, 1.2, Color3.fromRGB(255, 225, 120))
C.Enemies.HollowKing = {
	name = "The Hollow King", hp = 8000, dmg = 18, speed = 8, radius = 5.5, xp = 100, bob = 0.12, boss = "king", final = true,
	desc = "Final boss of Chapter 1. Charges in lines and calls down a ring of strikes.",
	parts = rig(
		{ shape = Ball, size = Vector3.new(11, 11, 10), pos = Vector3.new(0, 6, 0), color = Color3.fromRGB(60, 44, 90) },
		{ shape = Cyl, size = Vector3.new(2, 8, 8), pos = Vector3.new(0, 12, 0), color = Color3.fromRGB(226, 172, 72) },
		{ shape = Block, size = Vector3.new(1.2, 3, 1.2), pos = Vector3.new(-3, 14, 0), color = Color3.fromRGB(226, 172, 72) },
		{ shape = Block, size = Vector3.new(1.2, 3, 1.2), pos = Vector3.new(3, 14, 0), color = Color3.fromRGB(226, 172, 72) },
		{ shape = Block, size = Vector3.new(1.2, 4, 1.2), pos = Vector3.new(0, 14.5, -2.5), color = Color3.fromRGB(226, 172, 72) },
		e1, e2
	),
}

e1, e2 = eyes(1.8, 6.2, -4.3, 1.1, Color3.fromRGB(255, 240, 160))
C.Enemies.Glowcap = {
	name = "Mother Glowcap", hp = 10000, dmg = 20, speed = 5.5, radius = 6.5, xp = 100, bob = 0.08, boss = "mother", final = true,
	bulletDmg = 12, bulletSpeed = 22,
	desc = "Final boss of Chapter 2. Sprays spores and leaves patches of poison. Keep off them.",
	parts = rig(
		{ shape = Cyl, size = Vector3.new(9, 8, 8), pos = Vector3.new(0, 4.5, 0), color = Color3.fromRGB(176, 168, 150) },
		{ shape = Ball, size = Vector3.new(20, 8, 20), pos = Vector3.new(0, 11, 0), color = Color3.fromRGB(40, 120, 110) },
		{ shape = Ball, size = Vector3.new(3, 1.4, 3), pos = Vector3.new(-5, 14.2, 0), color = Color3.fromRGB(150, 255, 225), neon = true },
		{ shape = Ball, size = Vector3.new(3, 1.4, 3), pos = Vector3.new(5, 14.2, 2), color = Color3.fromRGB(150, 255, 225), neon = true },
		{ shape = Ball, size = Vector3.new(2.6, 1.2, 2.6), pos = Vector3.new(0, 14.8, -4), color = Color3.fromRGB(150, 255, 225), neon = true },
		e1, e2
	),
}

e1, e2 = eyes(2, 5.4, -9, 1.5, Color3.fromRGB(150, 255, 200))
C.Enemies.Leviathan = {
	name = "The Drowned Leviathan", hp = 12000, dmg = 24, speed = 7.5, radius = 7, xp = 100, bob = 0.18, boss = "leviathan", final = true,
	bulletDmg = 14, bulletSpeed = 24,
	desc = "Final boss of Chapter 3. Sends walls of water with one gap, and geysers under your feet.",
	parts = rig(
		{ shape = Ball, size = Vector3.new(14, 10, 20), pos = Vector3.new(0, 4.5, 0), color = Color3.fromRGB(34, 74, 72) },
		{ shape = Ball, size = Vector3.new(9, 7, 8), pos = Vector3.new(0, 5, -9), color = Color3.fromRGB(44, 90, 84) },
		{ shape = Block, size = Vector3.new(1.5, 5, 8), pos = Vector3.new(0, 11, 2), color = Color3.fromRGB(90, 170, 150) },
		{ shape = Block, size = Vector3.new(7, 1, 6), pos = Vector3.new(-9, 3, 1), color = Color3.fromRGB(60, 120, 110) },
		{ shape = Block, size = Vector3.new(7, 1, 6), pos = Vector3.new(9, 3, 1), color = Color3.fromRGB(60, 120, 110) },
		e1, e2
	),
}

e1, e2 = eyes(1.1, 11.4, -2.3, 0.9, Color3.fromRGB(205, 110, 255))
C.Enemies.GraveLord = {
	name = "The Grave Lord", hp = 13000, dmg = 24, speed = 6, radius = 5, xp = 100, bob = 0.1, boss = "gravelord", final = true,
	bulletDmg = 13, bulletSpeed = 34, bulletKind = "arrow",
	desc = "Final boss of Chapter 4. Teleports next to you, fires fans of bone, raises Leapers.",
	parts = rig(
		{ shape = Cyl, size = Vector3.new(11, 7, 7), pos = Vector3.new(0, 5.5, 0), color = Color3.fromRGB(30, 24, 44) },
		{ shape = Ball, size = Vector3.new(5, 5, 5), pos = Vector3.new(0, 11.5, 0), color = Color3.fromRGB(205, 198, 178) },
		{ shape = Block, size = Vector3.new(11, 1, 1), pos = Vector3.new(0, 8.5, 0), color = Color3.fromRGB(176, 170, 152) },
		{ shape = Block, size = Vector3.new(0.8, 15, 0.8), pos = Vector3.new(6, 7.5, -1), color = Color3.fromRGB(70, 50, 34) },
		{ shape = Ball, size = Vector3.new(2.2, 2.2, 2.2), pos = Vector3.new(6, 15.5, -1), color = Color3.fromRGB(190, 90, 255), neon = true },
		e1, e2
	),
}

e1, e2 = eyes(2.2, 14, -5.1, 1.6, Color3.fromRGB(110, 225, 255))
C.Enemies.Colossus = {
	name = "The Stone Colossus", hp = 15000, dmg = 28, speed = 4.5, radius = 8, xp = 100, bob = 0.04, boss = "colossus", final = true,
	bulletDmg = 15, bulletSpeed = 24, beamLength = 60, beamDmg = 20,
	desc = "Final boss of Chapter 5. Spins two long death beams, then slams the ground.",
	parts = rig(
		{ shape = Block, size = Vector3.new(14, 12, 10), pos = Vector3.new(0, 7, 0), color = Color3.fromRGB(88, 86, 92) },
		{ shape = Block, size = Vector3.new(8, 6, 8), pos = Vector3.new(0, 15, -1), color = Color3.fromRGB(100, 98, 104) },
		{ shape = Block, size = Vector3.new(5, 12, 5), pos = Vector3.new(-10, 7, 0), color = Color3.fromRGB(76, 74, 80) },
		{ shape = Block, size = Vector3.new(5, 12, 5), pos = Vector3.new(10, 7, 0), color = Color3.fromRGB(76, 74, 80) },
		{ shape = Block, size = Vector3.new(3, 5, 0.4), pos = Vector3.new(0, 7.5, -5.2), color = Color3.fromRGB(110, 225, 255), neon = true },
		e1, e2
	),
}

-- Final bosses are built large, then scaled so they can't hide the player when on top of them.
for _, id in { "HollowKing", "Glowcap", "Leviathan", "GraveLord", "Colossus" } do
	local boss = C.Enemies[id]
	boss.radius *= 0.8
	for _, part in boss.parts do
		part.size *= Vector3.new(0.7, 0.55, 0.7)
		part.pos *= Vector3.new(0.7, 0.55, 0.7)
	end
end

-- Ranged enemies, one more for each chapter from 2 onward.
e1, e2 = eyes(0.42, 2.6, -1.05, 0.42, Color3.fromRGB(255, 220, 90))
C.Enemies.Slinger = {
	name = "Thorn Slinger", hp = 26, dmg = 6, speed = 8, radius = 1.8, xp = 2, bob = 0.2,
	range = 46, shootEvery = 2.4, bulletDmg = 9, bulletSpeed = 32, bulletKind = "thorn",
	desc = "Chapter 2 onward. Stops at range and flings fast thorns.",
	parts = rig(
		{ shape = Ball, size = Vector3.new(3, 3.6, 3), pos = Vector3.new(0, 2, 0), color = Color3.fromRGB(70, 110, 54) },
		{ shape = Block, size = Vector3.new(0.5, 2.4, 0.5), pos = Vector3.new(-1.2, 4, 0), color = Color3.fromRGB(150, 180, 70) },
		{ shape = Block, size = Vector3.new(0.5, 2.4, 0.5), pos = Vector3.new(1.2, 4, 0), color = Color3.fromRGB(150, 180, 70) },
		e1, e2
	),
}

e1, e2 = eyes(0.65, 3.3, -1.7, 0.55, Color3.fromRGB(255, 150, 60))
C.Enemies.Bombard = {
	name = "Mire Bombardier", hp = 60, dmg = 8, speed = 5.5, radius = 2.7, xp = 4, bob = 0.15, ai = "lobber", lobEvery = 4.5, lobTime = 1.15, lobRadius = 10, lobDmg = 17,
	desc = "Chapter 3 onward. Lobs bombs at where you stand. Watch for red circles.",
	parts = rig(
		{ shape = Ball, size = Vector3.new(5.2, 4.6, 5.2), pos = Vector3.new(0, 2.5, 0), color = Color3.fromRGB(84, 72, 48) },
		{ shape = Cyl, size = Vector3.new(2.6, 2, 2), pos = Vector3.new(0, 5.4, 0), color = Color3.fromRGB(44, 40, 38) },
		{ shape = Ball, size = Vector3.new(1.2, 1.2, 1.2), pos = Vector3.new(0, 6.8, 0), color = Color3.fromRGB(255, 120, 40), neon = true },
		e1, e2
	),
}

e1, e2 = eyes(0.4, 3.9, -0.95, 0.4, Color3.fromRGB(255, 80, 80))
C.Enemies.Archer = {
	name = "Bone Archer", hp = 34, dmg = 7, speed = 7, radius = 1.8, xp = 3, bob = 0.1,
	range = 52, shootEvery = 3, bulletDmg = 10, bulletSpeed = 40, bulletKind = "arrow", shots = 3, spread = 0.2,
	desc = "Chapter 4 onward. Fires a spread of three arrows from far away.",
	parts = rig(
		{ shape = Block, size = Vector3.new(2, 3.6, 1.4), pos = Vector3.new(0, 2, 0), color = Color3.fromRGB(176, 170, 152) },
		{ shape = Ball, size = Vector3.new(2, 2, 2), pos = Vector3.new(0, 4, 0), color = Color3.fromRGB(205, 198, 178) },
		{ shape = Block, size = Vector3.new(0.3, 4.4, 0.3), pos = Vector3.new(1.7, 2.8, -0.6), color = Color3.fromRGB(92, 62, 40) },
		e1, e2
	),
}

e1, e2 = eyes(0.45, 5.3, -1.2, 0.5, Color3.fromRGB(255, 70, 70))
C.Enemies.Sentinel = {
	name = "Rune Sentinel", hp = 120, dmg = 10, speed = 4, radius = 2.6, xp = 6, bob = 0.05, ai = "sniper", shootEvery = 5, bulletDmg = 24, bulletSpeed = 95,
	desc = "Chapter 5 onward. Aims a red line at you, then fires a deadly shot along it.",
	parts = rig(
		{ shape = Block, size = Vector3.new(3.8, 6.4, 3.2), pos = Vector3.new(0, 3.2, 0), color = Color3.fromRGB(88, 88, 96) },
		{ shape = Block, size = Vector3.new(1.5, 2, 0.3), pos = Vector3.new(0, 3.4, -1.7), color = Color3.fromRGB(255, 70, 70), neon = true },
		{ shape = Block, size = Vector3.new(4.6, 0.8, 4), pos = Vector3.new(0, 6.6, 0), color = Color3.fromRGB(70, 70, 78) },
		e1, e2
	),
}

-- Descriptions and display order for the Codex.
C.Enemies.Mote.desc = "The common shade. Weak alone, dangerous in numbers."
C.Enemies.Creeper.desc = "A slow, sturdy crawler that arrives in packs."
C.Enemies.Hound.desc = "Runs you down quickly. Don't stand still."
C.Enemies.Husk.desc = "Huge, slow and very hard to kill."
C.Enemies.Spitter.desc = "Stops at range and spits at you. Keep moving."
C.Enemies.Elite.desc = "A powerful shade that drops a chest when killed."
C.Enemies.Warden.desc = "Boss. Marks a line, then charges straight through."
C.Enemies.Matriarch.desc = "Boss. Fires rings of bullets and calls for help."
C.Enemies.Bell.desc = "Boss. Charges, and tolls for a huge ring of damage."
C.EnemyOrder = { "Mote", "Moth", "Creeper", "Hound", "Tick", "Blob", "Bloblet", "Leaper", "Spitter", "Husk", "Slinger", "Mender", "Bombard", "Caller", "Archer", "Sentinel", "Gilded", "Elite", "Warden", "Matriarch", "Bell", "HollowKing", "Glowcap", "Leviathan", "GraveLord", "Colossus" }

-- Active abilities.
C.Dash = { cooldown = 4.5, speed = 95, time = 0.2, invincible = 0.32, dmg = 16, hitRadius = 5 }
C.Flare = { killsToCharge = 70, radius = 48, dmg = 80, dmgPerLevel = 8, freeze = 1.2 }

-- Kill streaks: reaching a milestone triggers Frenzy, which makes weapons fire faster.
-- The time allowed between kills starts at `window` and shrinks as the streak grows, down to `minWindow`.
C.Streak = { window = 1.4, minWindow = 0.6, shrink = 0.004, milestones = { 20, 40, 80, 160, 320 }, frenzyTime = 6, frenzyRate = 1.4 }
function C.StreakWindow(streak)
	return math.max(C.Streak.minWindow, C.Streak.window - streak * C.Streak.shrink)
end

-- Altars appear near the player. Stand inside until full for a reward.
C.Altar = { first = 45, every = 70, life = 28, radius = 9, charge = 3.5, distance = 34 }

-- Gold paid per Gilded Wisp caught, before the chapter's gold multiplier.
C.TreasureGold = 25

-- Continuous spawners: active from start to stop; `batch` enemies every `every` seconds.
-- `minChapter` holds a wave back until that chapter. `early` starts it 25s sooner per chapter.
C.Waves = {
	{ start = 120, stop = 480, type = "Spitter", every = 8, batch = 1, minChapter = 2 },
	{ start = 90, stop = 480, type = "Slinger", every = 6, batch = 1, minChapter = 2, early = true },
	{ start = 250, stop = 480, type = "Slinger", every = 4, batch = 2, minChapter = 3 },
	{ start = 150, stop = 480, type = "Bombard", every = 9, batch = 1, minChapter = 3, early = true },
	{ start = 190, stop = 480, type = "Archer", every = 7, batch = 1, minChapter = 4, early = true },
	{ start = 240, stop = 480, type = "Sentinel", every = 14, batch = 1, minChapter = 5, early = true },
	{ start = 130, stop = 480, type = "Moth", every = 3, batch = 2, early = true },
	{ start = 170, stop = 480, type = "Tick", every = 4.5, batch = 1, early = true },
	{ start = 240, stop = 480, type = "Blob", every = 6, batch = 1, early = true },
	{ start = 280, stop = 480, type = "Leaper", every = 5, batch = 1, early = true },
	{ start = 320, stop = 480, type = "Mender", every = 14, batch = 1, early = true, minChapter = 2 },
	{ start = 340, stop = 480, type = "Caller", every = 18, batch = 1, early = true, minChapter = 3 },
	{ start = 0, stop = 90, type = "Mote", every = 1.0, batch = 1 },
	{ start = 40, stop = 240, type = "Mote", every = 1.3, batch = 1 },
	{ start = 70, stop = 240, type = "Mote", every = 1.3, batch = 2 },
	{ start = 55, stop = 170, type = "Creeper", every = 2, batch = 1 },
	{ start = 90, stop = 300, type = "Hound", every = 2.4, batch = 2 },
	{ start = 120, stop = 480, type = "Creeper", every = 1.15, batch = 2 },
	{ start = 180, stop = 480, type = "Spitter", every = 3.5, batch = 1 },
	{ start = 210, stop = 480, type = "Husk", every = 3.5, batch = 1 },
	{ start = 240, stop = 480, type = "Mote", every = 0.7, batch = 4 },
	{ start = 300, stop = 480, type = "Hound", every = 1.5, batch = 3 },
	{ start = 360, stop = 480, type = "Husk", every = 2, batch = 2 },
	{ start = 360, stop = 480, type = "Spitter", every = 2.2, batch = 2 },
}

-- One-off timeline events.
C.Events = {
	{ at = 65, kind = "treasure" },
	{ at = 175, kind = "treasure" },
	{ at = 262, kind = "ring", type = "Moth", count = 28 },
	{ at = 285, kind = "treasure" },
	{ at = 395, kind = "treasure" },
	{ at = 400, kind = "ring", type = "Tick", count = 18 },
	{ at = 80, kind = "elite" },
	{ at = 105, kind = "ring", type = "Mote", count = 26 },
	{ at = 150, kind = "boss", type = "Warden" },
	{ at = 205, kind = "ring", type = "Creeper", count = 30 },
	{ at = 225, kind = "elite" },
	{ at = 300, kind = "boss", type = "Matriarch" },
	{ at = 340, kind = "ring", type = "Hound", count = 34 },
	{ at = 370, kind = "elite" },
	{ at = 420, kind = "boss", type = "Bell", final = true }, -- A chapter's finalBossAt can change this time.
	{ at = 455, kind = "ring", type = "Husk", count = 22 },
}

-- Weapons: per-level stat lists (index 1..5).
C.Weapons = {
	ember = {
		name = "Ember Bolt", glyph = "EB", color = Color3.fromRGB(255, 150, 60),
		desc = "Fires burning bolts at the nearest foe.",
		cd = { 0.7, 0.64, 0.58, 0.52, 0.46 }, dmg = { 12, 15, 18, 22, 27 },
		count = { 1, 1, 2, 2, 3 }, pierce = { 1, 1, 2, 2, 3 }, speed = 72,
		reach = 50, -- studs a bolt flies; it also only fires at foes within this distance
	},
	orbit = {
		name = "Wisp Orbit", glyph = "WO", color = Color3.fromRGB(150, 230, 255),
		desc = "Spirit wisps circle you and burn what they touch.",
		count = { 1, 2, 3, 3, 4 }, dmg = { 6, 8, 10, 13, 16 }, radius = { 9, 10, 11, 12, 13 },
		spin = 3.2, hitEvery = 0.5,
	},
	fork = {
		name = "Storm Fork", glyph = "SF", color = Color3.fromRGB(255, 240, 110),
		desc = "Lightning strikes a foe and leaps to others.",
		cd = { 2.2, 2, 1.8, 1.6, 1.4 }, dmg = { 18, 24, 30, 38, 48 }, jumps = { 2, 3, 4, 5, 7 }, jumpRange = 24,
	},
	nova = {
		name = "Flame Nova", glyph = "FN", color = Color3.fromRGB(255, 90, 70),
		desc = "A blast of fire bursts outward and shoves foes.",
		cd = { 3.5, 3.2, 2.9, 2.6, 2.2 }, dmg = { 14, 18, 24, 30, 38 }, radius = { 14, 16, 18, 20, 23 },
	},
	mortar = {
		name = "Tar Mortar", glyph = "TM", color = Color3.fromRGB(190, 120, 255),
		desc = "Lobs bombs that explode where they land.",
		cd = { 2.6, 2.4, 2.2, 2, 1.7 }, dmg = { 22, 28, 36, 46, 58 }, count = { 1, 1, 2, 2, 3 }, radius = { 8, 9, 9, 10, 11 },
	},
	ward = {
		name = "Frost Ward", glyph = "FW", color = Color3.fromRGB(110, 190, 255),
		desc = "A cold aura chills and slows foes nearby.",
		tick = 0.4, dmg = { 3, 4, 6, 8, 10 }, radius = { 10, 12, 13, 15, 17 },
	},
}
C.WeaponOrder = { "ember", "orbit", "fork", "nova", "mortar", "ward" }

-- Chapter abilities: can appear on level-up cards in their chapter and every later one.
C.Weapons.whip = {
	name = "Ember Whip", glyph = "EW", color = Color3.fromRGB(255, 130, 50), chapter = 1,
	desc = "Lashes a wide arc of fire at the nearest foe.",
	cd = { 1.5, 1.4, 1.3, 1.2, 1.05 }, dmg = { 16, 21, 27, 34, 42 }, reach = { 20, 21, 22, 24, 26 }, arc = 1.9,
}
C.Weapons.spore = {
	name = "Spore Cloud", glyph = "SC", color = Color3.fromRGB(150, 230, 90), chapter = 2,
	desc = "Leaves poison clouds behind you that hurt and slow foes.",
	cd = { 3.2, 3, 2.8, 2.5, 2.2 }, dmg = { 4, 5, 7, 9, 12 }, radius = { 8, 9, 10, 11, 13 }, life = 4, tick = 0.5,
}
C.Weapons.geyser = {
	name = "Bog Geyser", glyph = "BG", color = Color3.fromRGB(110, 235, 200), chapter = 3,
	desc = "Boiling water erupts under foes and stuns them.",
	cd = { 2.8, 2.6, 2.4, 2.1, 1.8 }, dmg = { 28, 36, 46, 58, 72 }, count = { 1, 1, 2, 2, 3 }, radius = { 6, 7, 7, 8, 9 },
}
C.Weapons.skulls = {
	name = "Grave Spirits", glyph = "GS", color = Color3.fromRGB(190, 150, 255), chapter = 4,
	desc = "Skulls that hunt down foes on their own.",
	cd = { 2, 1.8, 1.6, 1.4, 1.2 }, dmg = { 14, 18, 23, 29, 36 }, count = { 1, 1, 2, 2, 3 }, speed = 36, life = 3,
}
C.Weapons.beam = {
	name = "Rune Beam", glyph = "RB", color = Color3.fromRGB(110, 210, 255), chapter = 5,
	desc = "A beam of light sweeps around you, burning all it touches.",
	dmg = { 5, 7, 9, 12, 16 }, length = { 22, 24, 26, 28, 32 }, count = { 1, 1, 2, 2, 3 }, spin = 1.4, hitEvery = 0.25,
}
C.ChapterWeapons = { "whip", "spore", "geyser", "skulls", "beam" }
C.AllWeaponOrder = table.clone(C.WeaponOrder)
for _, id in C.ChapterWeapons do
	table.insert(C.AllWeaponOrder, id)
end

C.Passives = {
	wick = { name = "Long Wick", glyph = "LW", color = Color3.fromRGB(255, 120, 90), desc = "+12% damage per level.", dmg = 0.12 },
	gears = { name = "Clockwork", glyph = "CW", color = Color3.fromRGB(240, 210, 130), desc = "-7% weapon cooldown per level.", cd = 0.07 },
	cloak = { name = "Waxed Cloak", glyph = "WC", color = Color3.fromRGB(120, 220, 140), desc = "+20 max health per level.", hp = 20 },
	boots = { name = "Marsh Boots", glyph = "MB", color = Color3.fromRGB(140, 200, 255), desc = "+8% move speed per level.", speed = 0.08 },
	lodestone = { name = "Lodestone", glyph = "LS", color = Color3.fromRGB(120, 255, 220), desc = "+35% pickup range per level.", pickup = 0.35 },
	salve = { name = "Moss Salve", glyph = "MS", color = Color3.fromRGB(180, 240, 110), desc = "Heal 0.4 health per second per level.", regen = 0.4 },
}
C.PassiveOrder = { "wick", "gears", "cloak", "boots", "lodestone", "salve" }

-- Evolutions: a level-5 weapon plus its paired charm (`needs`) unlocks a guaranteed
-- card on the next level-up or chest. Evolved stats replace the weapon's level stats.
C.Evolutions = {
	ember = {
		name = "Sunspear", glyph = "SS", color = Color3.fromRGB(255, 225, 90), needs = "wick",
		desc = "Three piercing spears that explode on every hit.",
		cd = 0.4, dmg = 32, count = 3, pierce = 6, blast = 7, speed = 86, reach = 60,
	},
	orbit = {
		name = "Halo of Wisps", glyph = "HW", color = Color3.fromRGB(205, 245, 255), needs = "gears",
		desc = "Six great wisps in a ring that swells in and out.",
		count = 6, dmg = 24, radius = 15, sway = 5, spin = 4.2, hitEvery = 0.35,
	},
	fork = {
		name = "Tempest Crown", glyph = "TC", color = Color3.fromRGB(190, 170, 255), needs = "lodestone",
		desc = "Three long lightning chains per cast. Struck foes are slowed.",
		cd = 1.3, dmg = 56, casts = 3, jumps = 8, jumpRange = 30, slowTime = 1.2,
	},
	nova = {
		name = "Cinder Heart", glyph = "CH", color = Color3.fromRGB(255, 70, 120), needs = "cloak",
		desc = "A wider double blast. Each foe it hits heals you.",
		cd = 1.9, dmg = 46, radius = 27, echoDelay = 0.35, heal = 0.5, healCap = 5,
	},
	mortar = {
		name = "Tar Cataclysm", glyph = "CT", color = Color3.fromRGB(255, 120, 40), needs = "boots",
		desc = "Four bombs a volley. Each leaves a burning pool that slows foes.",
		cd = 1.5, dmg = 70, count = 4, radius = 12, poolRadius = 11, poolDmg = 14, poolLife = 3.5, poolTick = 0.4,
	},
	ward = {
		name = "Winter's Hush", glyph = "WH", color = Color3.fromRGB(170, 235, 255), needs = "salve",
		desc = "A vast aura that slows foes and freezes them solid every few seconds.",
		tick = 0.35, dmg = 15, radius = 22, slowK = 0.45, freezeEvery = 5, freezeTime = 1.2,
	},
}

-- Evolutions of the chapter abilities.
C.Evolutions.whip = {
	name = "Inferno Lash", glyph = "IL", color = Color3.fromRGB(255, 90, 40), needs = "gears",
	desc = "A blazing whip that sweeps almost all the way around you.",
	cd = 0.8, dmg = 64, reach = 30, arc = 5.2,
}
C.Evolutions.spore = {
	name = "Plague Bloom", glyph = "PB", color = Color3.fromRGB(190, 240, 80), needs = "salve",
	desc = "Huge, lasting clouds of poison that badly slow foes.",
	cd = 1.6, dmg = 18, radius = 15, life = 5, maxZones = 6, slowK = 0.45,
}
C.Evolutions.geyser = {
	name = "The Deluge", glyph = "TD", color = Color3.fromRGB(120, 225, 255), needs = "boots",
	desc = "Five great geysers at a time, each stunning foes for longer.",
	cd = 1.3, dmg = 96, count = 5, radius = 10, stun = 0.9,
}
C.Evolutions.skulls = {
	name = "Legion of Bone", glyph = "LB", color = Color3.fromRGB(215, 180, 255), needs = "wick",
	desc = "A constant swarm of quick, hunting skulls.",
	cd = 0.8, dmg = 48, count = 4, speed = 46, life = 4,
}
C.Evolutions.beam = {
	name = "Prism Halo", glyph = "PH", color = Color3.fromRGB(160, 225, 255), needs = "lodestone",
	desc = "Four long beams spin around you, burning everything in reach.",
	dmg = 22, length = 38, count = 4, spin = 1.9, hitEvery = 0.2,
}

-- Offered when everything is maxed or slots are full.
C.Fallbacks = {
	broth = { name = "Warm Broth", glyph = "+", color = Color3.fromRGB(255, 130, 130), desc = "Heal 30% of your max health." },
	shard = { name = "Ember Shard", glyph = "*", color = Color3.fromRGB(255, 190, 90), desc = "+4% damage for this run." },
}

-- Relics: abilities sold only through Robux, one game pass each. One can be equipped per run.
-- To put one on sale: create a game pass on the Creator Hub and paste its id as `passId`.
-- While passId is 0 it can't be bought; Studio shows a test unlock instead.
C.Relics = {
	starfall = {
		name = "Starfall", passId = 2074521130, cooldown = 30, color = Color3.fromRGB(255, 190, 80),
		desc = "Call down twelve burning stars on your enemies.",
		short = "Rain burning stars on your enemies!",
		meteors = 12, dmg = 50, dmgPerLevel = 6, radius = 9,
	},
	stillhour = {
		name = "The Still Hour", passId = 2075253118, cooldown = 40, color = Color3.fromRGB(150, 200, 255),
		desc = "Stop time for 3 seconds: every enemy freezes and all their shots vanish.",
		short = "Freeze time and erase enemy shots!",
		duration = 3,
	},
	spirit = {
		name = "Lantern Spirit", passId = 2074149119, cooldown = 20, color = Color3.fromRGB(255, 225, 130),
		desc = "A spirit follows you and fires on its own. Activate it for a ring of sixteen bolts.",
		short = "A loyal spirit fights at your side!",
		shootEvery = 0.6, dmg = 12, dmgPerLevel = 1.5, surgeShots = 16, surgeDmg = 34,
	},
}
C.RelicOrder = { "starfall", "stillhour", "spirit" }

-- Icon art (uploaded images). Replace an id here to change that icon everywhere.
local function asset(id)
	return "rbxassetid://" .. id
end
C.Weapons.ember.icon = asset("109022575176031")
C.Weapons.orbit.icon = asset("75249945837972")
C.Weapons.fork.icon = asset("72295746117897")
C.Weapons.nova.icon = asset("100073545518588")
C.Weapons.mortar.icon = asset("95850677460919")
C.Weapons.ward.icon = asset("72983140742297")
C.Evolutions.ember.icon = asset("92302136134917")
C.Evolutions.orbit.icon = asset("89411231570154")
C.Evolutions.fork.icon = asset("137154309315164")
C.Evolutions.nova.icon = asset("74700613418984")
C.Evolutions.mortar.icon = asset("102526513710290")
C.Evolutions.ward.icon = asset("84302078954157")
C.Passives.wick.icon = asset("78134808089843")
C.Passives.gears.icon = asset("83140186666209")
C.Passives.cloak.icon = asset("105283352336163")
C.Passives.boots.icon = asset("99359052003169")
C.Passives.lodestone.icon = asset("138259036800410")
C.Passives.salve.icon = asset("104232617271466")
C.Fallbacks.broth.icon = asset("90503348998346")
C.Fallbacks.shard.icon = asset("106602300598518")
C.Weapons.whip.icon = asset("133785392467276")
C.Weapons.spore.icon = asset("111335644627442")
C.Weapons.geyser.icon = asset("82936679452014")
C.Weapons.skulls.icon = asset("104357297490517")
C.Weapons.beam.icon = asset("92334205699588")
C.Evolutions.whip.icon = asset("78130431223379")
C.Evolutions.spore.icon = asset("72472987286679")
C.Evolutions.geyser.icon = asset("123389683754664")
C.Evolutions.skulls.icon = asset("102049849335656")
C.Evolutions.beam.icon = asset("132445381171878")
C.Relics.starfall.icon = asset("117899817720432")
C.Relics.stillhour.icon = asset("100051787163348")
C.Relics.spirit.icon = asset("87844490377938")

C.AllIcons = {}
for _, group in { C.Weapons, C.Evolutions, C.Passives, C.Fallbacks, C.Relics } do
	for _, def in group do
		table.insert(C.AllIcons, def.icon)
	end
end

return C
