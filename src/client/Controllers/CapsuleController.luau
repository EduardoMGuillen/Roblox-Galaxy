-- CapsuleController: animacion de apertura de capsulas. Solo reproduce el resultado que ya decidio el
-- servidor: la capsula se carga (la luz delata la rareza) -> estalla -> rayos y chispas -> el planeta
-- emerge girando -> datos. Cuanto mas raro, mas larga y espectacular. Se salta tocando la pantalla
-- (o para siempre en Ajustes) y respeta "Efectos reducidos".
local RunService = game:GetService("RunService")

local Capsule = {}
local ctx = nil
local playing = false
local queue = {}

local CENTER = Vector2.new(0.5, 0.5)
local WHITE = Color3.new(1, 1, 1)

-- segundos de carga segun el orden de rareza (1 comun ... 7 secreto)
local CHARGE_TIME = { 0.8, 0.85, 1, 1.25, 1.55, 1.9, 2.3 }

-- El mejor resultado (mayor rareza; variante y novedad como desempate) es el protagonista
local function bestOf(results)
	local Defs = ctx.Defs
	local function score(r)
		local s = Defs.Rarities.ById[r.Rarity].Order * 10
		if r.V ~= "none" then s = s + 5 end
		if r.New then s = s + 1 end
		return s
	end
	local best = results[1]
	for _, r in ipairs(results) do
		if score(r) > score(best) then best = r end
	end
	return best
end

-- Abanico de rayos de luz que nace del centro. Devuelve el marco que se hace girar.
local function buildRays(parent, center, color, count, length)
	local Kit = ctx.Kit
	local holder = Kit.frame(parent, { Name = "Rays", Size = UDim2.fromOffset(10, 10), Position = center, AnchorPoint = CENTER })
	for i = 1, count do
		local ray = Kit.frame(holder, { Name = "Ray", Size = UDim2.fromOffset(i % 2 == 0 and 30 or 16, length), Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = CENTER, Rotation = i / count * 180, BackgroundColor3 = color, BackgroundTransparency = 0 })
		local gradient = Kit.gradient(ray, WHITE, WHITE, 90)
		gradient.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.55),
			NumberSequenceKeypoint.new(1, 1) })
	end
	local scale = Instance.new("UIScale")
	scale.Scale = 0.1
	scale.Parent = holder
	Kit.tween(scale, 0.5, { Scale = 1 }, Enum.EasingStyle.Back)
	return holder
end

-- Chispas que salen disparadas del centro
local function burst(parent, center, colors, count, distance)
	local Kit = ctx.Kit
	local rng = Random.new()
	for i = 1, count do
		local size = rng:NextInteger(6, 16)
		local angle = i / count * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
		local reach = distance * rng:NextNumber(0.55, 1.1)
		local spark = Kit.box(parent, colors[i % #colors + 1], 0, { Name = "Spark", Size = UDim2.fromOffset(size, size), Position = center,
			AnchorPoint = CENTER }, 8)
		Kit.tween(spark, rng:NextNumber(0.6, 1.1), { Size = UDim2.fromOffset(2, 2), BackgroundTransparency = 1,
			Position = UDim2.new(center.X.Scale, center.X.Offset + math.cos(angle) * reach, center.Y.Scale, center.Y.Offset + math.sin(angle) * reach) })
		task.delay(1.2, function() spark:Destroy() end)
	end
end

-- Onda expansiva
local function shockwave(parent, center, color, size, seconds)
	local Kit = ctx.Kit
	local ring = Kit.box(parent, color, 1, { Name = "Shockwave", Size = UDim2.fromOffset(60, 60), Position = center, AnchorPoint = CENTER }, 1000)
	local stroke = Kit.stroke(ring, color, 8, 0)
	Kit.tween(ring, seconds, { Size = UDim2.fromOffset(size, size) })
	Kit.tween(stroke, seconds, { Transparency = 1, Thickness = 1 })
	task.delay(seconds + 0.05, function() ring:Destroy() end)
end

