-- LAST LANTERN: lobby and progression data, shared by server and client.
-- All prices and rewards are tuned here. The server is what actually enforces them.
local Meta = {}

local function asset(id)
	return "rbxassetid://" .. id
end

Meta.Art = {
	coin = asset("81257097199216"),
	lock = asset("115577743271780"),
	chest = asset("120630732771401"),
	tabPlay = asset("107430012993519"),
	tabRewards = asset("139108062733760"),
	tabKeeper = asset("70884394969635"),
	tabShop = asset("116119667771819"),
}

-- hp / dmg / spawn scale the enemies; gold scales the rewards. Bosses appear in `bosses` order.
Meta.Chapters = {
	{
		name = "Lantern Hollow", blurb = "The last flame in the swamp. Learn to keep it burning.",
		icon = asset("103069037174522"), hp = 0.8, dmg = 0.8, spawn = 0.85, gold = 1,
		spawnAt = Vector2.new(0, 16), clock = 16.2, brightness = 2.2, tint = Color3.fromRGB(245, 242, 250), fly = Color3.fromRGB(255, 225, 130),
		bosses = { "Warden", "Matriarch", "HollowKing" },
	},
	{
		name = "Glowcap Grove", blurb = "Giant mushrooms light a forest full of hungry shades.",
		icon = asset("91811408944173"), hp = 1.2, dmg = 1.15, spawn = 1.1, gold = 1.4,
		spawnAt = Vector2.new(-95, -95), clock = 16.2, brightness = 2.2, tint = Color3.fromRGB(205, 245, 240), fly = Color3.fromRGB(120, 255, 215),
		bosses = { "Warden", "Matriarch", "Glowcap" },
	},
	{
		name = "Drowned Mire", blurb = "Black water, dead trees, and things that spit from the dark.",
		icon = asset("128007949510594"), hp = 1.55, dmg = 1.35, spawn = 1.2, gold = 1.9,
		spawnAt = Vector2.new(95, -95), clock = 16.3, brightness = 2.15, tint = Color3.fromRGB(205, 235, 205), fly = Color3.fromRGB(190, 255, 110),
		bosses = { "Matriarch", "Bell", "Leviathan" },
	},
	{
		name = "Old Graveyard", blurb = "The buried do not rest here. They get up and walk.",
		icon = asset("108981601759552"), hp = 2, dmg = 1.6, spawn = 1.3, gold = 2.5,
		spawnAt = Vector2.new(-95, 95), clock = 16.4, brightness = 2.25, tint = Color3.fromRGB(235, 210, 245), fly = Color3.fromRGB(215, 160, 255),
		bosses = { "Warden", "Bell", "GraveLord" },
	},
	{
		name = "Standing Stones", blurb = "Where the dark began. Few lanterns have come this far.",
		icon = asset("109389877966764"), hp = 2.6, dmg = 1.9, spawn = 1.45, gold = 3.4,
		spawnAt = Vector2.new(95, 95), clock = 16.5, brightness = 2.15, tint = Color3.fromRGB(200, 215, 255), fly = Color3.fromRGB(150, 205, 255),
		bosses = { "Matriarch", "Bell", "Colossus" },
	},
}

-- Survive this long in a chapter to unlock each reward chest.
Meta.Milestones = {
	{ at = 120, gold = 100 },
	{ at = 300, gold = 250 },
	{ at = 480, gold = 600 },
}

function Meta.milestoneGold(chapterIndex, i)
	return math.floor(Meta.Milestones[i].gold * Meta.Chapters[chapterIndex].gold / 5 + 0.5) * 5
end

