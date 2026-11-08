-- LAST LANTERN: owns player saves. Everything that changes gold, upgrades or unlocks
-- happens here. Runs are simulated on the client, so results are limited to what's possible.
local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local MarketplaceService = game:GetService("MarketplaceService")

local shared = ReplicatedStorage:WaitForChild("LastLantern")
local Meta = require(shared:WaitForChild("Meta"))
local Config = require(shared:WaitForChild("Config"))

local MAX_KILLS_PER_SECOND = 30
local AUTOSAVE_SECONDS = 45
local IS_STUDIO = RunService:IsStudio()

local store
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore("LastLanternSave_v1")
	end)
	if ok then
		store = result
	else
		warn("[LastLantern] Save storage is unavailable:", result)
	end
end

-- Studio-only stand-in for testing saves without publishing. It converts through JSON, as
-- real saving does, so unsavable data still shows up. Switch on with workspace attribute LL_MockStore.
if IS_STUDIO and workspace:GetAttribute("LL_MockStore") == true then
	local HttpService = game:GetService("HttpService")
	local memory = {}
	store = {
		GetAsync = function(_, key)
			return memory[key] and HttpService:JSONDecode(memory[key]) or nil
		end,
		UpdateAsync = function(_, key, transform)
			memory[key] = HttpService:JSONEncode(transform())
		end,
	}
end

local sessions = {} -- [player] = { profile, status, dirty, run }

local function keyFor(player)
	return "p_" .. player.UserId
end

local function validNumber(n)
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function today()
	return math.floor(os.time() / 86400)
end

---------------------------------------------------------------- load and save
local function reconcile(saved)
	local fresh = Meta.newProfile()
	if type(saved) ~= "table" then
		return fresh
	end
	for k, v in fresh do
		if saved[k] == nil then
			saved[k] = v
		end
	end
	return saved
end

local function loadProfile(player)
	if not store then
		return Meta.newProfile(), IS_STUDIO and "studio_off" or "blocked"
	end
	local lastError
	for attempt = 1, 3 do
		local ok, result = pcall(function()
			return store:GetAsync(keyFor(player))
		end)
		if ok then
			return reconcile(result), "ok"
		end
		lastError = result
		if IS_STUDIO then
			break -- Usually means API access is off; retrying won't help.
		end
		task.wait(attempt)
	end
	warn("[LastLantern] Could not load save for", player.Name, lastError)
	-- Never write over a save we failed to read: this session runs without saving.
	return Meta.newProfile(), IS_STUDIO and "studio_off" or "blocked"
end

local function saveProfile(player, s)
	if s.status ~= "ok" or not store then
		return false
	end
	local ok, err = pcall(function()
		store:UpdateAsync(keyFor(player), function()
			return s.profile
		end)
	end)
	if ok then
		s.dirty = false
	else
		warn("[LastLantern] Save failed for", player.Name, err)
	end
	return ok
end

-- Ownership comes from Roblox each session, not from the save, so it can't be edited or lost.
local function checkRelics(player, s)
	for id, relic in Config.Relics do
		if relic.passId ~= 0 and not s.relics[id] then
			local ok, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, relic.passId)
			end)
			if ok and owns then
				s.relics[id] = true
			elseif not ok then
				warn("[LastLantern] Could not check relic", id, owns)
			end
		end
	end
end

local function onJoin(player)
	local profile, status = loadProfile(player)
	if player.Parent then
		local s = { profile = profile, status = status, dirty = false, run = nil, relics = {} }
		checkRelics(player, s)
		sessions[player] = s
	end
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
	local s = sessions[player]
	if not (s and purchased) then
		return
	end
	for id, relic in Config.Relics do
		if relic.passId == passId then
			s.relics[id] = true
			-- Equip a new relic straight away, so it's ready for the next run.
			if s.profile.relic == "" then
				s.profile.relic = id
				s.dirty = true
			end
		end
	end
end)

Players.PlayerAdded:Connect(onJoin)
for _, player in Players:GetPlayers() do
	task.spawn(onJoin, player)
end

Players.PlayerRemoving:Connect(function(player)
	local s = sessions[player]
	if s then
		if s.dirty then
			saveProfile(player, s)
		end
		sessions[player] = nil
	end
end)

game:BindToClose(function()
	local pending = 0
	for player, s in sessions do
		if s.dirty then
			pending += 1
			task.spawn(function()
				saveProfile(player, s)
				pending -= 1
			end)
		end
	end
	local deadline = os.clock() + 20
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end)

task.spawn(function()
	while true do
		task.wait(AUTOSAVE_SECONDS)
		for player, s in sessions do
			if s.dirty then
				task.spawn(saveProfile, player, s)
			end
		end
	end
end)