-- Tira de miniaturas con todo lo obtenido en una apertura x3 / x10
local function buildStrip(stage, results, best)
	local Kit, Defs, Theme = ctx.Kit, ctx.Defs, ctx.Theme
	local C = Theme.Colors
	local strip = Kit.frame(stage, { Name = "Results", Size = UDim2.new(1, 0, 0, 84), Position = UDim2.fromOffset(0, 408) })
	Kit.listLayout(strip, 6, true, true)
	for index, r in ipairs(results) do
		local def = Defs.Planets.ById[r.Id]
		local rarity = Defs.Rarities.ById[def.Rarity]
		local variant = Defs.Variants.get(r.V)
		local chip = Kit.box(strip, C.Row, 0.1, { Name = "Result" .. index, Size = UDim2.fromOffset(64, 84), LayoutOrder = index }, 8)
		Kit.stroke(chip, rarity.Color, r == best and 3 or 1.5, 0)
		Kit.viewport(chip, r.Id, r.V, false, { Size = UDim2.fromOffset(56, 52), Position = UDim2.fromOffset(4, 3) })
		Kit.label(chip, def.Name, { Size = UDim2.new(1, -4, 0, 14), Position = UDim2.fromOffset(2, 54), TextSize = 10, AlignX = Enum.TextXAlignment.Center,
			Color = rarity.Color })
		Kit.label(chip, r.New and "NUEVO" or (variant.Id ~= "none" and (variant.Icon .. " " .. variant.Name) or ""), { Size = UDim2.new(1, -4, 0, 13),
			Position = UDim2.fromOffset(2, 68), TextSize = 9, AlignX = Enum.TextXAlignment.Center, Color = r.New and C.Gold or variant.Color })
		local pop = Instance.new("UIScale")
		pop.Scale = 0
		pop.Parent = chip
		task.delay(0.25 + index * 0.07, function()
			if chip.Parent then Kit.tween(pop, 0.22, { Scale = 1 }, Enum.EasingStyle.Back) end
		end)
	end
end

