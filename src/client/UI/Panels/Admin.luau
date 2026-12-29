-- AdminUI: el dueño del juego elige un jugador conectado, una moneda y una cantidad, y se la da.
-- Este panel solo pide: el servidor (AdminService) comprueba el permiso en cada petición.
return function(ctx, parent)
	local Players = game:GetService("Players")
	local Kit, State, Format, Theme = ctx.Kit, ctx.State, ctx.Format, ctx.Theme
	local C, F = Theme.Colors, Theme.Fonts
	local frame, body = Kit.panel(parent, { Name = "AdminUI", Size = UDim2.fromOffset(800, 520), Title = "Panel de admin", Icon = "🛡️",
		OnClose = function() ctx.UI.close() end })

	local CURRENCIES = {
		{ Id = "Energy", Name = "Energy", Icon = "⚡", Color = C.Energy, Quick = { "10K", "1M", "1B", "100B", "1T", "100T" } },
		{ Id = "Cores", Name = "Cosmic Cores", Icon = "💠", Color = C.Cores, Quick = { "1", "5", "10", "25", "100", "500" } },
		{ Id = "Stardust", Name = "Stardust", Icon = "✨", Color = C.Stardust, Quick = { "50", "100", "500", "1K", "5K", "10K" } },
	}
	local currency = CURRENCIES[1]
	local target = Players.LocalPlayer
	local busy = false
	local refreshPlayers, updateForm

	---------------------------------------------------------------- 1. jugador
	Kit.label(body, "1 · ELIGE UN JUGADOR", { Size = UDim2.fromOffset(280, 24), TextSize = 12, Font = F.Title, Color = C.Cyan })
	local list = Kit.scroll(body, { Size = UDim2.new(0, 280, 1, -30), Position = UDim2.fromOffset(0, 30), Padding = 6, Props = { Name = "PlayerList" } })

	---------------------------------------------------------------- 2. moneda y cantidad
	local form = Kit.frame(body, { Name = "Form", Size = UDim2.new(1, -300, 1, 0), Position = UDim2.fromOffset(300, 0) })
	Kit.label(form, "2 · ELIGE LA MONEDA", { Size = UDim2.new(1, 0, 0, 24), TextSize = 12, Font = F.Title, Color = C.Cyan })
	Kit.tabs(form, { "⚡ Energy", "💠 Cores", "✨ Stardust" }, function(index)
		currency = CURRENCIES[index]
		updateForm(true)
	end, { Size = UDim2.new(1, 0, 0, 36), Position = UDim2.fromOffset(0, 30), Width = 146 })

	Kit.label(form, "3 · ELIGE LA CANTIDAD", { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 82), TextSize = 12, Font = F.Title,
		Color = C.Cyan })
	local quick = Kit.frame(form, { Name = "Quick", Size = UDim2.new(1, 0, 0, 92), Position = UDim2.fromOffset(0, 112) })
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(1 / 3, -6, 0, 42)
	grid.CellPadding = UDim2.fromOffset(8, 8)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = quick
	local quickButtons = {}

	local input = Kit.input(form, { Name = "Amount", Size = UDim2.new(1, 0, 0, 46), Position = UDim2.fromOffset(0, 214),
		Placeholder = "O escríbela: 500, 25K, 5B, 80T…" })
	local preview = Kit.label(form, "", { Size = UDim2.new(1, 0, 0, 52), Position = UDim2.fromOffset(0, 270), TextSize = 16, Wrap = true,
		AlignX = Enum.TextXAlignment.Center })
	local give = Kit.button(form, "", "gold", { Size = UDim2.new(1, 0, 0, 58), Position = UDim2.new(0, 0, 1, -84), TextSize = 19, Font = F.Black,
		Props = { Name = "Give" } })
	Kit.label(form, "Lo regalado no cuenta para el ranking ni para las misiones.", { Size = UDim2.new(1, 0, 0, 20), Position = UDim2.new(0, 0, 1, -20),
		TextSize = 11, Font = F.Body, Color = C.TextDim, AlignX = Enum.TextXAlignment.Center })

	local function amount()
		local value = Format.parse(input.Text)
		if not value then return nil end
		value = math.floor(value)
		if value < 1 or value > ctx.Defs.Config.Economy.MaxCurrency then return nil end
		return value
	end

	updateForm = function(resetAmount)
		if resetAmount then input.Text = "" end
		for index, button in ipairs(quickButtons) do
			button.Text = currency.Icon .. " " .. currency.Quick[index]
		end
		local value = amount()
		if not target then
			preview.Text = "Elige un jugador de la lista."
			preview.TextColor3 = C.TextDim
		elseif value then
			preview.Text = target.DisplayName .. " recibirá " .. currency.Icon .. " " .. Format.price(value) .. " " .. currency.Name
			preview.TextColor3 = currency.Color
		else
			preview.Text = input.Text == "" and "Elige o escribe una cantidad." or "No entiendo esa cantidad. Prueba con 5B o 1500."
			preview.TextColor3 = input.Text == "" and C.TextDim or C.Red
		end
		give.Text = busy and "Enviando…" or (target and ("🎁  DAR A " .. string.upper(target.DisplayName)) or "🎁  DAR")
		Kit.setEnabled(give, target ~= nil and value ~= nil and not busy)
	end

	for index = 1, 6 do
		quickButtons[index] = Kit.button(quick, "", "ghost", { TextSize = 15, Props = { LayoutOrder = index, Name = "Quick" .. index } }, function()
			input.Text = currency.Quick[index]
			updateForm()
		end)
	end
	input:GetPropertyChangedSignal("Text"):Connect(function()
		updateForm()
	end)
	give.Activated:Connect(function()
		local value = amount()
		if busy or not target or not value then return end
		busy = true
		updateForm()
		local result = ctx.UI.request("AdminGrant", target.UserId, currency.Id, value)
		busy = false
		updateForm()
		if result.Ok then
			if ctx.Audio then ctx.Audio.play("success") end
			ctx.UI.toast("✔ " .. result.Data.Name .. " recibió " .. currency.Icon .. " " .. Format.price(result.Data.Amount), "reward")
		end
	end)

	refreshPlayers = function()
		Kit.clear(list)
		local players = Players:GetPlayers()
		if target and not table.find(players, target) then target = nil end
		table.sort(players, function(a, b) return a.Name < b.Name end)
		for index, other in ipairs(players) do
			local button = Kit.button(list, "", other == target and "cyan" or "ghost", { Size = UDim2.new(1, -6, 0, 54),
				Props = { LayoutOrder = index, Name = "Target_" .. other.UserId } }, function()
				target = other
				refreshPlayers()
			end)
			Kit.label(button, other.DisplayName .. (other == Players.LocalPlayer and "  (tú)" or ""), { Size = UDim2.new(1, -24, 0, 24),
				Position = UDim2.fromOffset(12, 6), TextSize = 15 })
			Kit.label(button, "@" .. other.Name, { Size = UDim2.new(1, -24, 0, 18), Position = UDim2.fromOffset(12, 29), TextSize = 12,
				Color = C.TextDim, Font = F.Body })
		end
		updateForm()
	end

	Players.PlayerAdded:Connect(function()
		if frame.Visible then refreshPlayers() end
	end)
	Players.PlayerRemoving:Connect(function(leaving)
		if leaving == target then target = nil end
		task.defer(function()
			if frame.Visible then refreshPlayers() end
		end)
	end)

	return { Frame = frame, OnOpen = refreshPlayers, Refresh = refreshPlayers }
end
