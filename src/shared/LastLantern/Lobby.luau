-- LAST LANTERN: the lobby. Every screen has one job:
-- Home starts a run, Hero makes you stronger, Shop sells things, Rewards hands out free gold.
-- The server owns the save, so every action asks the server, then redraws from its reply.
local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local MarketplaceService = game:GetService("MarketplaceService")
local Config = require(script.Parent.Config)
local Meta = require(script.Parent.Meta)
local V = require(script.Parent.Visuals)

local Lobby = {}

local AMBER = Color3.fromRGB(255, 186, 84)
local GOLD = Color3.fromRGB(255, 205, 80)
local INK = Color3.fromRGB(22, 19, 34)
local PANEL = Color3.fromRGB(36, 31, 54)
local PANEL_HI = Color3.fromRGB(62, 54, 90)
local TEXT = Color3.fromRGB(245, 238, 225)
local MUTED = Color3.fromRGB(190, 182, 206)
local GREEN = Color3.fromRGB(110, 225, 130)
local RED = Color3.fromRGB(240, 90, 100)
local DISABLED = Color3.fromRGB(78, 72, 96)
local DIMMED = Color3.fromRGB(110, 105, 125)

local TITLE_FONT = Enum.Font.FredokaOne
local BODY_FONT = Enum.Font.GothamMedium
local ROBUX = utf8.char(0xE002)

local QUICK = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SMOOTH = TweenInfo.new(0.26, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
local POP = TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local minText = 18

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function corner(parent, r)
	new("UICorner", { CornerRadius = UDim.new(0, r or 14) }, parent)
end

local function stroke(parent, color, thick)
	return new("UIStroke", { Color = color or PANEL_HI, Thickness = thick or 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, parent)
end

local function label(parent, props)
	props.BackgroundTransparency = 1
	props.Font = props.Font or TITLE_FONT
	props.TextColor3 = props.TextColor3 or TEXT
	props.TextSize = math.max(props.TextSize or minText, minText)
	return new("TextLabel", props, parent)
end

local function body(parent, props)
	props.Font = BODY_FONT
	props.TextWrapped = true
	props.TextColor3 = props.TextColor3 or MUTED
	return label(parent, props)
end

local function gradient(parent)
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 186, 205)) }, parent)
end

local function panel(parent, props)
	props.BackgroundColor3 = props.BackgroundColor3 or PANEL
	props.BorderSizePixel = 0
	local f = new("Frame", props, parent)
	corner(f, 18)
	gradient(f)
	return f
end

local function image(parent, id, props)
	props.BackgroundTransparency = 1
	props.Image = id
	return new("ImageLabel", props, parent)
end

local function commas(n)
	local s = tostring(math.floor(n))
	while true do
		local replaced, count = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
		s = replaced
		if count == 0 then
			return s
		end
	end
end