-- Permanent upgrades, bought with gold on the Keeper tab.
Meta.Upgrades = {
	vitality = { name = "Vitality", icon = asset("77327995178197"), desc = "+10 max health", stat = "hp", per = 10, unit = "", base = 100, grow = 1.45, max = 10 },
	might = { name = "Might", icon = asset("118227013062813"), desc = "+4% damage", stat = "dmg", per = 0.04, unit = "%", base = 120, grow = 1.5, max = 10 },
	swift = { name = "Swiftness", icon = asset("76241422260815"), desc = "+2% move speed", stat = "speed", per = 0.02, unit = "%", base = 100, grow = 1.45, max = 10 },
	reach = { name = "Reach", icon = asset("121002693623359"), desc = "+8% pickup range", stat = "pickup", per = 0.08, unit = "%", base = 80, grow = 1.4, max = 10 },
	fortune = { name = "Fortune", icon = asset("92629822948465"), desc = "+6% gold from runs", stat = "gold", per = 0.06, unit = "%", base = 150, grow = 1.5, max = 10 },
	recovery = { name = "Recovery", icon = asset("132446936762227"), desc = "Heal 0.1 health per second", stat = "regen", per = 0.1, unit = "/s", base = 130, grow = 1.5, max = 10 },
}
Meta.UpgradeOrder = { "vitality", "might", "swift", "reach", "fortune", "recovery" }

function Meta.upgradeCost(id, level)
	local u = Meta.Upgrades[id]
	return math.floor(u.base * u.grow ^ level / 5 + 0.5) * 5
end

-- Total bonuses from a profile's upgrade levels.
function Meta.keeperStats(levels)
	local st = { hp = 0, dmg = 0, speed = 0, pickup = 0, gold = 0, regen = 0 }
	for id, u in Meta.Upgrades do
		st[u.stat] += u.per * (levels[id] or 0)
	end
	return st
end

-- Starting weapons unlocked in the Shop. Ember Bolt is free.
Meta.WeaponPrices = { ember = 0, orbit = 400, fork = 700, nova = 1000, mortar = 1400, ward = 1800 }

-- One-run boosts: buy in the Shop, switch on before a run on the Play tab.
Meta.Items = {
	headstart = { name = "Head Start", icon = asset("133017720680194"), desc = "Begin with 2 free upgrades.", price = 150 },
	secondflame = { name = "Second Flame", icon = asset("102116439413898"), desc = "Revive once at half health.", price = 300 },
	goldrush = { name = "Gold Rush", icon = asset("89444434647965"), desc = "+50% gold from this run.", price = 200 },
	reroll = { name = "Fate Dice", icon = asset("111006599425129"), desc = "3 rerolls of your upgrade cards.", price = 100 },
}
Meta.ItemOrder = { "headstart", "secondflame", "goldrush", "reroll" }

-- Daily rewards loop every 7 claims, and missing a day never resets your place.
Meta.Daily = { 100, 150, 200, 300, 400, 500, 1000 }

-- Long-term goals. `stat` is a lifetime total on the profile.
Meta.Goals = {
	{ id = "kills", name = "Shade Hunter", desc = "Defeat %d shades", stat = "totalKills", tiers = {
		{ need = 500, gold = 150 }, { need = 2000, gold = 300 }, { need = 5000, gold = 600 }, { need = 15000, gold = 1200 }, { need = 50000, gold = 3000 },
	} },
	{ id = "evos", name = "Awakener", desc = "Evolve %d weapons", stat = "totalEvos", tiers = {
		{ need = 1, gold = 200 }, { need = 5, gold = 500 }, { need = 20, gold = 1500 },
	} },
}

-- Gold paid at the end of a run. The server calls this, so the client can't choose the amount.
function Meta.runGold(chapterIndex, kills, seconds, won, fortuneBonus, goldRush)
	local base = kills * 0.25 + seconds * 0.15 + (won and 150 or 0)
	local total = base * Meta.Chapters[chapterIndex].gold * (1 + fortuneBonus) * (goldRush and 1.5 or 1)
	return math.floor(total + 0.5)
end

