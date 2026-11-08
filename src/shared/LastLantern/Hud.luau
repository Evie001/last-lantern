-- HUD and menus. Built from code so the whole UI lives in one place.
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Config = require(script.Parent.Config)
local Meta = require(script.Parent.Meta)
local V = require(script.Parent.Visuals)

local Hud = {}

local AMBER = Color3.fromRGB(255, 186, 84)
local INK = Color3.fromRGB(22, 19, 34)
local PANEL = Color3.fromRGB(36, 31, 54)
local PANEL_HI = Color3.fromRGB(58, 50, 84)
local TEXT = Color3.fromRGB(245, 238, 225)
local MUTED = Color3.fromRGB(184, 176, 200)
local HP_RED = Color3.fromRGB(235, 72, 84)
local XP_CYAN = Color3.fromRGB(255, 45, 160) -- Matches the XP gems.

local TITLE_FONT = Enum.Font.FredokaOne
local BODY_FONT = Enum.Font.GothamMedium

local function new(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function corner(parent, r)
	new("UICorner", { CornerRadius = UDim.new(0, r or 8) }, parent)
end

local function stroke(parent, color, thick)
	new("UIStroke", { Color = color or INK, Thickness = thick or 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, parent)
end

local function label(parent, props)
	props.BackgroundTransparency = 1
	props.Font = props.Font or BODY_FONT
	props.TextColor3 = props.TextColor3 or TEXT
	return new("TextLabel", props, parent)
end

local function bar(parent, props, fillColor)
	props.BackgroundColor3 = INK
	props.BorderSizePixel = 0
	local back = new("Frame", props, parent)
	corner(back, 6)
	stroke(back, INK, 2)
	local fill = new("Frame", { BackgroundColor3 = fillColor, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, back)
	corner(fill, 6)
	return back, fill
end

local QUICK = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local POP = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

-- Buttons grow under the mouse and press in when clicked. Returns the scale, for pop-in animations.
local function polish(b)
	local s = new("UIScale", {}, b)
	local function to(value)
		TweenService:Create(s, QUICK, { Scale = value }):Play()
	end
	b.MouseEnter:Connect(function()
		to(1.04)
		V.play("tick")
	end)
	b.MouseLeave:Connect(function()
		to(1)
	end)
	b.MouseButton1Down:Connect(function()
		to(0.96)
	end)
	b.MouseButton1Up:Connect(function()
		to(UserInputService.TouchEnabled and 1 or 1.04)
	end)
	return s
end

local function popIn(s, delay, from)
	s.Scale = from or 0.6
	task.delay(delay or 0, function()
		TweenService:Create(s, POP, { Scale = 1 }):Play()
	end)
end

-- Soft colored edges around the screen. Returns the four frames.
local function screenEdges(parent, color, depth, strength)
	local frames = {}
	local sides = {
		{ UDim2.new(1, 0, depth, 0), UDim2.new(), 90 },
		{ UDim2.new(1, 0, depth, 0), UDim2.new(0, 0, 1 - depth, 0), 270 },
		{ UDim2.new(depth * 0.7, 0, 1, 0), UDim2.new(), 0 },
		{ UDim2.new(depth * 0.7, 0, 1, 0), UDim2.new(1 - depth * 0.7, 0, 0, 0), 180 },
	}
	for i, side in sides do
		local f = new("Frame", { BackgroundColor3 = color, BackgroundTransparency = 0, BorderSizePixel = 0, Size = side[1], Position = side[2] }, parent)
		new("UIGradient", { Rotation = side[3], Transparency = NumberSequence.new(1 - strength, 1) }, f)
		frames[i] = f
	end
	return frames
end

local function button(parent, props)
	props.BackgroundColor3 = props.BackgroundColor3 or AMBER
	props.Font = TITLE_FONT
	props.TextColor3 = props.TextColor3 or INK
	props.AutoButtonColor = true
	local b = new("TextButton", props, parent)
	corner(b, 10)
	polish(b)
	return b
end

function Hud.init(callbacks)
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	for _, name in { "LanternHud", "LanternOverlay", "LanternOverhead", "LanternVignette" } do
		local old = playerGui:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end

	local hud = new("ScreenGui", { Name = "LanternHud", ResetOnSpawn = false, DisplayOrder = 5 }, playerGui)
	local overlay = new("ScreenGui", { Name = "LanternOverlay", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 10 }, playerGui)
	-- Sits under the HUD: darkened edges for mood, plus a red warning at low health.
	local vignette = new("ScreenGui", { Name = "LanternVignette", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 2, Enabled = false }, playerGui)
	screenEdges(vignette, Color3.fromRGB(8, 6, 18), 0.3, 0.62)
	local dangerEdges = screenEdges(vignette, Color3.fromRGB(235, 25, 40), 0.26, 0.85)
	for _, f in dangerEdges do
		f.BackgroundTransparency = 1
	end

	local scaled = {}
	local function scale(obj)
		local s = new("UIScale", {}, obj)
		table.insert(scaled, s)
	end

	---------------------------------------------- in-run HUD
	local root = new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, hud)

	local xpBack, xpFill = bar(root, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 4), Size = UDim2.new(1, -24, 0, 18) }, XP_CYAN)
	local xpText = label(xpBack, { Size = UDim2.fromScale(1, 1), Font = TITLE_FONT, TextSize = 14, Text = "LEVEL 1", ZIndex = 3, TextStrokeTransparency = 0.4 })

	local timerPanel = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 24), Size = UDim2.fromOffset(180, 44) }, root)
	scale(timerPanel)
	local timerText = label(timerPanel, { Size = UDim2.fromScale(1, 1), Font = TITLE_FONT, TextSize = 34, Text = "08:00", TextStrokeTransparency = 0.3 })

	local leftPanel = new("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, 12, 0, 30), Size = UDim2.fromOffset(250, 130) }, root)
	scale(leftPanel)
	local hpBack, hpFill = bar(leftPanel, { Size = UDim2.fromOffset(240, 22) }, HP_RED)
	local hpText = label(hpBack, { Size = UDim2.fromScale(1, 1), Font = TITLE_FONT, TextSize = 14, Text = "100 / 100", ZIndex = 3, TextStrokeTransparency = 0.4 })
	-- Pale trail that shows how much health was just lost.
	hpFill.ZIndex = 2
	local hpGhost = new("Frame", { BackgroundColor3 = Color3.fromRGB(255, 225, 200), BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 1 }, hpBack)
	corner(hpGhost, 6)

	local function slotRow(y)
		local row = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, y), Size = UDim2.fromOffset(240, 44) }, leftPanel)
		new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 5) }, row)
		return row
	end
	local weaponRow, passiveRow = slotRow(29), slotRow(77)

	local killPanel = new("Frame", { BackgroundColor3 = PANEL, BackgroundTransparency = 0.2, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 30), Size = UDim2.fromOffset(112, 34) }, root)
	corner(killPanel, 8)
	scale(killPanel)
	local killText = label(killPanel, { Size = UDim2.fromScale(1, 1), Font = TITLE_FONT, TextSize = 18, Text = "KILLS 0" })

	local bossPanel = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 68), Size = UDim2.fromOffset(460, 46), Visible = false }, root)
	scale(bossPanel)
	local bossName = label(bossPanel, { Size = UDim2.new(1, 0, 0, 22), Font = TITLE_FONT, TextSize = 19, TextColor3 = Color3.fromRGB(255, 130, 130), TextStrokeTransparency = 0.3, Text = "" })
	local _, bossFill = bar(bossPanel, { Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 0, 16) }, Color3.fromRGB(220, 50, 90))

	local bannerHolder = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.28), Size = UDim2.fromOffset(800, 70) }, hud)
	scale(bannerHolder)
	local banner = label(bannerHolder, { Size = UDim2.fromScale(1, 1), Font = TITLE_FONT, TextSize = 44, TextTransparency = 1, TextStrokeTransparency = 1, Text = "" })
	local bannerScale = new("UIScale", {}, banner)

	-- How-to-play hint for new players.
	local tipPanel = new("Frame", { BackgroundColor3 = INK, BackgroundTransparency = 0.2, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -140), Size = UDim2.fromOffset(640, 84), Visible = false }, hud)
	corner(tipPanel, 12)
	stroke(tipPanel, AMBER, 2)
	scale(tipPanel)
	local tipText = label(tipPanel, { Size = UDim2.new(1, -24, 1, 0), Position = UDim2.fromOffset(12, 0), TextSize = 21, TextWrapped = true, Text = "" })

	-- Red screen flash on taking damage.
	local hurtFlash = new("Frame", { BackgroundColor3 = Color3.fromRGB(220, 30, 40), BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, overlay)

	-- Small health bar over the character.
	local overhead = new("BillboardGui", { Name = "LanternOverhead", Size = UDim2.fromOffset(64, 9), StudsOffset = Vector3.new(0, -3.8, 0), AlwaysOnTop = true, Enabled = false, ResetOnSpawn = false }, playerGui)
	local _, overFill = bar(overhead, { Size = UDim2.fromScale(1, 1) }, HP_RED)

	---------------------------------------------- menu helpers
	local function modal(w, h)
		local dim = new("Frame", { BackgroundColor3 = Color3.fromRGB(10, 8, 20), BackgroundTransparency = 0.35, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), Visible = false, Active = true }, overlay)
		local body = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(w, h) }, dim)
		scale(body)
		return dim, body
	end

	---------------------------------------------- level-up cards
	local touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local pickDim, pickBody = modal(780, 480)
	local pickTitle = label(pickBody, { Size = UDim2.new(1, 0, 0, 60), Font = TITLE_FONT, TextSize = 46, TextColor3 = AMBER, Text = "LEVEL UP!", TextStrokeTransparency = 0.4 })
	local pickTitleScale = new("UIScale", {}, pickTitle)
	label(pickBody, { Position = UDim2.fromOffset(0, 58), Size = UDim2.new(1, 0, 0, 28), TextSize = 19, TextColor3 = TEXT, Text = touchOnly and "Tap a card to choose" or "Choose one (or press 1, 2, 3)" })
	local cardRow = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 100), Size = UDim2.new(1, 0, 0, 320) }, pickBody)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 15), HorizontalAlignment = Enum.HorizontalAlignment.Center }, cardRow)

	local cards = {}
	for i = 1, 3 do
		local card = new("TextButton", { BackgroundColor3 = PANEL, Size = UDim2.fromOffset(250, 310), Text = "", AutoButtonColor = true, LayoutOrder = i }, cardRow)
		corner(card, 14)
		local cardScale = polish(card)
		local cardStroke = new("UIStroke", { Color = PANEL_HI, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)
		local icon = new("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 14), Size = UDim2.fromOffset(94, 94), BorderSizePixel = 0 }, card)
		corner(icon, 12)
		local glyph = label(icon, { Size = UDim2.fromScale(1, 1), Font = TITLE_FONT, TextSize = 34, TextColor3 = INK, Text = "" })
		-- The art sits over the glyph, which remains as a fallback if an image can't load.
		local art = new("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Image = "" }, icon)
		local name = label(card, { Position = UDim2.fromOffset(10, 114), Size = UDim2.new(1, -20, 0, 34), Font = TITLE_FONT, TextSize = 25, Text = "" })
		local tag = label(card, { Position = UDim2.fromOffset(10, 148), Size = UDim2.new(1, -20, 0, 24), Font = TITLE_FONT, TextSize = 17, TextColor3 = AMBER, Text = "" })
		local desc = label(card, { Position = UDim2.fromOffset(16, 178), Size = UDim2.new(1, -32, 0, 102), TextSize = 17, TextColor3 = MUTED, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Text = "" })
		if not touchOnly then
			label(card, { Position = UDim2.new(0, 0, 1, -32), Size = UDim2.new(1, 0, 0, 24), Font = TITLE_FONT, TextSize = 16, TextColor3 = MUTED, Text = "[" .. i .. "]" })
		end
		card.Activated:Connect(function()
			callbacks.onPick(i)
		end)
		cards[i] = { card = card, scale = cardScale, stroke = cardStroke, icon = icon, art = art, glyph = glyph, name = name, tag = tag, desc = desc }
	end

	local rerollBtn = button(pickBody, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 422), Size = UDim2.fromOffset(280, 50), Text = "", TextSize = 20, Visible = false })
	rerollBtn.Activated:Connect(function()
		callbacks.onReroll()
	end)

	---------------------------------------------- end screen
	local endDim, endBody = modal(760, 560)
	local endPanel = new("Frame", { BackgroundColor3 = PANEL, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, endBody)
	corner(endPanel, 18)
	local endStroke = new("UIStroke", { Color = PANEL_HI, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, endPanel)
	local endTitle = label(endBody, { Position = UDim2.fromOffset(0, 10), Size = UDim2.new(1, 0, 0, 80), Font = TITLE_FONT, TextSize = 60, Text = "", TextStrokeTransparency = 0.4 })
	local endTitleScale = new("UIScale", {}, endTitle)
	local endSub = label(endBody, { Position = UDim2.fromOffset(0, 86), Size = UDim2.new(1, 0, 0, 30), TextSize = 21, TextColor3 = TEXT, Text = "" })

	-- Three stat tiles whose numbers count up.
	local function statTile(x, title)
		local tile = new("Frame", { BackgroundColor3 = INK, BorderSizePixel = 0, Position = UDim2.fromOffset(x, 128), Size = UDim2.fromOffset(220, 88) }, endBody)
		corner(tile, 12)
		local head = label(tile, { Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 24), Font = TITLE_FONT, TextSize = 18, TextColor3 = MUTED, Text = title })
		local value = label(tile, { Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 0, 0, 48), Font = TITLE_FONT, TextSize = 40, TextColor3 = AMBER, Text = "0" })
		return head, value
	end
	local timeHead, timeValue = statTile(30, "TIME")
	local _, levelValue = statTile(270, "LEVEL")
	local _, killsValue = statTile(510, "KILLS")

	local goldRow = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 228), Size = UDim2.fromOffset(360, 44) }, endBody)
	new("ImageLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 0, 0.5, 0), Size = UDim2.fromOffset(38, 38), Image = Meta.Art.coin }, goldRow)
	local endGold = label(goldRow, { Position = UDim2.fromOffset(48, 0), Size = UDim2.new(1, -48, 1, 0), Font = TITLE_FONT, TextSize = 30, TextColor3 = AMBER, TextXAlignment = Enum.TextXAlignment.Left, Text = "" })
	local buildRow = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 284), Size = UDim2.fromOffset(392, 44) }, endBody)
	new("UIScale", { Scale = 1.4 }, buildRow)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 5) }, buildRow)
	local againBtn = button(endBody, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(0.5, -10, 0, 370), Size = UDim2.fromOffset(290, 84), Text = "PLAY AGAIN", TextSize = 30 })
	againBtn.Activated:Connect(function()
		callbacks.onAgain()
	end)
	local lobbyBtn = button(endBody, { Position = UDim2.new(0.5, 10, 0, 370), Size = UDim2.fromOffset(290, 84), BackgroundColor3 = PANEL_HI, TextColor3 = TEXT, Text = "BACK TO LOBBY", TextSize = 28 })
	lobbyBtn.Activated:Connect(function()
		callbacks.onLobby()
	end)
	local endNews = label(endBody, { Position = UDim2.fromOffset(0, 472), Size = UDim2.new(1, 0, 0, 50), Font = TITLE_FONT, TextSize = 24, TextColor3 = Color3.fromRGB(120, 235, 140), TextStrokeTransparency = 0.5, Text = "" })

	-- After a free relic trial: one button to keep it.
	local offerRelic
	local offerBtn = button(endBody, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 468), Size = UDim2.fromOffset(600, 74), BackgroundColor3 = Color3.fromRGB(255, 205, 80), TextSize = 28, Text = "", Visible = false })
	offerBtn.Activated:Connect(function()
		if offerRelic then
			callbacks.onBuyRelic(offerRelic)
		end
	end)

	---------------------------------------------- abilities
	local abilityPanel = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -14, 1, -14), Size = UDim2.fromOffset(236, 122) }, root)
	scale(abilityPanel)

	local function abilityButton(x, size, title, key, color, onPress)
		local b = new("TextButton", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, x, 1, 0), Size = UDim2.fromOffset(size, size), Text = "", AutoButtonColor = false }, abilityPanel)
		new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, b)
		local outline = new("UIStroke", { Color = PANEL_HI, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
		local fill = new("UIGradient", { Rotation = 270 }, b)
		polish(b)
		label(b, { Position = UDim2.new(0, 0, 0.5, -16), Size = UDim2.new(1, 0, 0, 24), Font = TITLE_FONT, TextSize = 20, TextStrokeTransparency = 0.3, Text = title })
		if not touchOnly then
			label(b, { Position = UDim2.new(0, 0, 0.5, 6), Size = UDim2.new(1, 0, 0, 18), Font = TITLE_FONT, TextSize = 13, TextColor3 = MUTED, TextStrokeTransparency = 0.4, Text = key })
		end
		b.Activated:Connect(onPress)
		local state = { button = b, outline = outline, fill = fill, color = color, shown = -1 }
		return state
	end
	local dashState = abilityButton(0, 100, "DASH", "SPACE", Color3.fromRGB(70, 150, 200), function()
		callbacks.onDash()
	end)
	local flareState = abilityButton(114, 122, "FLARE", "E", Color3.fromRGB(235, 140, 40), function()
		callbacks.onFlare()
	end)

	-- Only shown when a relic is equipped for this run.
	local relicState = abilityButton(-110, 100, "", "Q", Color3.fromRGB(170, 120, 40), function()
		callbacks.onRelic()
	end)
	relicState.button.Visible = false
	local relicIcon = new("ImageLabel", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, -7), Size = UDim2.fromOffset(54, 54) }, relicState.button)
	new("UICorner", { CornerRadius = UDim.new(0, 10) }, relicIcon)

	-- The button fills from the bottom as it recharges, then its outline glows.
	local function showAbility(state, k)
		if math.abs(k - state.shown) > 0.008 then
			state.shown = k
			local edge = math.clamp(k, 0.002, 0.996)
			state.fill.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, state.color),
				ColorSequenceKeypoint.new(edge, state.color),
				ColorSequenceKeypoint.new(edge + 0.002, INK),
				ColorSequenceKeypoint.new(1, INK),
			})
		end
		if k >= 1 then
			state.outline.Color = TEXT
			state.outline.Thickness = 3 + (0.5 + 0.5 * math.sin(os.clock() * 6)) * 3
		else
			state.outline.Color = PANEL_HI
			state.outline.Thickness = 3
		end
	end

	---------------------------------------------- kill streak and pause button
	local streakPanel = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 68), Size = UDim2.fromOffset(150, 58), Visible = false }, root)
	scale(streakPanel)
	local streakText = label(streakPanel, { Size = UDim2.new(1, 0, 0, 40), Font = TITLE_FONT, TextSize = 32, TextColor3 = AMBER, TextXAlignment = Enum.TextXAlignment.Right, TextStrokeTransparency = 0.3, Text = "" })
	local streakBack, streakFill = bar(streakPanel, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 42), Size = UDim2.fromOffset(112, 8) }, AMBER)

	local pauseHolder = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -130, 0, 30), Size = UDim2.fromOffset(40, 34) }, root)
	scale(pauseHolder)
	local pauseBtn = button(pauseHolder, { BackgroundColor3 = PANEL, TextColor3 = TEXT, Size = UDim2.fromScale(1, 1), Text = "II", TextSize = 18 })
	pauseBtn.Activated:Connect(function()
		callbacks.onPause()
	end)

	---------------------------------------------- arrows to things off screen
	local arrows = {}
	for i = 1, 4 do
		-- A pin: a dot with a point that turns to face the target.
		local a = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Size = UDim2.fromOffset(44, 44), Visible = false }, overlay)
		local tip = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, Position = UDim2.new(0.5, 15, 0.5, 0), Rotation = 45, Size = UDim2.fromOffset(20, 20) }, a)
		local dot = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BorderSizePixel = 0, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(28, 28) }, a)
		new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, dot)
		local core = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = INK, BorderSizePixel = 0, Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(12, 12) }, dot)
		new("UICorner", { CornerRadius = UDim.new(0.5, 0) }, core)
		arrows[i] = { frame = a, tip = tip, dot = dot }
	end

	---------------------------------------------- pause menu
	local pauseDim, pauseBody = modal(760, 560)
	local pausePanel = new("Frame", { BackgroundColor3 = PANEL, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1) }, pauseBody)
	corner(pausePanel, 18)
	new("UIStroke", { Color = PANEL_HI, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, pausePanel)
	label(pauseBody, { Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 56), Font = TITLE_FONT, TextSize = 44, TextColor3 = AMBER, Text = "PAUSED" })
	local pauseStats = label(pauseBody, { Position = UDim2.fromOffset(0, 62), Size = UDim2.new(1, 0, 0, 28), TextSize = 19, Text = "" })
	local pauseRows = new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(24, 98), Size = UDim2.new(1, -48, 0, 306) }, pauseBody)
	new("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, pauseRows)
	local pauseCharms = new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 412), Size = UDim2.fromOffset(392, 44) }, pauseBody)
	new("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 5) }, pauseCharms)
	local resumeBtn = button(pauseBody, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(0.5, -10, 0, 468), Size = UDim2.fromOffset(290, 72), Text = "RESUME", TextSize = 30 })
	resumeBtn.Activated:Connect(function()
		callbacks.onPause()
	end)
	local giveUpBtn = button(pauseBody, { Position = UDim2.new(0.5, 10, 0, 468), Size = UDim2.fromOffset(290, 72), BackgroundColor3 = PANEL_HI, TextColor3 = TEXT, Text = "END RUN", TextSize = 28 })
	giveUpBtn.Activated:Connect(function()
		callbacks.onGiveUp()
	end)

	---------------------------------------------- scale everything to the screen
	local abilityClearW, abilityClearH = 300, 170
	local function rescale()
		local cam = workspace.CurrentCamera
		local v = cam and cam.ViewportSize or Vector2.new(1280, 720)
		local s = math.clamp(math.min(v.Y / 680, v.X / 820), 0.45, 1.5)
		for _, ui in scaled do
			ui.Scale = s
		end
		-- On narrow screens the boss bar would run into the weapon icons, so it drops below them.
		-- In a small window, the bar moves to the bottom, clear of the player and the ability buttons.
		local narrow = v.X / 2 - 230 * s < 12 + 245 * s
		if narrow then
			bossPanel.AnchorPoint = Vector2.new(0.5, 1)
			bossPanel.Position = UDim2.new(0, (v.X - 236 * s - 14) / 2, 1, -14)
		else
			bossPanel.AnchorPoint = Vector2.new(0.5, 0)
			bossPanel.Position = UDim2.new(0.5, 0, 0, 68)
		end
		streakPanel.Position = UDim2.new(1, -12, 0, 30 + 40 * s)
		abilityClearW, abilityClearH = 360 * s + 36, 136 * s + 36
		pauseHolder.Position = UDim2.new(1, -12 - 118 * s, 0, 30)
	end
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

	-- Load the art up front so icons don't pop in on the first level-up.
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync(Config.AllIcons)
		end)
	end)

	---------------------------------------------- public API
	function Hud.setPhase(phase)
		pickDim.Visible = phase == "pick"
		endDim.Visible = phase == "end"
		pauseDim.Visible = phase == "paused"
		root.Visible = phase == "play" or phase == "pick" or phase == "paused"
		vignette.Enabled = root.Visible
		abilityPanel.Visible = phase == "play"
		overhead.Enabled = phase == "play"
		if phase ~= "play" then
			tipPanel.Visible = false
		end
		if UserInputService.GamepadEnabled then
			if phase == "end" then
				GuiService.SelectedObject = againBtn
			elseif phase == "pick" then
				GuiService.SelectedObject = cards[1].card
			elseif phase == "paused" then
				GuiService.SelectedObject = resumeBtn
			else
				GuiService.SelectedObject = nil
			end
		end
	end

	function Hud.setAdornee(part)
		overhead.Adornee = part
	end

	local ghostK, ghostAt = 1, os.clock()
	function Hud.setHp(hp, maxHp)
		local k = math.clamp(hp / maxHp, 0, 1)
		hpFill.Size = UDim2.fromScale(k, 1)
		overFill.Size = UDim2.fromScale(k, 1)
		hpText.Text = math.ceil(hp) .. " / " .. maxHp
		local now = os.clock()
		ghostK = math.max(k, ghostK - (now - ghostAt) * 0.35)
		ghostAt = now
		hpGhost.Size = UDim2.fromScale(ghostK, 1)
		-- Below 35% health the screen edges pulse red, harder as it drops.
		local danger = math.clamp(1 - k / 0.35, 0, 1)
		local see = danger <= 0 and 1 or (0.55 - danger * 0.4 + math.sin(now * 6) * 0.15)
		for _, f in dangerEdges do
			f.BackgroundTransparency = see
		end
	end

	function Hud.setAbilities(dashK, flareK, relicK)
		showAbility(dashState, dashK)
		showAbility(flareState, flareK)
		if relicK then
			showAbility(relicState, relicK)
		end
	end

	function Hud.setRelic(relic)
		relicState.button.Visible = relic ~= nil
		relicState.shown = -1
		if relic then
			relicIcon.Image = relic.icon
			relicState.color = relic.color:Lerp(Color3.new(0, 0, 0), 0.35)
		end
	end

	function Hud.setStreak(count, k, frenzy)
		streakPanel.Visible = count >= 5 or frenzy
		streakText.Text = frenzy and ("FRENZY x" .. count) or ("x" .. count)
		streakText.TextColor3 = frenzy and Color3.fromRGB(255, 120, 60) or AMBER
		streakFill.Size = UDim2.fromScale(math.clamp(k, 0, 1), 1)
	end

	function Hud.setArrows(list)
		local cam = workspace.CurrentCamera
		local view = cam.ViewportSize
		local center = view / 2
		for i, a in arrows do
			local target = list and list[i]
			local show = false
			if target then
				local p, onScreen = cam:WorldToViewportPoint(Vector3.new(target.x, 2, target.z))
				local margin = 44
				if not (onScreen and p.X > margin and p.X < view.X - margin and p.Y > margin and p.Y < view.Y - margin) then
					local dir = Vector2.new(p.X, p.Y) - center
					if p.Z < 0 then
						dir = -dir
					end
					if dir.Magnitude > 1 then
						local k = math.min((center.X - margin) / math.max(math.abs(dir.X), 1), (center.Y - margin) / math.max(math.abs(dir.Y), 1))
						local at = center + dir * k
						-- Pins slide up out of the way of the ability buttons.
						if at.X > view.X - abilityClearW and at.Y > view.Y - abilityClearH then
							at = Vector2.new(at.X, view.Y - abilityClearH)
						end
						a.frame.Position = UDim2.fromOffset(at.X, at.Y)
						a.tip.BackgroundColor3 = target.color
						a.dot.BackgroundColor3 = target.color
						a.frame.Rotation = math.deg(math.atan2(dir.Y, dir.X))
						show = true
					end
				end
			end
			a.frame.Visible = show
		end
	end

	local tipToken = 0
	function Hud.tip(text)
		tipToken += 1
		local token = tipToken
		tipText.Text = text
		tipPanel.Visible = true
		task.delay(9, function()
			if token == tipToken then
				tipPanel.Visible = false
			end
		end)
	end

	function Hud.setXp(level, xp, need)
		xpFill.Size = UDim2.fromScale(math.clamp(xp / need, 0, 1), 1)
		xpText.Text = "LEVEL " .. level
	end

	function Hud.setTimer(seconds)
		seconds = math.max(0, math.ceil(seconds))
		timerText.Text = string.format("%02d:%02d", seconds // 60, seconds % 60)
	end

	function Hud.setKills(n)
		killText.Text = "KILLS " .. n
	end

	function Hud.setBoss(name, k)
		bossPanel.Visible = name ~= nil
		if name then
			bossName.Text = name
			bossFill.Size = UDim2.fromScale(math.clamp(k, 0, 1), 1)
		end
	end

	function Hud.flashHurt()
		hurtFlash.BackgroundTransparency = 0.72
		TweenService:Create(hurtFlash, TweenInfo.new(0.25), { BackgroundTransparency = 1 }):Play()
	end

	local bannerToken = 0
	function Hud.banner(text, color)
		bannerToken += 1
		local token = bannerToken
		banner.Text = text
		banner.TextColor3 = color or AMBER
		banner.TextTransparency = 0
		banner.TextStrokeTransparency = 0.3
		popIn(bannerScale, 0, 1.35)
		task.delay(2.2, function()
			if token == bannerToken then
				TweenService:Create(banner, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
			end
		end)
	end

	local function fillSlots(row, slots, maxSlots)
		for _, c in row:GetChildren() do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		for i = 1, maxSlots do
			local s = slots[i]
			local f = new("Frame", { BackgroundColor3 = s and s.color or PANEL, BackgroundTransparency = s and 0 or 0.45, Size = UDim2.fromOffset(44, 44), BorderSizePixel = 0, LayoutOrder = i }, row)
			corner(f, 8)
			stroke(f, (s and s.evolved) and AMBER or INK, (s and s.evolved) and 3 or 2)
			if s then
				label(f, { Size = UDim2.new(1, 0, 0, 30), Font = TITLE_FONT, TextSize = 15, TextColor3 = INK, Text = s.glyph })
				if s.icon then
					local art = new("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 2, Image = s.icon }, f)
					corner(art, 8)
				end
				local pill = new("Frame", { BackgroundColor3 = INK, BackgroundTransparency = 0.15, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 3), Size = UDim2.fromOffset(30, 14), ZIndex = 3 }, f)
				corner(pill, 5)
				label(pill, { Size = UDim2.fromScale(1, 1), Font = TITLE_FONT, TextSize = 11, ZIndex = 4, TextColor3 = s.evolved and AMBER or TEXT, Text = s.evolved and "EVO" or (s.level >= Config.MaxLevel and "MAX" or ("Lv" .. s.level)) })
			end
		end
	end

	function Hud.setSlots(weapons, passives)
		fillSlots(weaponRow, weapons, Config.MaxWeapons)
		fillSlots(passiveRow, passives, Config.MaxPassives)
	end

	function Hud.showPick(title, choices, rerolls)
		pickTitle.Text = title
		popIn(pickTitleScale, 0, 0.7)
		rerollBtn.Visible = (rerolls or 0) > 0
		rerollBtn.Text = "REROLL (" .. (rerolls or 0) .. " left)  [R]"
		for i, c in cards do
			local ch = choices[i]
			c.card.Visible = ch ~= nil
			if ch then
				popIn(c.scale, (i - 1) * 0.07, 0.6)
				local evolve = ch.kind == "evolve"
				c.stroke.Thickness = evolve and 6 or 3
				c.card.BackgroundColor3 = evolve and Color3.fromRGB(70, 54, 40) or PANEL
				c.tag.TextColor3 = evolve and Color3.fromRGB(255, 225, 110) or AMBER
				c.icon.BackgroundColor3 = ch.color
				c.glyph.Text = ch.glyph
				c.art.Image = ch.icon or ""
				c.name.Text = ch.name
				c.tag.Text = ch.tag
				c.desc.Text = ch.desc
				c.stroke.Color = ch.color
			end
		end
	end

	-- Called once the server has paid out the run.
	-- Your build, and how much of the damage each part of it has done.
	function Hud.showPause(rows, charms, stats)
		pauseStats.Text = stats
		for _, c in pauseRows:GetChildren() do
			if c:IsA("Frame") then
				c:Destroy()
			end
		end
		for i, r in rows do
			-- At most 4 weapons plus one row for abilities can appear in a real run.
			local row = new("Frame", { BackgroundColor3 = INK, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 56), LayoutOrder = i }, pauseRows)
			corner(row, 10)
			if r.icon then
				local art = new("ImageLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(6, 5), Size = UDim2.fromOffset(46, 46), Image = r.icon }, row)
				corner(art, 8)
			end
			label(row, { Position = UDim2.fromOffset(62, 4), Size = UDim2.fromOffset(400, 26), Font = TITLE_FONT, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Left, Text = r.name })
			label(row, { Position = UDim2.fromOffset(62, 29), Size = UDim2.fromOffset(440, 22), TextSize = 15, TextColor3 = MUTED, TextXAlignment = Enum.TextXAlignment.Left, Text = r.note })
			local share = math.clamp(r.share, 0, 1)
			local track, fill = bar(row, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -66, 0.5, 0), Size = UDim2.fromOffset(150, 14) }, r.color)
			track.BackgroundColor3 = PANEL_HI
			fill.Size = UDim2.fromScale(share, 1)
			label(row, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -8, 0.5, 0), Size = UDim2.fromOffset(54, 26), Font = TITLE_FONT, TextSize = 19, TextColor3 = AMBER, TextXAlignment = Enum.TextXAlignment.Right, Text = math.floor(share * 100 + 0.5) .. "%" })
		end
		fillSlots(pauseCharms, charms, Config.MaxPassives)
	end

	-- Runs `apply(value)` as a number climbs to its target, ticking as it goes.
	local countToken = 0
	local function countUp(target, seconds, apply)
		local token = countToken
		task.spawn(function()
			local start = os.clock()
			local lastTick = 0
			while token == countToken do
				local k = math.min(1, (os.clock() - start) / seconds)
				apply(math.floor(target * (1 - (1 - k) ^ 3) + 0.5))
				if os.clock() - lastTick > 0.09 and k < 1 then
					lastTick = os.clock()
					V.play("tick", 0.9 + k * 0.5)
				end
				if k >= 1 then
					return
				end
				task.wait()
			end
		end)
	end

	function Hud.setEndOffer(id, name)
		offerRelic = id
		offerBtn.Visible = id ~= nil
		offerBtn.Text = id and ("KEEP " .. string.upper(name) .. " FOREVER") or ""
	end

	-- Called once the server has paid out the run. `gold` is nil if the payout failed.
	function Hud.setEndRewards(gold, news)
		endNews.Text = news or ""
		if news then
			offerBtn.Visible = false
		end
		if gold then
			countUp(gold, 0.9, function(value)
				endGold.Text = "+" .. value .. " gold"
			end)
		else
			endGold.Text = "No gold from this run"
		end
		if news then
			V.play("chest")
		end
	end

	function Hud.showEnd(won, sub, stats, slots)
		countToken += 1
		endTitle.Text = won and "DAWN BREAKS" or "THE LIGHT FADES"
		endTitle.TextColor3 = won and AMBER or Color3.fromRGB(235, 90, 100)
		endStroke.Color = won and AMBER or Color3.fromRGB(150, 60, 80)
		popIn(endTitleScale, 0, 0.7)
		endSub.Text = sub
		timeHead.Text = stats.newBest and "NEW BEST TIME!" or "TIME"
		timeHead.TextColor3 = stats.newBest and Color3.fromRGB(120, 235, 140) or MUTED
		countUp(stats.seconds, 0.7, function(value)
			timeValue.Text = string.format("%02d:%02d", value // 60, value % 60)
		end)
		countUp(stats.level, 0.7, function(value)
			levelValue.Text = tostring(value)
		end)
		countUp(stats.kills, 0.7, function(value)
			killsValue.Text = tostring(value)
		end)
		fillSlots(buildRow, slots, #slots)
		endGold.Text = "Counting..."
		endNews.Text = ""
	end
end

return Hud