local function reveal(root, data, skipIntro)
	local Kit, Defs, Format, Progression, Theme = ctx.Kit, ctx.Defs, ctx.Format, ctx.Progression, ctx.Theme
	local C, F = Theme.Colors, Theme.Fonts
	local capsuleDef = Defs.Capsules.ById[data.Capsule]
	local results = data.Results
	local best = bestOf(results)
	local def = Defs.Planets.ById[best.Id]
	local rarity = Defs.Rarities.ById[def.Rarity]
	local variant = Defs.Variants.get(best.V)
	local batch = #results > 1
	local reduced = (ctx.State.Data.Settings or {}).ReducedEffects == true
	local skipped = skipIntro
	local finished = false
	local heroY = batch and 178 or 205
	local heroCenter = UDim2.new(0.5, 0, 0, heroY)

	local stage = Kit.frame(root, { Name = "Stage", Size = UDim2.fromOffset(720, 560), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = CENTER })
	local effects = Kit.frame(stage, { Name = "Effects", Size = UDim2.fromScale(1, 1) })
	local title = Kit.label(stage, string.upper(capsuleDef.Name), { Size = UDim2.new(1, 0, 0, 40), TextSize = 26, Font = F.Title,
		AlignX = Enum.TextXAlignment.Center, Color = capsuleDef.Color, Stroke = true })

	local pillCenter = UDim2.fromOffset(360, 230)
	local glow = Kit.box(effects, capsuleDef.Color, 0.75, { Name = "Glow", Size = UDim2.fromOffset(250, 250), Position = pillCenter, AnchorPoint = CENTER }, 1000)
	-- la capsula tiembla moviendose, no rotando: Roblox deja de recortar los hijos de un marco rotado
	local pill = Kit.capsule(stage, capsuleDef, { Name = "Pill", Size = UDim2.fromOffset(130, 260), Position = pillCenter, AnchorPoint = CENTER })
	local pillScale = Instance.new("UIScale")
	pillScale.Scale = 0.3
	pillScale.Parent = pill

	local flash = Kit.frame(root, { Name = "Flash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 1, ZIndex = 5 })

	local catcher = Instance.new("TextButton")
	catcher.Name = "Skip"
	catcher.Text = ""
	catcher.BackgroundTransparency = 1
	catcher.Size = UDim2.fromScale(1, 1)
	catcher.ZIndex = 4
	catcher.Parent = root
	local skipConn = catcher.Activated:Connect(function()
		skipped = true
	end)
	local hint = Kit.label(root, "Toca para saltar", { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.new(0, 0, 1, -40), TextSize = 13,
		AlignX = Enum.TextXAlignment.Center, Color = C.TextDim })

	local function waitOrSkip(seconds)
		local t = 0
		while t < seconds and not skipped do
			t = t + task.wait()
		end
	end

	if not skipped then
		if ctx.Audio then ctx.Audio.play("charge") end
		Kit.tween(pillScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
		waitOrSkip(0.3)
		-- carga: tiembla cada vez mas y, hacia el final, la luz cambia al color de la rareza
		local duration = CHARGE_TIME[rarity.Order] or 1
		local t = 0
		while t < duration and not skipped do
			t = t + task.wait()
			local p = math.min(1, t / duration)
			local tint = capsuleDef.Color:Lerp(rarity.Color, math.clamp((p - 0.45) / 0.4, 0, 1))
			local size = 250 + p * 190 + math.sin(t * 22) * 10
			glow.Size = UDim2.fromOffset(size, size)
			glow.BackgroundTransparency = 0.78 - p * 0.4
			glow.BackgroundColor3 = tint
			if not reduced then
				local shake = p * p * 11
				pill.Position = UDim2.fromOffset(360 + math.sin(t * 61) * shake, 230 + math.cos(t * 53) * shake * 0.7)
				pillScale.Scale = 1 + p * 0.1
			end
		end
	end
	if not skipped then
		-- las dos mitades salen despedidas
		Kit.tween(pill.Top, 0.28, { Position = UDim2.new(0, 0, 0, -260) })
		Kit.tween(pill.Bottom, 0.28, { Position = UDim2.new(0, 0, 0.5, 260) })
		pill.Band:Destroy()
		if not reduced then
			flash.BackgroundTransparency = rarity.Order >= 5 and 0.05 or 0.35
			flash.BackgroundColor3 = WHITE:Lerp(rarity.Color, 0.25)
			Kit.tween(flash, 0.5, { BackgroundTransparency = 1 })
		end
		waitOrSkip(0.16)
	end
	pill:Destroy()
	glow:Destroy()
	hint:Destroy()
	skipConn:Disconnect()
	catcher:Destroy()
	if ctx.Audio then
		ctx.Audio.play(rarity.Order >= 4 and "fanfare" or "reveal")
	end

	-- escenario del planeta: rayos, onda y chispas segun la rareza
	local rays = nil
	if not reduced then
		rays = buildRays(effects, heroCenter, rarity.Color, 4 + rarity.Order * 2, 420 + rarity.Order * 45)
		shockwave(effects, heroCenter, rarity.Color, 760, 0.7)
		if rarity.Order >= 5 then
			task.delay(0.18, function()
				if effects.Parent then shockwave(effects, heroCenter, WHITE, 980, 0.9) end
			end)
		end
		burst(effects, heroCenter, { rarity.Color, capsuleDef.CoreColor, WHITE }, 10 + rarity.Order * 5, 260 + rarity.Order * 20)
	end

	title.Text = (best.New and "¡NUEVO DESCUBRIMIENTO!") or (best.NewVariant and "¡NUEVA VARIANTE!") or string.upper(capsuleDef.Name)
	title.TextColor3 = (best.New or best.NewVariant) and C.Gold or capsuleDef.Color
	local heroSize = batch and 240 or 300
	local halo = Kit.box(stage, rarity.Color, 0.8, { Name = "Halo", Size = UDim2.fromOffset(heroSize + 30, heroSize + 30), Position = heroCenter,
		AnchorPoint = CENTER }, 1000)
	Kit.stroke(halo, rarity.Color, 3, 0.1)
	local view = Kit.viewport(stage, best.Id, best.V, false, { Size = UDim2.fromOffset(heroSize, heroSize), Position = heroCenter, AnchorPoint = CENTER })
	for _, target in ipairs({ halo, view }) do
		local scale = Instance.new("UIScale")
		scale.Scale = 0.15
		scale.Parent = target
		Kit.tween(scale, 0.5, { Scale = 1 }, Enum.EasingStyle.Back)
	end
	Kit.spin(view, 0.9)
	local conn = RunService.Heartbeat:Connect(function(dt)
		if rays and rays.Parent then rays.Rotation = (rays.Rotation + dt * 14) % 360 end
	end)

	local info = Kit.frame(stage, { Name = "Info", Size = UDim2.new(1, 0, 0, 96), Position = UDim2.fromOffset(0, batch and 312 or 376) })
	Kit.label(info, def.Name, { Size = UDim2.new(1, 0, 0, 40), TextSize = 34, Font = F.Black, AlignX = Enum.TextXAlignment.Center,
		Color = rarity.Color, Stroke = true })
	local sub = Kit.rarityText(def.Rarity) .. "   ·   " .. def.TypeLabel
	if variant.Id ~= "none" then sub = sub .. "   ·   " .. variant.Icon .. " " .. variant.Name end
	Kit.label(info, sub, { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 41), TextSize = 16, AlignX = Enum.TextXAlignment.Center,
		Stroke = true })
	Kit.label(info, "⚡ " .. Format.rate(Progression.planetRate({ Id = best.Id, V = best.V, E = false })) .. " base",
		{ Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 66), TextSize = 17, AlignX = Enum.TextXAlignment.Center, Color = C.Energy,
			Stroke = true })
	if batch then buildStrip(stage, results, best) end

	local buttons = Kit.frame(stage, { Name = "Buttons", Size = UDim2.new(1, 0, 0, 50), Position = UDim2.new(0, 0, 1, -50) })
	local layout = Kit.listLayout(buttons, 10, true)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	local function finish()
		finished = true
	end
	Kit.button(buttons, "Guardar", "ghost", { Size = UDim2.fromOffset(140, 48), Props = { LayoutOrder = 1, Name = "Keep" } }, finish)
	Kit.button(buttons, "Colocar en órbita", "primary", { Size = UDim2.fromOffset(180, 48), TextSize = 15, Props = { LayoutOrder = 2, Name = "Place" } },
		function()
			finish()
			ctx.UI.open("Inventory", { Select = best.Uid, Place = true })
		end)
	Kit.button(buttons, "Inspeccionar", "cyan", { Size = UDim2.fromOffset(150, 48), TextSize = 15, Props = { LayoutOrder = 3, Name = "Inspect" } }, function()
		finish()
		ctx.UI.open("Inventory", { Select = best.Uid })
	end)
	-- repetir la misma apertura sin volver al panel
	local again = Kit.button(buttons, "Abrir otra" .. (batch and (" x" .. #results) or "") .. "\n⚡ " .. Format.price(data.Spent), "gold",
		{ Size = UDim2.fromOffset(180, 48), TextSize = 14, Props = { LayoutOrder = 4, Name = "Again" } }, function()
			if finished then return end
			finish()
			local result = ctx.UI.request("OpenCapsule", data.Capsule, #results)
			if result.Ok then Capsule.play(result.Data) end
		end)
	Kit.setEnabled(again, (ctx.State.Data.Energy or 0) >= data.Spent)
	while not finished do
		task.wait(0.05)
	end
	conn:Disconnect()
end

local function run(data)
	local Kit, Theme = ctx.Kit, ctx.Theme
	local settings = ctx.State.Data.Settings or {}
	local root = Kit.frame(ctx.UI.overlay(), { Name = "CapsuleOpening", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.Colors.Dark,
		BackgroundTransparency = 0.12, Active = true, ZIndex = 30 })
	local ok, err = pcall(reveal, root, data, settings.SkipCapsuleAnimation == true)
	if not ok then warn("[Capsule] " .. tostring(err)) end
	root:Destroy()
end

-- Reproduce la apertura del resultado recibido del servidor (en cola si ya hay una en curso)
function Capsule.play(data)
	table.insert(queue, data)
	if playing then return end
	playing = true
	task.spawn(function()
		while #queue > 0 do
			run(table.remove(queue, 1))
		end
		playing = false
	end)
end

function Capsule.isPlaying()
	return playing
end

function Capsule.init(context)
	ctx = context
	ctx.Capsule = Capsule
end

return Capsule