-- Daily missions: three are chosen each day. `stat` is added to after every run.
-- `max = true` means the best single run counts instead of a running total.
Meta.Missions = {
	kills1 = { name = "Thin the Horde", text = "Defeat 300 enemies", stat = "kills", need = 300, gold = 120 },
	kills2 = { name = "Slaughter", text = "Defeat 800 enemies", stat = "kills", need = 800, gold = 240 },
	time1 = { name = "Keep Burning", text = "Survive 5 minutes in total", stat = "seconds", need = 300, gold = 120 },
	time2 = { name = "Long Night", text = "Survive 12 minutes in total", stat = "seconds", need = 720, gold = 240 },
	boss = { name = "Giant Slayer", text = "Defeat 2 bosses", stat = "bosses", need = 2, gold = 180 },
	wisp = { name = "Gold Rush", text = "Catch 2 Gilded Wisps", stat = "treasures", need = 2, gold = 180 },
	altar = { name = "Faithful", text = "Complete 3 altars", stat = "altars", need = 3, gold = 150 },
	flare = { name = "Light It Up", text = "Use the Lantern Flare 4 times", stat = "flares", need = 4, gold = 130 },
	dash = { name = "Light on Your Feet", text = "Dash 25 times", stat = "dashes", need = 25, gold = 110 },
	streak = { name = "Unbroken", text = "Reach a 60 kill streak in one run", stat = "streak", need = 60, gold = 170, max = true },
	evolve = { name = "Awaken", text = "Evolve a weapon", stat = "evolutions", need = 1, gold = 170 },
	challenge = { name = "Glutton for Punishment", text = "Finish a run with a challenge on", stat = "challengeRuns", need = 1, gold = 150 },
}
Meta.MissionOrder = { "kills1", "kills2", "time1", "time2", "boss", "wisp", "altar", "flare", "dash", "streak", "evolve", "challenge" }
Meta.MissionsPerDay = 3

-- Characters: bought once with gold, chosen before a run.
Meta.Classes = {
	lantern = { name = "Lantern Keeper", price = 0, icon = Meta.Art.tabPlay, color = Color3.fromRGB(255, 180, 80), desc = "Balanced, with no drawbacks." },
	runner = { name = "Marsh Runner", price = 800, icon = Meta.Upgrades.swift.icon, color = Color3.fromRGB(120, 210, 255), desc = "+20% speed. Dash recharges 30% faster. -20 health.", speed = 0.2, dashMul = 0.7, hp = -20 },
	warden = { name = "Stone Warden", price = 1200, icon = Meta.Upgrades.vitality.icon, color = Color3.fromRGB(150, 220, 150), desc = "+60 health. Heals 0.3 per second. -12% speed.", hp = 60, regen = 0.3, speed = -0.12 },
	pyre = { name = "Pyre Witch", price = 1600, icon = Meta.Upgrades.might.icon, color = Color3.fromRGB(255, 100, 70), desc = "+20% damage. Flare charges 30% faster. -25 health.", dmg = 0.2, flareMul = 1.3, hp = -25 },
}
Meta.ClassOrder = { "lantern", "runner", "warden", "pyre" }

-- Optional challenges: harder runs that pay more gold. Bonuses add together.
Meta.Modifiers = {
	horde = { name = "The Horde", desc = "40% more enemies.", gold = 0.25, spawnMul = 1.4 },
	glass = { name = "Glass Lantern", desc = "40% less max health.", gold = 0.25, hpMul = 0.6 },
	restless = { name = "Restless Dead", desc = "Enemies move 20% faster.", gold = 0.25, enemySpeed = 1.2 },
	dim = { name = "Dim Light", desc = "25% less XP from gems.", gold = 0.25, xpMul = 0.75 },
}
Meta.ModifierOrder = { "horde", "glass", "restless", "dim" }

function Meta.modifierGold(mods)
	local total = 0
	for id in mods do
		local m = Meta.Modifiers[id]
		total += m and m.gold or 0
	end
	return total
end

function Meta.newProfile()
	return {
		v = 1, gold = 0, unlocked = 1, best = {}, claimed = {}, upgrades = {}, items = {},
		weapons = { ember = true }, startWeapon = "ember",
		dailyCount = 0, dailyDate = 0, totalKills = 0, totalEvos = 0, runs = 0, wins = 0,
		relic = "", relicTrialDate = 0, classes = { lantern = true }, class = "lantern", clearedAll = false, endlessBest = 0,
		settings = { sound = true, quality = "auto" },
		missions = { date = 0, ids = {}, progress = {}, claimed = {} },
	}
end

Meta.AllArt = {}
for _, id in Meta.Art do
	table.insert(Meta.AllArt, id)
end
for _, group in { Meta.Chapters, Meta.Upgrades, Meta.Items } do
	for _, def in group do
		table.insert(Meta.AllArt, def.icon)
	end
end

return Meta