local function clock(seconds)
	seconds = math.floor(seconds or 0)
	return string.format("%d:%02d", seconds // 60, seconds % 60)
end

-- Layouts go too: each screen adds its own, and an old one would override it.
local function clearChildren(frame)
	for _, c in frame:GetChildren() do
		c:Destroy()
	end
end

local function grid(parent, cell, gap)
	return new("UIGridLayout", { CellSize = cell, CellPadding = gap or UDim2.fromOffset(14, 14), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center }, parent)
end

function Lobby.init(opts)
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local old = playerGui:FindFirstChild("LanternLobby")
	if old then
		old:Destroy()
	end

	local profile, saveStatus
	local dailyReady, trialReady = false, false
	local ownedRelics, relicPrices = {}, {}
	local tab = "play"
	local sections = { hero = "upgrades", shop = "relics", rewards = "today" }
	local chapter, chapterDir = 1, 0
	local selectedBoosts, runMods = {}, {}
	local runEndless = false
	local sheetKind
	local busy, animate = false, false
	local qualitySetting = "auto"
	local lastPress
	local pulseUpgrade
	local featuredIndex = 1
	local drawFeatured
	local pages, navButtons = {}, {}
	local refreshAll, requestRun, setTab, openSheet, act, buyRelic

	local gui = new("ScreenGui", { Name = "LanternLobby", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 8, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, playerGui)
	local root = new("Frame", { BackgroundColor3 = Color3.fromRGB(12, 10, 22), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Active = true }, gui)
	new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.5, 0.45), NumberSequenceKeypoint.new(1, 0.1) }) }, root)

	-- Everything is laid out on a fixed 1240x680 stage, then scaled to fit the screen.
	local stage = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1240, 680) }, gui)
	local stageScale = new("UIScale", {}, stage)

	local function tweenScale(s, value, info)
		TweenService:Create(s, info or QUICK, { Scale = value }):Play()
	end

	-- Buttons grow under the mouse and press in when clicked.
	local function polish(b)
		local s = b:FindFirstChildOfClass("UIScale") or new("UIScale", {}, b)
		b.MouseEnter:Connect(function()
			tweenScale(s, 1.04)
			V.play("tick")
		end)
		b.MouseLeave:Connect(function()
			tweenScale(s, 1)
		end)
		b.MouseButton1Down:Connect(function()
			tweenScale(s, 0.95)
		end)
		b.MouseButton1Up:Connect(function()
			tweenScale(s, UserInputService.TouchEnabled and 1 or 1.04)
		end)
	end

	local function onTap(b, fn)
		if fn then
			b.Activated:Connect(function()
				lastPress = b.AbsolutePosition + b.AbsoluteSize / 2
				fn()
			end)
		end
	end

	local function button(parent, props, fn)
		props.BackgroundColor3 = props.BackgroundColor3 or AMBER
		props.Font = TITLE_FONT
		props.TextColor3 = props.TextColor3 or INK
		props.TextSize = math.max(props.TextSize or 22, minText)
		props.AutoButtonColor = true
		props.BorderSizePixel = 0
		local b = new("TextButton", props, parent)
		corner(b, 16)
		polish(b)
		onTap(b, fn)
		return b
	end

	-- A card that is a button all over.
	local function tile(parent, props, fn)
		props.BackgroundColor3 = props.BackgroundColor3 or PANEL
		props.Text = ""
		props.AutoButtonColor = true
		props.BorderSizePixel = 0
		local b = new("TextButton", props, parent)
		corner(b, 18)
		gradient(b)
		polish(b)
		onTap(b, fn)
		return b
	end

	local function glowPulse(b, color)
		local glow = stroke(b, color, 2)
		glow.Transparency = 0.1
		TweenService:Create(glow, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Thickness = 7, Transparency = 0.75 }):Play()
	end

	local function pop(obj, order)
		if not animate then
			return
		end
		local s = obj:FindFirstChildOfClass("UIScale") or new("UIScale", {}, obj)
		s.Scale = 0.82
		task.delay((order or 0) * 0.04, function()
			if s.Parent then
				tweenScale(s, 1, POP)
			end
		end)
	end

	---------------------------------------------- top bar: gold on the left, the screen's name in the middle
	local goldPill = panel(stage, { Position = UDim2.fromOffset(8, 6), Size = UDim2.fromOffset(220, 52) })
	stroke(goldPill, AMBER, 2)
	local goldScale = new("UIScale", {}, goldPill)
	local goldCoin = image(goldPill, Meta.Art.coin, { Position = UDim2.fromOffset(8, 7), Size = UDim2.fromOffset(38, 38) })
	local goldText = label(goldPill, { Position = UDim2.fromOffset(52, 0), Size = UDim2.new(1, -66, 1, 0), TextSize = 30, TextXAlignment = Enum.TextXAlignment.Right, Text = "..." })
	local titleText = label(stage, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromOffset(620, 44), TextSize = 40, TextColor3 = AMBER, TextStrokeTransparency = 0.5, Text = Config.Title })
	local subText = body(stage, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 40), Size = UDim2.fromOffset(620, 26), TextColor3 = TEXT, TextStrokeTransparency = 0.6, Text = "" })
	local notice = body(stage, { Position = UDim2.fromOffset(236, 6), Size = UDim2.fromOffset(150, 52), TextColor3 = Color3.fromRGB(255, 200, 120), TextXAlignment = Enum.TextXAlignment.Left, Text = "" })
	button(stage, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 6), Size = UDim2.fromOffset(120, 52), BackgroundColor3 = PANEL_HI, TextColor3 = TEXT, Text = "SETTINGS", TextSize = 18 }, function()
		openSheet("settings")
	end)
	button(stage, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -136, 0, 6), Size = UDim2.fromOffset(100, 52), BackgroundColor3 = PANEL_HI, TextColor3 = TEXT, Text = "CODEX", TextSize = 18 }, function()
		openSheet("codex")
	end)

	local TITLES = {
		play = { Config.Title, "" },
		hero = { "YOUR HERO", "Make yourself stronger, for every run" },
		shop = { "SHOP", "Get powerful items" },
		rewards = { "FREE REWARDS", "Collect your free gold" },
	}

	local shownGold, goldToken = nil, 0
	local function showGold(target)
		if shownGold == nil then
			shownGold = target
			goldText.Text = commas(target)
			return
		end
		if shownGold == target then
			return
		end
		goldToken += 1
		local token, from, start = goldToken, shownGold, os.clock()
		shownGold = target
		task.spawn(function()
			while token == goldToken do
				local k = math.min(1, (os.clock() - start) / 0.55)
				goldText.Text = commas(from + (target - from) * (1 - (1 - k) ^ 2))
				if k >= 1 then
					return
				end
				task.wait()
			end
		end)
	end

	---------------------------------------------- pages and big bottom tabs
	local content = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 70), Size = UDim2.fromOffset(1240, 520) }, stage)
	for _, name in { "play", "hero", "shop", "rewards" } do
		pages[name] = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = name == "play" }, content)
	end

	local navBar = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 596), Size = UDim2.fromOffset(1240, 80) }, stage)
	local navGlow = new("Frame", { BackgroundColor3 = PANEL_HI, BorderSizePixel = 0, Size = UDim2.fromOffset(301, 80), ZIndex = 2 }, navBar)
	corner(navGlow, 20)
	stroke(navGlow, AMBER, 3)
	local NAV = {
		{ id = "play", name = "HOME", art = Meta.Art.tabPlay },
		{ id = "hero", name = "HERO", art = Meta.Art.tabKeeper },
		{ id = "shop", name = "SHOP", art = Meta.Art.tabShop },
		{ id = "rewards", name = "REWARDS", art = Meta.Art.tabRewards },
	}
	for i, t in NAV do
		local b = new("TextButton", { BackgroundColor3 = PANEL, BackgroundTransparency = 0.1, BorderSizePixel = 0, Position = UDim2.fromOffset((i - 1) * 313, 0), Size = UDim2.fromOffset(301, 80), Text = "", AutoButtonColor = false }, navBar)
		corner(b, 20)
		polish(b)
		local holder = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset((i - 1) * 313, 0), Size = UDim2.fromOffset(301, 80), ZIndex = 3 }, navBar)
		image(holder, t.art, { Position = UDim2.fromOffset(18, 10), Size = UDim2.fromOffset(60, 60) })
		label(holder, { Position = UDim2.fromOffset(92, 0), Size = UDim2.new(1, -96, 1, 0), TextSize = 30, TextXAlignment = Enum.TextXAlignment.Left, Text = t.name })
		local badge = new("Frame", { BackgroundColor3 = RED, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0.5, 0), Size = UDim2.fromOffset(38, 38), Visible = false, ZIndex = 4 }, holder)
		corner(badge, 19)
		local badgeText = label(badge, { Size = UDim2.fromScale(1, 1), TextSize = 22, Text = "" })
		b.Activated:Connect(function()
			setTab(t.id)
		end)
		navButtons[t.id] = { x = (i - 1) * 313, badge = badge, badgeText = badgeText }
	end

	---------------------------------------------- sheet
	local sheetDim = new("TextButton", { BackgroundColor3 = Color3.fromRGB(6, 4, 12), BackgroundTransparency = 0.28, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Text = "", AutoButtonColor = false, ZIndex = 20, Visible = false }, gui)
	local sheetHolder = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(1160, 640) }, sheetDim)
	local sheetScale = new("UIScale", {}, sheetHolder)
	local sheetPanel = new("TextButton", { BackgroundColor3 = PANEL, BorderSizePixel = 0, Text = "", AutoButtonColor = false, Size = UDim2.fromScale(1, 1) }, sheetHolder)
	corner(sheetPanel, 22)
	stroke(sheetPanel, AMBER, 3)
	local sheetTitle = label(sheetPanel, { Position = UDim2.fromOffset(28, 8), Size = UDim2.new(1, -220, 0, 52), TextSize = 36, TextColor3 = AMBER, TextXAlignment = Enum.TextXAlignment.Left, Text = "" })
	local sheetBody = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(20, 64), Size = UDim2.new(1, -40, 1, -76) }, sheetPanel)

	local function closeSheet()
		sheetKind = nil
		sheetDim.Visible = false
		V.play("click")
		animate = true
		refreshAll()
	end
	sheetDim.Activated:Connect(closeSheet)
	button(sheetPanel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 10), Size = UDim2.fromOffset(170, 50), BackgroundColor3 = GREEN, Text = "DONE", TextSize = 26 }, closeSheet)

	---------------------------------------------- toast and flying coins
	local topLayer = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 40 }, gui)
	local toastPill = new("Frame", { BackgroundColor3 = INK, BackgroundTransparency = 0.05, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -90), Size = UDim2.fromOffset(700, 58), Visible = false }, topLayer)
	corner(toastPill, 16)
	local toastStroke = stroke(toastPill, GREEN, 2)
	local toastScale = new("UIScale", {}, toastPill)
	local toastLabel = label(toastPill, { Size = UDim2.fromScale(1, 1), TextSize = 26, Text = "" })
	local toastToken = 0
	local function toast(message, color)
		toastToken += 1
		local token = toastToken
		toastLabel.Text = message
		toastLabel.TextColor3 = color or GREEN
		toastStroke.Color = color or GREEN
		toastPill.Visible = true
		task.delay(2.2, function()
			if token == toastToken then
				toastPill.Visible = false
			end
		end)
	end

	local function bumpGold()
		goldScale.Scale = 1.18
		tweenScale(goldScale, 1, POP)
	end

	local function flyCoins()
		local from = lastPress or (topLayer.AbsoluteSize / 2)
		local to = goldCoin.AbsolutePosition + goldCoin.AbsoluteSize / 2
		local size = math.max(22, 34 * stageScale.Scale)
		for i = 1, 8 do
			local coin = new("ImageLabel", { BackgroundTransparency = 1, Image = Meta.Art.coin, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(size, size), Position = UDim2.fromOffset(from.X + math.random(-40, 40), from.Y + math.random(-30, 30)) }, topLayer)
			task.delay((i - 1) * 0.045, function()
				local t = TweenService:Create(coin, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.fromOffset(to.X, to.Y), Size = UDim2.fromOffset(size * 0.6, size * 0.6) })
				t.Completed:Connect(function()
					coin:Destroy()
					bumpGold()
					V.play("tick", 1.3)
				end)
				t:Play()
			end)
		end
	end

	local function rescale()
		local v = workspace.CurrentCamera.ViewportSize
		local s = math.clamp(math.min(v.X / 1260, v.Y / 700), 0.4, 1.6)
		minText = s < 0.7 and 21 or 18
		stageScale.Scale = s
		sheetScale.Scale = s
		toastScale.Scale = s
		toastPill.Position = UDim2.new(0.5, 0, 1, -100 * s)
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

	---------------------------------------------- talking to the server
	local function applyResponse(res)
		profile = res.profile
		saveStatus = res.status
		dailyReady = res.dailyReady
		trialReady = res.trialReady
		ownedRelics = res.relics or ownedRelics
	end

	act = function(action, ...)
		if busy then
			return nil
		end
		busy = true
		local before = profile and profile.gold
		local res = opts.api(action, ...)
		busy = false
		if res and res.profile then
			applyResponse(res)
		end
		if not res or not res.ok then
			toast(res and res.error or "Couldn't reach the server.", RED)
			V.play("deny")
		else
			if res.message then
				toast(res.message)
			end
			if before and profile.gold > before then
				flyCoins()
				V.play("chest")
			elseif before and profile.gold < before then
				bumpGold()
				V.play("chest")
			elseif action ~= "StartRun" then
				V.play("click")
			end
		end
		refreshAll()
		return res
	end

	local function canAfford(cost)
		return profile.gold >= cost
	end

	-- A row of big section buttons at the top of a screen.
	local function sectionButtons(page, tabName, list)
		local width = 250
		local x = (1240 - (#list * width + (#list - 1) * 14)) / 2
		for i, s in list do
			local on = sections[tabName] == s[1]
			button(page, { Position = UDim2.fromOffset(x + (i - 1) * (width + 14), 0), Size = UDim2.fromOffset(width, 58), TextSize = 26, BackgroundColor3 = on and AMBER or PANEL, TextColor3 = on and INK or TEXT, Text = s[2] }, function()
				if not on then
					sections[tabName] = s[1]
					animate = true
					V.play("click")
					refreshAll()
				end
			end)
		end
		return new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 68), Size = UDim2.fromOffset(1240, 452) }, page)
	end

	---------------------------------------------- buying relics: one tap to Roblox's own prompt
	local function fetchPrices()
		for id, relic in Config.Relics do
			if relic.passId ~= 0 and not relicPrices[id] then
				task.spawn(function()
					local ok, info = pcall(function()
						return MarketplaceService:GetProductInfo(relic.passId, Enum.InfoType.GamePass)
					end)
					if ok and info and info.PriceInRobux then
						relicPrices[id] = info.PriceInRobux
						refreshAll()
					end
				end)
			end
		end
	end

	buyRelic = function(id)
		local relic = Config.Relics[id]
		if relic.passId ~= 0 then
			MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, relic.passId)
		elseif RunService:IsStudio() then
			-- No pass exists yet, so Studio grants it for testing.
			act("DevGrantRelic", id)
			act("EquipRelic", id)
			toast(relic.name .. " unlocked for this test")
		else
			toast("Coming soon!", AMBER)
		end
	end

	local function buyText(id)
		local relic = Config.Relics[id]
		if relic.passId == 0 then
			return RunService:IsStudio() and "BUY (TEST)" or "SOON"
		end
		return relicPrices[id] and ("BUY  " .. ROBUX .. " " .. commas(relicPrices[id])) or ("BUY  " .. ROBUX)
	end

	-- Try a relic free: starts a run straight away.
	local function tryRelic(id)
		requestRun(id)
	end

	---------------------------------------------- HOME
	local function avatarView(parent, props)
		return pcall(function()
			local char = Players.LocalPlayer.Character
			local was = char.Archivable
			char.Archivable = true
			local clone = char:Clone()
			char.Archivable = was
			for _, d in clone:GetDescendants() do
				if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("Highlight") then
					d:Destroy()
				elseif d:IsA("BasePart") then
					d.Anchored = true
				elseif d:IsA("Humanoid") then
					d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				end
			end
			props.BackgroundTransparency = 1
			props.Ambient = Color3.fromRGB(150, 145, 170)
			props.LightColor = Color3.fromRGB(255, 225, 180)
			props.LightDirection = Vector3.new(-1, -1, -1)
			local view = new("ViewportFrame", props, parent)
			local world = new("WorldModel", {}, view)
			clone.Parent = world
			local cam = new("Camera", { FieldOfView = 34 }, view)
			view.CurrentCamera = cam
			local boxCf, boxSize = clone:GetBoundingBox()
			local center = boxCf.Position
			local dist = boxSize.Y * 1.8 + 2
			local conn
			local function place()
				local a = os.clock() * 0.6
				cam.CFrame = CFrame.lookAt(center + boxCf:VectorToWorldSpace(Vector3.new(math.sin(a) * dist, boxSize.Y * 0.1, math.cos(a) * dist)), center)
			end
			place()
			conn = RunService.RenderStepped:Connect(function()
				if not view.Parent then
					conn:Disconnect()
					return
				end
				place()
			end)
		end)
	end

	local featuredFrame

	drawFeatured = function()
		if not featuredFrame or not featuredFrame.Parent then
			return
		end
		clearChildren(featuredFrame)
		corner(featuredFrame, 18)
		gradient(featuredFrame)
		glowPulse(featuredFrame, GOLD)
		local unowned = {}
		for _, id in Config.RelicOrder do
			if not ownedRelics[id] then
				table.insert(unowned, id)
			end
		end
		if #unowned == 0 then
			-- Everything owned: show what's equipped, and let them change it.
			local r = ownedRelics[profile.relic] and Config.Relics[profile.relic]
			label(featuredFrame, { Position = UDim2.fromOffset(0, 14), Size = UDim2.new(1, 0, 0, 30), TextSize = 22, TextColor3 = GOLD, Text = "YOUR RELIC" })
			if r then
				image(featuredFrame, r.icon, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 56), Size = UDim2.fromOffset(190, 190) })
			end
			label(featuredFrame, { Position = UDim2.fromOffset(8, 254), Size = UDim2.new(1, -16, 0, 40), TextSize = 28, TextWrapped = true, Text = r and r.name or "None equipped" })
			button(featuredFrame, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.new(1, -28, 0, 78), TextSize = 28, Text = "CHANGE" }, function()
				openSheet("loadout")
			end)
			return
		end
		local id = unowned[(featuredIndex - 1) % #unowned + 1]
		local relic = Config.Relics[id]
		label(featuredFrame, { Position = UDim2.fromOffset(0, 12), Size = UDim2.new(1, 0, 0, 30), TextSize = 22, TextColor3 = GOLD, Text = "EXCLUSIVE POWER" })
		local pic = image(featuredFrame, relic.icon, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 46), Size = UDim2.fromOffset(170, 170) })
		local picScale = new("UIScale", { Scale = 0.85 }, pic)
		tweenScale(picScale, 1, POP)
		label(featuredFrame, { Position = UDim2.fromOffset(6, 218), Size = UDim2.new(1, -12, 0, 40), TextSize = 28, TextScaled = false, Text = relic.name })
		body(featuredFrame, { Position = UDim2.fromOffset(14, 258), Size = UDim2.new(1, -28, 0, 96), TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = TEXT, Text = relic.short })
		if trialReady then
			button(featuredFrame, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -94), Size = UDim2.new(1, -28, 0, 56), BackgroundColor3 = GREEN, TextSize = 24, Text = "TRY FREE" }, function()
				tryRelic(id)
			end)
		end
		button(featuredFrame, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.new(1, -28, 0, 72), BackgroundColor3 = GOLD, TextSize = 30, Text = buyText(id) }, function()
			buyRelic(id)
		end)
	end

	local function drawPlay()
		local page = pages.play
		clearChildren(page)
		local ch = Meta.Chapters[chapter]
		local locked = chapter > profile.unlocked
		local best = profile.best[tostring(chapter)] or 0
		fetchPrices()

		-- Left: you. Tap to change what you take into the run.
		local class = Meta.Classes[profile.class]
		local hero = tile(page, { Position = UDim2.fromOffset(0, 0), Size = UDim2.fromOffset(280, 390) }, function()
			openSheet("loadout")
		end)
		pop(hero, 0)
		stroke(hero, class.color, 2)
		if not avatarView(hero, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 2), Size = UDim2.fromOffset(240, 240) }) then
			image(hero, class.icon, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 30), Size = UDim2.fromOffset(180, 180) })
		end
		label(hero, { Position = UDim2.fromOffset(6, 240), Size = UDim2.new(1, -12, 0, 40), TextSize = 26, TextColor3 = class.color, Text = class.name })
		local change = new("Frame", { BackgroundColor3 = AMBER, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.new(1, -28, 0, 70) }, hero)
		corner(change, 16)
		label(change, { Size = UDim2.fromScale(1, 1), TextSize = 26, TextColor3 = INK, Text = "GET READY" })

		-- Under it, a free gift whenever one is waiting.
		if dailyReady then
			local gift = tile(page, { Position = UDim2.fromOffset(0, 400), Size = UDim2.fromOffset(280, 120), BackgroundColor3 = PANEL_HI }, function()
				act("ClaimDaily")
			end)
			pop(gift, 1)
			glowPulse(gift, GREEN)
			image(gift, Meta.Art.tabRewards, { Position = UDim2.fromOffset(10, 15), Size = UDim2.fromOffset(90, 90) })
			label(gift, { Position = UDim2.fromOffset(104, 14), Size = UDim2.fromOffset(170, 50), TextSize = 28, TextColor3 = GREEN, Text = "FREE GIFT" })
			label(gift, { Position = UDim2.fromOffset(104, 62), Size = UDim2.fromOffset(170, 40), TextSize = 22, Text = "Tap to open" })
		else
			local next = tile(page, { Position = UDim2.fromOffset(0, 400), Size = UDim2.fromOffset(280, 120) }, function()
				setTab("rewards")
			end)
			pop(next, 1)
			local done = 0
			for _, mid in profile.missions.ids do
				if profile.missions.claimed[mid] then
					done += 1
				end
			end
			label(next, { Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 40), TextSize = 26, Text = "MISSIONS" })
			label(next, { Position = UDim2.fromOffset(0, 62), Size = UDim2.new(1, 0, 0, 40), TextSize = 28, TextColor3 = AMBER, Text = done .. " of " .. #profile.missions.ids .. " done" })
		end

		-- Right: the featured Robux relic.
		featuredFrame = new("Frame", { BackgroundColor3 = Color3.fromRGB(58, 42, 30), BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(280, 520) }, page)
		drawFeatured()

		-- Centre: the chapter, and the one big button.
		local center = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(292, 0), Size = UDim2.fromOffset(656, 520) }, page)
		local function goTo(delta)
			local index = chapter + delta
			if Meta.Chapters[index] then
				chapterDir = delta
				chapter = index
				V.play("click")
				refreshAll()
			end
		end
		local art = image(center, ch.icon, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 0), Size = UDim2.fromOffset(320, 320), ZIndex = 2 })
		if locked then
			art.ImageColor3 = Color3.fromRGB(100, 95, 115)
			image(art, Meta.Art.lock, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(120, 120) })
		end
		if chapterDir ~= 0 then
			local artScale = new("UIScale", { Scale = 0.86 }, art)
			art.Position = UDim2.new(0.5, chapterDir * 90, 0, 0)
			TweenService:Create(art, SMOOTH, { Position = UDim2.new(0.5, 0, 0, 0) }):Play()
			tweenScale(artScale, 1, POP)
			chapterDir = 0
		end
		if chapter > 1 then
			button(center, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 14, 0, 160), Size = UDim2.fromOffset(100, 130), Text = "<", TextSize = 60 }, function()
				goTo(-1)
			end)
		end
		if chapter < #Meta.Chapters then
			button(center, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0, 160), Size = UDim2.fromOffset(100, 130), Text = ">", TextSize = 60 }, function()
				goTo(1)
			end)
		end
		label(center, { Position = UDim2.fromOffset(0, 322), Size = UDim2.new(1, 0, 0, 48), TextSize = 40, TextStrokeTransparency = 0.5, Text = ch.name })
		label(center, { Position = UDim2.fromOffset(0, 370), Size = UDim2.new(1, 0, 0, 34), TextSize = 24, TextColor3 = locked and RED or AMBER, TextStrokeTransparency = 0.6,
			Text = locked and ("Clear " .. Meta.Chapters[chapter - 1].name .. " first") or ("Chapter " .. chapter .. "   -   Best " .. clock(best) .. " of " .. clock(Config.RunLength)) })
		local isEndless = runEndless and chapter == #Meta.Chapters and profile.clearedAll
		local play = button(center, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.fromOffset(600, 106), TextSize = isEndless and 42 or 66,
			BackgroundColor3 = locked and DISABLED or AMBER, TextColor3 = locked and MUTED or INK, Text = locked and "LOCKED" or (isEndless and "ENDLESS NIGHT" or "PLAY") }, function()
			if locked then
				V.play("deny")
			else
				requestRun()
			end
		end)
		if not locked then
			glowPulse(play, AMBER)
		end
	end

	---------------------------------------------- HERO
	local function drawHero()
		local page = pages.hero
		clearChildren(page)
		local section = sectionButtons(page, "hero", { { "upgrades", "UPGRADES" }, { "characters", "CHARACTERS" }, { "weapons", "WEAPONS" } })

		if sections.hero == "upgrades" then
			grid(section, UDim2.fromOffset(404, 218))
			for i, id in Meta.UpgradeOrder do
				local u = Meta.Upgrades[id]
				local level = profile.upgrades[id] or 0
				local maxed = level >= u.max
				local cost = not maxed and Meta.upgradeCost(id, level)
				local afford = maxed or canAfford(cost)
				local card = tile(section, { LayoutOrder = i }, function()
					if maxed then
						V.play("deny")
					elseif not afford then
						toast("Not enough gold yet. Play to earn more!", RED)
						V.play("deny")
					else
						pulseUpgrade = id
						act("BuyUpgrade", id)
					end
				end)
				pop(card, i)
				if afford and not maxed then
					stroke(card, AMBER, 3)
				end
				if pulseUpgrade == id then
					pulseUpgrade = nil
					local s = card:FindFirstChildOfClass("UIScale")
					s.Scale = 1.1
					tweenScale(s, 1, POP)
				end
				image(card, u.icon, { Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(110, 110) })
				label(card, { Position = UDim2.fromOffset(136, 14), Size = UDim2.fromOffset(180, 40), TextSize = 30, TextXAlignment = Enum.TextXAlignment.Left, Text = u.name })
				label(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Size = UDim2.fromOffset(90, 40), TextSize = 26, TextColor3 = AMBER, TextXAlignment = Enum.TextXAlignment.Right, Text = "Lv " .. level })
				body(card, { Position = UDim2.fromOffset(136, 56), Size = UDim2.fromOffset(256, 68), TextSize = 20, TextColor3 = TEXT, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = u.desc })
				local bar = new("Frame", { BackgroundColor3 = afford and not maxed and AMBER or DISABLED, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(1, -28, 0, 72) }, card)
				corner(bar, 16)
				label(bar, { Size = UDim2.fromScale(1, 1), TextSize = 32, TextColor3 = (maxed or not afford) and MUTED or INK, Text = maxed and "MAX" or ("       " .. commas(cost)) })
				if not maxed then
					image(bar, Meta.Art.coin, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, -50, 0.5, 0), Size = UDim2.fromOffset(42, 42) })
				end
			end
		elseif sections.hero == "characters" then
			grid(section, UDim2.fromOffset(610, 218))
			for i, id in Meta.ClassOrder do
				local c = Meta.Classes[id]
				local owned = profile.classes[id]
				local chosen = profile.class == id
				local card = panel(section, { LayoutOrder = i })
				pop(card, i)
				stroke(card, chosen and GREEN or PANEL_HI, chosen and 4 or 2)
				local pic = image(card, c.icon, { Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(110, 110) })
				if not owned then
					pic.ImageColor3 = DIMMED
				end
				label(card, { Position = UDim2.fromOffset(136, 12), Size = UDim2.fromOffset(460, 40), TextSize = 30, TextColor3 = c.color, TextXAlignment = Enum.TextXAlignment.Left, Text = c.name })
				body(card, { Position = UDim2.fromOffset(136, 54), Size = UDim2.fromOffset(460, 70), TextSize = 20, TextColor3 = TEXT, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = c.desc })
				local afford = canAfford(c.price)
				local b = button(card, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(1, -28, 0, 72), TextSize = 30,
					BackgroundColor3 = chosen and GREEN or (owned and PANEL_HI or (afford and AMBER or DISABLED)), TextColor3 = chosen and INK or (owned and TEXT or (afford and INK or MUTED)),
					Text = chosen and "SELECTED" or (owned and "SELECT" or ("       " .. commas(c.price))) }, function()
					act(owned and "SelectClass" or "BuyClass", id)
				end)
				if not owned then
					image(b, Meta.Art.coin, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, -50, 0.5, 0), Size = UDim2.fromOffset(42, 42) })
				end
			end
		else
			grid(section, UDim2.fromOffset(404, 218))
			for i, id in Config.WeaponOrder do
				local spec = Config.Weapons[id]
				local price = Meta.WeaponPrices[id]
				local owned = profile.weapons[id]
				local chosen = profile.startWeapon == id
				local card = panel(section, { LayoutOrder = i })
				pop(card, i)
				stroke(card, chosen and GREEN or PANEL_HI, chosen and 4 or 2)
				local pic = image(card, spec.icon, { Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(110, 110) })
				if not owned then
					pic.ImageColor3 = DIMMED
				end
				label(card, { Position = UDim2.fromOffset(136, 12), Size = UDim2.fromOffset(258, 40), TextSize = 28, TextXAlignment = Enum.TextXAlignment.Left, Text = spec.name })
				body(card, { Position = UDim2.fromOffset(136, 54), Size = UDim2.fromOffset(256, 70), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = spec.desc })
				local afford = owned or canAfford(price)
				local b = button(card, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(1, -28, 0, 72), TextSize = 30,
					BackgroundColor3 = chosen and GREEN or (owned and PANEL_HI or (afford and AMBER or DISABLED)), TextColor3 = chosen and INK or (owned and TEXT or (afford and INK or MUTED)),
					Text = chosen and "EQUIPPED" or (owned and "EQUIP" or ("       " .. commas(price))) }, function()
					act(owned and "SelectWeapon" or "BuyWeapon", id)
				end)
				if not owned then
					image(b, Meta.Art.coin, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, -50, 0.5, 0), Size = UDim2.fromOffset(42, 42) })
				end
			end
		end
	end

	---------------------------------------------- SHOP
	local function drawShop()
		local page = pages.shop
		clearChildren(page)
		fetchPrices()
		local section = sectionButtons(page, "shop", { { "relics", "RELICS" }, { "boosts", "BOOSTS" } })
		if sections.shop == "relics" then
			grid(section, UDim2.fromOffset(400, 448))
			for i, id in Config.RelicOrder do
				local relic = Config.Relics[id]
				local owned = ownedRelics[id]
				local equipped = owned and profile.relic == id
				local card = new("Frame", { BackgroundColor3 = Color3.fromRGB(58, 42, 30), BorderSizePixel = 0, LayoutOrder = i }, section)
				corner(card, 18)
				gradient(card)
				pop(card, i)
				stroke(card, equipped and GREEN or GOLD, equipped and 4 or 3)
				image(card, relic.icon, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 10), Size = UDim2.fromOffset(170, 170) })
				label(card, { Position = UDim2.fromOffset(6, 182), Size = UDim2.new(1, -12, 0, 42), TextSize = 34, Text = relic.name })
				body(card, { Position = UDim2.fromOffset(16, 226), Size = UDim2.new(1, -32, 0, 72), TextSize = 21, TextColor3 = TEXT, TextYAlignment = Enum.TextYAlignment.Top, Text = relic.short })
				if owned then
					button(card, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.new(1, -28, 0, 84), TextSize = 34, BackgroundColor3 = equipped and GREEN or PANEL_HI, TextColor3 = equipped and INK or TEXT, Text = equipped and "EQUIPPED" or "EQUIP" }, function()
						act("EquipRelic", equipped and "" or id)
					end)
				else
					if trialReady then
						button(card, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -94), Size = UDim2.new(1, -28, 0, 46), BackgroundColor3 = GREEN, TextSize = 24, Text = "TRY FREE FOR ONE RUN" }, function()
							tryRelic(id)
						end)
					end
					local b = button(card, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -14), Size = UDim2.new(1, -28, 0, 74), TextSize = 36, BackgroundColor3 = GOLD, Text = buyText(id) }, function()
						buyRelic(id)
					end)
					glowPulse(b, GOLD)
				end
			end
		else
			grid(section, UDim2.fromOffset(610, 218))
			for i, id in Meta.ItemOrder do
				local item = Meta.Items[id]
				local stock = profile.items[id] or 0
				local card = panel(section, { LayoutOrder = i })
				pop(card, i)
				image(card, item.icon, { Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(110, 110) })
				label(card, { Position = UDim2.fromOffset(136, 12), Size = UDim2.fromOffset(340, 40), TextSize = 30, TextXAlignment = Enum.TextXAlignment.Left, Text = item.name })
				label(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 12), Size = UDim2.fromOffset(120, 40), TextSize = 24, TextColor3 = stock > 0 and GREEN or MUTED, TextXAlignment = Enum.TextXAlignment.Right, Text = "You have " .. stock })
				body(card, { Position = UDim2.fromOffset(136, 56), Size = UDim2.fromOffset(460, 66), TextSize = 21, TextColor3 = TEXT, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = item.desc })
				local afford = canAfford(item.price)
				local b = button(card, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(1, -28, 0, 72), TextSize = 30, BackgroundColor3 = afford and AMBER or DISABLED, TextColor3 = afford and INK or MUTED, Text = "       BUY  " .. commas(item.price) }, function()
					act("BuyItem", id)
				end)
				image(b, Meta.Art.coin, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, -82, 0.5, 0), Size = UDim2.fromOffset(42, 42) })
			end
		end
	end

	---------------------------------------------- REWARDS
	local function claimables()
		local list = {}
		if dailyReady then
			table.insert(list, { "ClaimDaily" })
		end
		for _, id in profile.missions.ids do
			if not profile.missions.claimed[id] and (profile.missions.progress[id] or 0) >= Meta.Missions[id].need then
				table.insert(list, { "ClaimMission", id })
			end
		end
		for ci in Meta.Chapters do
			local best = profile.best[tostring(ci)] or 0
			for mi, m in Meta.Milestones do
				if best >= m.at and not profile.claimed["c" .. ci .. "m" .. mi] then
					table.insert(list, { "ClaimMilestone", ci, mi })
				end
			end
		end
		for _, goal in Meta.Goals do
			for index, t in goal.tiers do
				if (profile[goal.stat] or 0) >= t.need and not profile.claimed[goal.id .. index] then
					table.insert(list, { "ClaimGoal", goal.id, index })
				end
			end
		end
		return list
	end

	local function drawRewards()
		local page = pages.rewards
		clearChildren(page)
		local section = sectionButtons(page, "rewards", { { "today", "TODAY" }, { "goals", "GOALS" } })
		local ready = claimables()
		if #ready > 1 then
			local all = button(page, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(310, 58), BackgroundColor3 = GREEN, TextSize = 26, Text = "CLAIM ALL (" .. #ready .. ")" }, function()
				for _, c in ready do
					act(table.unpack(c))
					task.wait(0.12)
				end
			end)
			glowPulse(all, GREEN)
		end

		if sections.rewards == "today" then
			local nextIndex = profile.dailyCount % #Meta.Daily + 1
			for i, gold in Meta.Daily do
				local done = i < nextIndex
				local isNext = i == nextIndex
				local can = isNext and dailyReady
				local t = panel(section, { BackgroundColor3 = can and PANEL_HI or INK, Position = UDim2.fromOffset((i - 1) * 178, 0), Size = UDim2.fromOffset(170, 210) })
				pop(t, i)
				stroke(t, can and GREEN or (isNext and AMBER or PANEL_HI), can and 4 or 2)
				label(t, { Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 34), TextSize = 26, TextColor3 = MUTED, Text = "DAY " .. i })
				local coin = image(t, Meta.Art.coin, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 44), Size = UDim2.fromOffset(70, 70) })
				if done then
					coin.ImageColor3 = DIMMED
				end
				if can then
					local b = button(t, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.fromOffset(150, 78), BackgroundColor3 = GREEN, TextSize = 26, Text = "CLAIM\n" .. commas(gold) }, function()
						act("ClaimDaily")
					end)
					glowPulse(b, GREEN)
				else
					label(t, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -8), Size = UDim2.fromOffset(150, 78), TextSize = 28, TextColor3 = done and GREEN or TEXT, Text = done and "Done" or commas(gold) })
				end
			end
			for i, id in profile.missions.ids do
				local def = Meta.Missions[id]
				local progress = profile.missions.progress[id] or 0
				local done = profile.missions.claimed[id]
				local can = not done and progress >= def.need
				local card = panel(section, { Position = UDim2.fromOffset((i - 1) * 416, 222), Size = UDim2.fromOffset(408, 226) })
				pop(card, i + 7)
				stroke(card, can and GREEN or PANEL_HI, can and 4 or 2)
				label(card, { Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -32, 0, 40), TextSize = 28, TextXAlignment = Enum.TextXAlignment.Left, Text = def.name })
				body(card, { Position = UDim2.fromOffset(16, 52), Size = UDim2.new(1, -32, 0, 56), TextSize = 21, TextColor3 = TEXT, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = def.text })
				local track = new("Frame", { BackgroundColor3 = INK, BorderSizePixel = 0, Position = UDim2.fromOffset(16, 112), Size = UDim2.new(1, -32, 0, 18) }, card)
				corner(track, 9)
				local fill = new("Frame", { BackgroundColor3 = done and GREEN or AMBER, BorderSizePixel = 0, Size = UDim2.fromScale(math.clamp(progress / def.need, 0, 1), 1) }, track)
				corner(fill, 9)
				if can then
					local b = button(card, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12), Size = UDim2.new(1, -32, 0, 76), BackgroundColor3 = GREEN, TextSize = 30, Text = "CLAIM " .. def.gold }, function()
						act("ClaimMission", id)
					end)
					glowPulse(b, GREEN)
				else
					label(card, { Position = UDim2.fromOffset(16, 136), Size = UDim2.new(1, -32, 0, 40), TextSize = 24, Text = commas(math.min(progress, def.need)) .. " of " .. commas(def.need) })
					label(card, { Position = UDim2.fromOffset(16, 176), Size = UDim2.new(1, -32, 0, 38), TextSize = 26, TextColor3 = done and GREEN or AMBER, Text = done and "Done!" or (def.gold .. " gold") })
				end
			end
		else
			local list = new("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ScrollBarThickness = 10, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, section)
			new("UIGridLayout", { CellSize = UDim2.fromOffset(606, 110), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder }, list)
			local order = 0
			local function row(icon, title, sub, reward, can, onClaim, doneText)
				order += 1
				local r = panel(list, { LayoutOrder = can and order or order + 100 })
				if can then
					stroke(r, GREEN, 3)
				end
				image(r, icon, { Position = UDim2.fromOffset(10, 10), Size = UDim2.fromOffset(90, 90) })
				label(r, { Position = UDim2.fromOffset(110, 10), Size = UDim2.fromOffset(320, 40), TextSize = 26, TextXAlignment = Enum.TextXAlignment.Left, Text = title })
				body(r, { Position = UDim2.fromOffset(110, 52), Size = UDim2.fromOffset(320, 50), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = sub })
				if can then
					button(r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(150, 78), BackgroundColor3 = GREEN, TextSize = 24, Text = "CLAIM\n" .. commas(reward) }, onClaim)
				else
					label(r, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(150, 78), TextSize = 22, TextColor3 = doneText and GREEN or AMBER, TextWrapped = true, Text = doneText or (commas(reward) .. " gold") })
				end
			end
			for _, goal in Meta.Goals do
				local progress = profile[goal.stat] or 0
				local shown = false
				for index, t in goal.tiers do
					if not profile.claimed[goal.id .. index] then
						row(Meta.Art.chest, goal.name, string.format(goal.desc, t.need) .. " (" .. commas(math.min(progress, t.need)) .. "/" .. commas(t.need) .. ")", t.gold, progress >= t.need, function()
							act("ClaimGoal", goal.id, index)
						end)
						shown = true
						break
					end
				end
				if not shown then
					row(Meta.Art.chest, goal.name, "Every tier complete", 0, false, nil, "Complete")
				end
			end
			for ci, ch in Meta.Chapters do
				if ci <= profile.unlocked then
					local best = profile.best[tostring(ci)] or 0
					for mi, m in Meta.Milestones do
						if not profile.claimed["c" .. ci .. "m" .. mi] then
							row(ch.icon, ch.name, mi == #Meta.Milestones and "Clear the chapter" or ("Survive " .. clock(m.at)), Meta.milestoneGold(ci, mi), best >= m.at, function()
								act("ClaimMilestone", ci, mi)
							end)
						end
					end
				end
			end
		end
	end

	---------------------------------------------- sheets
	local SHEETS = {}

	-- GET READY: one row per choice, one tap per option.
	SHEETS.loadout = { title = "GET READY", draw = function(sheet)
		local function rowFrame(y, title)
			label(sheet, { Position = UDim2.fromOffset(4, y), Size = UDim2.fromOffset(140, 134), TextSize = 22, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, Text = title })
			local row = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(150, y), Size = UDim2.fromOffset(960, 134) }, sheet)
			new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 10), VerticalAlignment = Enum.VerticalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }, row)
			return row
		end
		-- One option: a picture with its name underneath.
		local function option(row, i, icon, name, on, dim, onColor, fn)
			local b = tile(row, { LayoutOrder = i, Size = UDim2.fromOffset(150, 130), BackgroundColor3 = on and PANEL_HI or INK }, fn)
			pop(b, i)
			stroke(b, on and (onColor or GREEN) or PANEL_HI, on and 4 or 2)
			local pic = image(b, icon, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.fromOffset(78, 78) })
			if dim then
				pic.ImageColor3 = DIMMED
			end
			label(b, { Position = UDim2.fromOffset(3, 84), Size = UDim2.new(1, -6, 0, 44), TextSize = 17, TextWrapped = true, TextScaled = false, Text = name })
		end

		local weapons = rowFrame(0, "WEAPON")
		for i, id in Config.WeaponOrder do
			local spec = Config.Weapons[id]
			local owned = profile.weapons[id]
			option(weapons, i, spec.icon, spec.name, profile.startWeapon == id, not owned, nil, function()
				if owned then
					act("SelectWeapon", id)
				else
					sections.hero = "weapons"
					setTab("hero")
				end
			end)
		end

		local relics = rowFrame(140, "RELIC")
		for i, id in Config.RelicOrder do
			local relic = Config.Relics[id]
			local owned = ownedRelics[id]
			local on = owned and profile.relic == id
			option(relics, i, relic.icon, relic.name, on, not owned, GOLD, function()
				if owned then
					act("EquipRelic", on and "" or id)
				else
					sections.shop = "relics"
					setTab("shop")
				end
			end)
		end

		local boosts = rowFrame(280, "BOOSTS")
		for i, id in Meta.ItemOrder do
			local item = Meta.Items[id]
			local stock = profile.items[id] or 0
			if stock < 1 then
				selectedBoosts[id] = nil
			end
			local on = selectedBoosts[id]
			option(boosts, i, item.icon, stock < 1 and "Buy in Shop" or (item.name .. " x" .. stock), on, stock < 1, nil, function()
				if stock < 1 then
					sections.shop = "boosts"
					setTab("shop")
				else
					selectedBoosts[id] = not on or nil
					V.play("click")
					refreshAll()
				end
			end)
		end

		local extra = rowFrame(420, "HARDER,\nMORE GOLD")
		for i, id in Meta.ModifierOrder do
			local m = Meta.Modifiers[id]
			local on = runMods[id]
			local b = tile(extra, { LayoutOrder = i, Size = UDim2.fromOffset(150, 130), BackgroundColor3 = on and PANEL_HI or INK }, function()
				runMods[id] = not on or nil
				V.play("click")
				refreshAll()
			end)
			pop(b, i)
			stroke(b, on and RED or PANEL_HI, on and 4 or 2)
			label(b, { Position = UDim2.fromOffset(4, 6), Size = UDim2.new(1, -8, 0, 62), TextSize = 19, TextWrapped = true, Text = m.name })
			label(b, { Position = UDim2.fromOffset(4, 70), Size = UDim2.new(1, -8, 0, 52), TextSize = 22, TextColor3 = on and RED or AMBER, Text = "+" .. math.floor(m.gold * 100) .. "%" })
		end
		if profile.clearedAll then
			local e = tile(extra, { LayoutOrder = 9, Size = UDim2.fromOffset(150, 130), BackgroundColor3 = runEndless and PANEL_HI or INK }, function()
				runEndless = not runEndless
				if runEndless then
					chapter = #Meta.Chapters
				end
				V.play("click")
				refreshAll()
			end)
			stroke(e, runEndless and AMBER or PANEL_HI, runEndless and 4 or 2)
			label(e, { Position = UDim2.fromOffset(4, 6), Size = UDim2.new(1, -8, 0, 62), TextSize = 19, TextWrapped = true, TextColor3 = AMBER, Text = "Endless Night" })
			label(e, { Position = UDim2.fromOffset(4, 70), Size = UDim2.new(1, -8, 0, 52), TextSize = 20, Text = "Best " .. clock(profile.endlessBest) })
		end
	end }

	local function portrait(parent, def, props)
		props.BackgroundTransparency = 1
		props.Ambient = Color3.fromRGB(170, 165, 185)
		props.LightColor = Color3.fromRGB(255, 240, 220)
		props.LightDirection = Vector3.new(-1, -1.5, 1)
		local view = new("ViewportFrame", props, parent)
		local extent, top = 1, 1
		for _, s in def.parts do
			local p = new("Part", { Anchored = true, CanCollide = false, Size = s.size, Color = s.color, Material = s.neon and Enum.Material.Neon or Enum.Material.SmoothPlastic, TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth }, view)
			if s.shape == "Ball" then
				new("SpecialMesh", { MeshType = Enum.MeshType.Sphere }, p)
			elseif s.shape == "Cyl" then
				p.Shape = Enum.PartType.Cylinder
			end
			p.CFrame = s.shape == "Cyl" and (CFrame.new(s.pos) * CFrame.Angles(0, 0, math.pi / 2)) or CFrame.new(s.pos)
			extent = math.max(extent, math.abs(s.pos.X) + s.size.X / 2, s.pos.Y + s.size.Y / 2)
			top = math.max(top, s.pos.Y + s.size.Y / 2)
		end
		local cam = new("Camera", { FieldOfView = 36 }, view)
		view.CurrentCamera = cam
		local center = Vector3.new(0, top / 2, 0)
		cam.CFrame = CFrame.lookAt(center + Vector3.new(extent * 1.1, extent * 1.4, -extent * 3.4), center)
		return view
	end

	SHEETS.codex = { title = "CODEX", draw = function(sheet)
		label(sheet, { Size = UDim2.fromOffset(640, 28), TextSize = 22, TextXAlignment = Enum.TextXAlignment.Left, Text = "ENEMIES" })
		local list = new("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 30), Size = UDim2.fromOffset(670, 530), ScrollBarThickness = 10, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, sheet)
		new("UIGridLayout", { CellSize = UDim2.fromOffset(322, 146), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder }, list)
		for i, id in Config.EnemyOrder do
			local def = Config.Enemies[id]
			local card = panel(list, { LayoutOrder = i })
			if def.boss or def.elite or def.treasure then
				stroke(card, def.treasure and AMBER or RED, 2)
			end
			portrait(card, def, { Position = UDim2.fromOffset(2, 26), Size = UDim2.fromOffset(92, 92) })
			label(card, { Position = UDim2.fromOffset(98, 4), Size = UDim2.fromOffset(218, 26), TextXAlignment = Enum.TextXAlignment.Left, Text = def.name })
			body(card, { Position = UDim2.fromOffset(98, 32), Size = UDim2.fromOffset(220, 110), TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = def.desc or "" })
		end
		label(sheet, { Position = UDim2.fromOffset(686, 0), Size = UDim2.fromOffset(420, 28), TextSize = 22, TextXAlignment = Enum.TextXAlignment.Left, Text = "EVOLUTIONS" })
		local evo = new("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Position = UDim2.fromOffset(686, 30), Size = UDim2.fromOffset(434, 530), ScrollBarThickness = 10, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, sheet)
		new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, evo)
		for i, id in Config.AllWeaponOrder do
			local e = Config.Evolutions[id]
			local row = panel(evo, { Size = UDim2.new(1, -14, 0, 76), LayoutOrder = i })
			image(row, Config.Weapons[id].icon, { Position = UDim2.fromOffset(6, 13), Size = UDim2.fromOffset(50, 50) })
			label(row, { Position = UDim2.fromOffset(56, 13), Size = UDim2.fromOffset(20, 50), TextSize = 22, Text = "+" })
			image(row, Config.Passives[e.needs].icon, { Position = UDim2.fromOffset(76, 13), Size = UDim2.fromOffset(50, 50) })
			label(row, { Position = UDim2.fromOffset(126, 13), Size = UDim2.fromOffset(20, 50), TextSize = 22, Text = "=" })
			image(row, e.icon, { Position = UDim2.fromOffset(146, 9), Size = UDim2.fromOffset(58, 58) })
			label(row, { Position = UDim2.fromOffset(208, 2), Size = UDim2.fromOffset(204, 72), TextColor3 = AMBER, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, Text = e.name })
		end
	end }

	local function isLow(setting)
		if setting == "auto" then
			return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
		end
		return setting == "low"
	end

	SHEETS.settings = { title = "SETTINGS", draw = function(sheet)
		grid(sheet, UDim2.fromOffset(530, 190))
		local function toggle(i, title, sub, value, fn)
			local b = tile(sheet, { LayoutOrder = i, BackgroundColor3 = INK }, fn)
			pop(b, i)
			stroke(b, PANEL_HI, 2)
			label(b, { Position = UDim2.fromOffset(20, 24), Size = UDim2.fromOffset(340, 46), TextSize = 36, TextXAlignment = Enum.TextXAlignment.Left, Text = title })
			body(b, { Position = UDim2.fromOffset(20, 76), Size = UDim2.fromOffset(340, 96), TextSize = 21, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = sub })
			label(b, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -20, 0.5, 0), Size = UDim2.fromOffset(150, 70), TextSize = 42, TextColor3 = AMBER, TextXAlignment = Enum.TextXAlignment.Right, Text = value })
		end
		toggle(1, "Sound", "Music and sound effects.", V.isSoundOn() and "ON" or "OFF", function()
			V.setSoundOn(not V.isSoundOn())
			V.play("click")
			opts.api("SaveSettings", V.isSoundOn(), qualitySetting)
			refreshAll()
		end)
		toggle(2, "Detail", "Low runs better on slower devices.", isLow(qualitySetting) and "LOW" or "HIGH", function()
			qualitySetting = isLow(qualitySetting) and "high" or "low"
			opts.onQuality(isLow(qualitySetting))
			V.play("click")
			opts.api("SaveSettings", V.isSoundOn(), qualitySetting)
			refreshAll()
		end)
	end }

	local function drawSheet()
		if not sheetKind then
			return
		end
		local sheet = SHEETS[sheetKind]
		sheetTitle.Text = sheet.title
		clearChildren(sheetBody)
		sheet.draw(sheetBody)
	end

	openSheet = function(kind)
		sheetKind = kind
		sheetDim.Visible = true
		V.play("click")
		animate = true
		sheetHolder.Position = UDim2.new(0.5, 0, 0.5, 90)
		TweenService:Create(sheetHolder, SMOOTH, { Position = UDim2.fromScale(0.5, 0.5) }):Play()
		refreshAll()
	end

	---------------------------------------------- refresh
	local DRAW = { play = drawPlay, hero = drawHero, shop = drawShop, rewards = drawRewards }

	refreshAll = function()
		if not profile then
			return
		end
		showGold(profile.gold)
		if saveStatus == "studio_off" then
			notice.Text = "Studio test: not saving"
		elseif saveStatus == "blocked" then
			notice.Text = "Save failed: rejoin later"
		else
			notice.Text = ""
		end
		for id, page in pages do
			page.Visible = id == tab
		end
		titleText.Text = TITLES[tab][1]
		subText.Text = TITLES[tab][2]
		titleText.Position = UDim2.new(0.5, 0, 0, tab == "play" and 12 or 0)
		local claimable = #claimables()
		navButtons.rewards.badge.Visible = claimable > 0
		navButtons.rewards.badgeText.Text = tostring(claimable)
		if sheetKind then
			drawSheet()
		else
			DRAW[tab]()
		end
		animate = false
	end

	setTab = function(name)
		if name == "keeper" then
			name = "hero"
		elseif name == "relics" then
			sections.shop = "relics"
			name = "shop"
		elseif name == "codex" then
			openSheet("codex")
			return
		end
		if sheetKind then
			sheetKind = nil
			sheetDim.Visible = false
			animate = true
		end
		if tab ~= name then
			V.play("click")
			animate = true
		end
		tab = name
		TweenService:Create(navGlow, SMOOTH, { Position = UDim2.fromOffset(navButtons[name].x, 0) }):Play()
		refreshAll()
	end

	---------------------------------------------- starting runs
	requestRun = function(trial)
		if busy or not profile then
			return false
		end
		local list = {}
		for id in selectedBoosts do
			table.insert(list, id)
		end
		local modList = {}
		for id in runMods do
			table.insert(modList, id)
		end
		if chapter > profile.unlocked then
			chapter = profile.unlocked
		end
		local res = act("StartRun", chapter, list, { mods = modList, endless = runEndless and chapter == #Meta.Chapters, trial = trial })
		if res and res.ok then
			selectedBoosts = {}
			refreshAll()
			opts.onRun(res.run)
			return true
		end
		return false
	end

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, _, purchased)
		if player == Players.LocalPlayer and purchased then
			act("RefreshRelics")
			toast("Relic unlocked! Thank you!")
		end
	end)

	-- The featured relic changes every few seconds while Home is showing.
	task.spawn(function()
		while true do
			task.wait(5)
			if gui.Enabled and tab == "play" and not sheetKind and profile and not busy then
				featuredIndex += 1
				drawFeatured()
			end
		end
	end)

	function Lobby.setVisible(visible)
		gui.Enabled = visible
		if visible then
			refreshAll()
		end
	end

	function Lobby.applyResult(res)
		if res and res.profile then
			applyResponse(res)
			if res.unlockedChapter then
				chapter = profile.unlocked
			end
		end
	end

	Lobby.requestRun = function()
		return requestRun()
	end
	Lobby.buyRelic = function(id)
		buyRelic(id)
	end
	Lobby.setTab = function(name)
		setTab(name)
	end
	Lobby.setSection = function(section)
		for tabName, list in { hero = { "upgrades", "characters", "weapons" }, shop = { "relics", "boosts" }, rewards = { "today", "goals" } } do
			if table.find(list, section) then
				sections[tabName] = section
			end
		end
		animate = true
		refreshAll()
	end
	Lobby.setBoost = function(id, on)
		selectedBoosts[id] = on or nil
		refreshAll()
	end
	Lobby.refresh = function()
		Lobby.applyResult(opts.api("GetProfile"))
		refreshAll()
	end
	Lobby.act = function(...)
		return act(...)
	end
	Lobby.getProfile = function()
		return profile
	end
	Lobby.openSetup = function(open)
		if open then
			openSheet("loadout")
		else
			sheetKind = nil
			sheetDim.Visible = false
			refreshAll()
		end
	end
	Lobby.openSheet = function(kind)
		openSheet(kind)
	end
	Lobby.setRunOptions = function(endless, mods)
		runEndless = endless
		runMods = mods
	end
	Lobby.getBest = function(i)
		return profile and (profile.best[tostring(i)] or 0) or nil
	end
	Lobby.setChapter = function(i)
		chapter = i
		refreshAll()
	end

	---------------------------------------------- first load
	label(pages.play, { Name = "Loading", Size = UDim2.fromScale(1, 1), TextSize = 30, TextColor3 = MUTED, Text = "Lighting the lantern..." })
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(Meta.AllArt)
		end)
	end)
	task.spawn(function()
		local res = opts.api("GetProfile")
		while not (res and res.ok) do
			task.wait(2)
			res = opts.api("GetProfile")
		end
		applyResponse(res)
		chapter = profile.unlocked
		local saved = profile.settings or {}
		qualitySetting = saved.quality or "auto"
		opts.onQuality(isLow(qualitySetting))
		if saved.sound == false then
			V.setSoundOn(false)
		end
		animate = true
		refreshAll()
	end)
end

return Lobby