---------------------------------------------------------------- daily missions
-- Everyone gets their own set each day, chosen from their user id and the date.
local function refreshMissions(player, s)
	local m = s.profile.missions
	if m.date == today() then
		return
	end
	local pool = table.clone(Meta.MissionOrder)
	local rng = Random.new(today() * 7919 + player.UserId % 100000)
	local ids = {}
	for _ = 1, Meta.MissionsPerDay do
		table.insert(ids, table.remove(pool, rng:NextInteger(1, #pool)))
	end
	s.profile.missions = { date = today(), ids = ids, progress = {}, claimed = {} }
	s.dirty = true
end

-- Counts from the client are capped to what the (already checked) run could really contain.
local function addMissionProgress(player, s, seconds, kills, evolutions, reported, hadChallenge)
	refreshMissions(player, s)
	if type(reported) ~= "table" then
		reported = {}
	end
	local function capped(key, limit)
		local n = reported[key]
		return validNumber(n) and math.floor(math.clamp(n, 0, limit)) or 0
	end
	local values = {
		kills = kills, seconds = math.floor(seconds), evolutions = evolutions,
		bosses = capped("bosses", seconds / 60),
		treasures = capped("treasures", seconds / 60),
		altars = capped("altars", seconds / 40),
		flares = capped("flares", math.min(kills / 40, seconds / 15)),
		dashes = capped("dashes", seconds / 3),
		streak = capped("streak", kills),
		challengeRuns = hadChallenge and seconds >= 60 and 1 or 0,
	}
	local m = s.profile.missions
	for _, id in m.ids do
		local def = Meta.Missions[id]
		local value = values[def.stat] or 0
		if def.max then
			m.progress[id] = math.max(m.progress[id] or 0, value)
		else
			m.progress[id] = (m.progress[id] or 0) + value
		end
	end
end

---------------------------------------------------------------- actions
local function fail(message)
	return { ok = false, error = message }
end

local Actions = {}

function Actions.GetProfile()
	return {}
end

function Actions.RefreshRelics(player, s)
	checkRelics(player, s)
	return {}
end

-- Equip an owned relic, or pass "" to go without one.
function Actions.EquipRelic(_, s, id)
	if id ~= "" and not (type(id) == "string" and s.relics[id]) then
		return fail("You don't own that relic.")
	end
	s.profile.relic = id
	s.dirty = true
	return {}
end

function Actions.ClaimMission(player, s, id)
	refreshMissions(player, s)
	local m = s.profile.missions
	local def = type(id) == "string" and Meta.Missions[id]
	if not def or not table.find(m.ids, id) then
		return fail("That isn't one of today's missions.")
	end
	if m.claimed[id] then
		return fail("Already claimed.")
	end
	if (m.progress[id] or 0) < def.need then
		return fail("Not finished yet.")
	end
	m.claimed[id] = true
	s.profile.gold += def.gold
	s.dirty = true
	return { message = def.name .. " complete: +" .. def.gold .. " gold" }
end

function Actions.SaveSettings(_, s, sound, quality)
	if type(sound) ~= "boolean" or (quality ~= "high" and quality ~= "low" and quality ~= "auto") then
		return fail("Bad settings.")
	end
	s.profile.settings = { sound = sound, quality = quality }
	s.dirty = true
	return {}
end

function Actions.BuyClass(_, s, id)
	local class = type(id) == "string" and Meta.Classes[id]
	if not class then
		return fail("Unknown character.")
	end
	if s.profile.classes[id] then
		return fail("You already own this character.")
	end
	if s.profile.gold < class.price then
		return fail("Not enough gold.")
	end
	s.profile.gold -= class.price
	s.profile.classes[id] = true
	s.profile.class = id
	s.dirty = true
	return { message = class.name .. " joins you!" }
end

function Actions.SelectClass(_, s, id)
	if type(id) ~= "string" or not s.profile.classes[id] then
		return fail("You don't own that character.")
	end
	s.profile.class = id
	s.dirty = true
	return {}
end

function Actions.BuyUpgrade(_, s, id)
	local u = type(id) == "string" and Meta.Upgrades[id]
	if not u then
		return fail("Unknown upgrade.")
	end
	local level = s.profile.upgrades[id] or 0
	if level >= u.max then
		return fail("Already at max level.")
	end
	local cost = Meta.upgradeCost(id, level)
	if s.profile.gold < cost then
		return fail("Not enough gold.")
	end
	s.profile.gold -= cost
	s.profile.upgrades[id] = level + 1
	s.dirty = true
	return { message = u.name .. " is now level " .. (level + 1) }
end

function Actions.BuyWeapon(_, s, id)
	local price = type(id) == "string" and Meta.WeaponPrices[id]
	if not price then
		return fail("Unknown weapon.")
	end
	if s.profile.weapons[id] then
		return fail("You already own this weapon.")
	end
	if s.profile.gold < price then
		return fail("Not enough gold.")
	end
	s.profile.gold -= price
	s.profile.weapons[id] = true
	s.profile.startWeapon = id
	s.dirty = true
	return { message = Config.Weapons[id].name .. " unlocked and equipped" }
end

function Actions.SelectWeapon(_, s, id)
	if type(id) ~= "string" or not s.profile.weapons[id] then
		return fail("You don't own that weapon yet.")
	end
	s.profile.startWeapon = id
	s.dirty = true
	return {}
end

function Actions.BuyItem(_, s, id)
	local item = type(id) == "string" and Meta.Items[id]
	if not item then
		return fail("Unknown item.")
	end
	if s.profile.gold < item.price then
		return fail("Not enough gold.")
	end
	s.profile.gold -= item.price
	s.profile.items[id] = (s.profile.items[id] or 0) + 1
	s.dirty = true
	return { message = item.name .. " added to your pack" }
end

function Actions.ClaimDaily(_, s)
	if s.profile.dailyDate >= today() then
		return fail("Come back tomorrow for your next reward.")
	end
	local gold = Meta.Daily[s.profile.dailyCount % #Meta.Daily + 1]
	s.profile.gold += gold
	s.profile.dailyCount += 1
	s.profile.dailyDate = today()
	s.dirty = true
	return { message = "+" .. gold .. " gold" }
end

function Actions.ClaimMilestone(_, s, chapterIndex, i)
	if not (validNumber(chapterIndex) and validNumber(i)) or not Meta.Chapters[chapterIndex] or not Meta.Milestones[i] then
		return fail("Unknown reward.")
	end
	local key = "c" .. chapterIndex .. "m" .. i
	if s.profile.claimed[key] then
		return fail("Already claimed.")
	end
	if (s.profile.best[tostring(chapterIndex)] or 0) < Meta.Milestones[i].at then
		return fail("Survive longer in this chapter to earn this.")
	end
	local gold = Meta.milestoneGold(chapterIndex, i)
	s.profile.claimed[key] = true
	s.profile.gold += gold
	s.dirty = true
	return { message = "+" .. gold .. " gold" }
end

function Actions.ClaimGoal(_, s, goalId, tierIndex)
	if type(goalId) ~= "string" or not validNumber(tierIndex) then
		return fail("Unknown reward.")
	end
	for _, goal in Meta.Goals do
		if goal.id == goalId then
			local tier = goal.tiers[tierIndex]
			if not tier then
				return fail("Unknown reward.")
			end
			local key = goalId .. tierIndex
			if s.profile.claimed[key] then
				return fail("Already claimed.")
			end
			if (s.profile[goal.stat] or 0) < tier.need then
				return fail("Not finished yet.")
			end
			s.profile.claimed[key] = true
			s.profile.gold += tier.gold
			s.dirty = true
			return { message = "+" .. tier.gold .. " gold" }
		end
	end
	return fail("Unknown reward.")
end

function Actions.StartRun(_, s, chapterIndex, boostList, options)
	if not validNumber(chapterIndex) or not Meta.Chapters[chapterIndex] then
		return fail("Unknown chapter.")
	end
	if chapterIndex > s.profile.unlocked then
		return fail("Clear the previous chapter first.")
	end
	local used = {}
	if type(boostList) == "table" then
		for _, id in boostList do
			if type(id) == "string" and Meta.Items[id] and not used[id] and (s.profile.items[id] or 0) > 0 then
				s.profile.items[id] -= 1
				used[id] = true
			end
		end
	end
	-- Run options: only valid challenges count, and Endless Night must have been earned.
	local mods = {}
	local endless = false
	if type(options) == "table" then
		if type(options.mods) == "table" then
			for _, id in options.mods do
				if type(id) == "string" and Meta.Modifiers[id] then
					mods[id] = true
				end
			end
		end
		endless = options.endless == true and s.profile.clearedAll and chapterIndex == #Meta.Chapters
	end
	-- One free run a day with a relic you don't own, so players can feel it before buying.
	local trialRelic
	if type(options) == "table" and type(options.trial) == "string" and Config.Relics[options.trial]
		and not s.relics[options.trial] and s.profile.relicTrialDate < today() then
		trialRelic = options.trial
		s.profile.relicTrialDate = today()
	end
	s.profile.runs += 1
	s.dirty = true
	s.run = { chapter = chapterIndex, boosts = used, started = os.clock(), mods = mods, endless = endless }
	return {
		run = {
			chapter = chapterIndex, weapon = s.profile.startWeapon, upgrades = s.profile.upgrades, boosts = used,
			relic = trialRelic or (s.relics[s.profile.relic] and s.profile.relic or nil),
			relicTrial = trialRelic ~= nil,
			class = s.profile.class, mods = mods, endless = endless,
		},
	}
end

function Actions.FinishRun(player, s, seconds, kills, evolutions, won, treasures, runStats)
	local run = s.run
	if not run then
		return fail("No run in progress.")
	end
	s.run = nil -- A run can only pay out once.
	if not (validNumber(seconds) and validNumber(kills) and validNumber(evolutions)) then
		return fail("Bad run result.")
	end

	-- Time can't exceed the real time since the run began (pausing only adds real time).
	local wall = os.clock() - run.started
	local noClamp = IS_STUDIO and workspace:GetAttribute("LL_NoClamp") == true
	local maxSeconds = run.endless and Config.EndlessMaxSeconds or Config.RunLength
	seconds = math.clamp(seconds, 0, noClamp and maxSeconds or math.min(wall + 3, maxSeconds))
	kills = math.floor(math.clamp(kills, 0, seconds * MAX_KILLS_PER_SECOND + 10))
	-- Evolving takes real play: at most one per 30 seconds survived.
	evolutions = math.floor(math.clamp(evolutions, 0, math.min(#Config.WeaponOrder, seconds / 30)))
	local didWin = won == true and seconds >= Config.RunLength - 1 and not run.endless

	local p = s.profile
	local fortune = Meta.keeperStats(p.upgrades).gold
	local gold = Meta.runGold(run.chapter, kills, seconds, didWin, fortune, run.boosts.goldrush == true)
	gold = math.floor(gold * (1 + Meta.modifierGold(run.mods)))
	-- The first Gilded Wisp appears after a minute, and about every 100 seconds after that.
	if validNumber(treasures) then
		treasures = math.floor(math.clamp(treasures, 0, seconds / 60))
		gold += math.floor(treasures * Config.TreasureGold * Meta.Chapters[run.chapter].gold)
	end
	p.gold += gold
	p.totalKills += kills
	p.totalEvos += evolutions
	local reported = type(runStats) == "table" and runStats or {}
	reported.treasures = treasures
	addMissionProgress(player, s, seconds, kills, evolutions, reported, next(run.mods) ~= nil)
	local key = tostring(run.chapter)
	if run.endless then
		p.endlessBest = math.max(p.endlessBest, math.floor(seconds))
	else
		p.best[key] = math.max(p.best[key] or 0, math.floor(seconds))
	end
	local unlockedChapter
	local unlockedEndless = false
	if didWin and run.chapter == #Meta.Chapters and not p.clearedAll then
		p.clearedAll = true
		unlockedEndless = true
	end
	if didWin then
		p.wins += 1
		if run.chapter == p.unlocked and p.unlocked < #Meta.Chapters then
			p.unlocked += 1
			unlockedChapter = Meta.Chapters[p.unlocked].name
		end
	end
	s.dirty = true
	task.spawn(saveProfile, player, s)
	return { gold = gold, won = didWin, seconds = seconds, unlockedChapter = unlockedChapter, unlockedEndless = unlockedEndless }
end

-- Studio-only helpers for testing. These do nothing in a live game.
if IS_STUDIO then
	function Actions.DevGrant(_, s, amount)
		if validNumber(amount) then
			s.profile.gold += amount
		end
		return {}
	end
	function Actions.DevSet(_, s, key, value)
		if type(key) == "string" and s.profile[key] ~= nil then
			s.profile[key] = value
		end
		return {}
	end
	function Actions.DevGrantRelic(_, s, id)
		if type(id) == "string" and Config.Relics[id] then
			s.relics[id] = true
		end
		return {}
	end
	function Actions.DevRejoin(player, s)
		if s.dirty then
			saveProfile(player, s)
		end
		sessions[player] = nil
		onJoin(player)
		return {}
	end
	function Actions.DevReset(player, s)
		s.profile = Meta.newProfile()
		s.run = nil
		s.dirty = true
		saveProfile(player, s)
		return {}
	end
end

---------------------------------------------------------------- remote
local Api = Instance.new("RemoteFunction")
Api.Name = "Api"
Api.OnServerInvoke = function(player, action, ...)
	local handler = type(action) == "string" and Actions[action]
	if not handler then
		return fail("Unknown request.")
	end
	local deadline = os.clock() + 15
	while not sessions[player] and os.clock() < deadline do
		task.wait(0.1)
	end
	local s = sessions[player]
	if not s then
		return fail("Your save isn't ready yet. Please try again.")
	end
	local ok, result = pcall(handler, player, s, ...)
	if not ok then
		warn("[LastLantern] Action failed:", action, result)
		return fail("Something went wrong. Please try again.")
	end
	result = result or {}
	if result.ok == nil then
		result.ok = true
	end
	s = sessions[player] or s
	refreshMissions(player, s)
	result.profile = s.profile
	result.status = s.status
	result.relics = s.relics
	result.trialReady = s.profile.relicTrialDate < today()
	result.dailyReady = s.profile.dailyDate < today()
	return result
end
Api.Parent = shared
