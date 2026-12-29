-- AdminService: herramientas del dueño del juego. Permite dar monedas a un jugador conectado.
-- El permiso se comprueba SIEMPRE en el servidor; el cliente solo usa _Session.IsAdmin para saber si
-- dibuja el boton. Lo que se regala no cuenta como Energy generada (ni ranking ni misiones).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Defs = require(Shared.Defs)
local Format = require(Shared.Util.Format)
local Net = require(script.Parent.Parent.Net)
local Config = Defs.Config

local AdminService = {}
local S = nil
local admins = {} -- [player] = true

local CURRENCY_NAMES = { Energy = "⚡ Energy", Cores = "💠 Cosmic Cores", Stardust = "✨ Stardust" }

-- Puede esperar (consulta de grupo): se llama una vez al entrar y se guarda el resultado
local function checkAdmin(player)
	if RunService:IsStudio() then return true end
	if table.find(Config.AdminUserIds, player.UserId) then return true end
	if game.CreatorType == Enum.CreatorType.User then
		return player.UserId == game.CreatorId
	end
	local ok, rank = pcall(function()
		return player:GetRankInGroup(game.CreatorId)
	end)
	return ok and rank == 255 -- dueño del grupo
end

function AdminService.isAdmin(player)
	return admins[player] == true
end

local function grant(player, targetUserId, currency, amount)
	if not AdminService.isAdmin(player) then return false, "Solo el administrador puede hacer esto." end
	local label = CURRENCY_NAMES[currency]
	if not label then return false, "Moneda desconocida." end
	local target = Players:GetPlayerByUserId(targetUserId)
	if not target or not S.PlayerService.isLoaded(target) then return false, "Ese jugador ya no está en el servidor." end
	amount = math.floor(amount)
	if not S.EconomyService.add(target, currency, amount, "admin:" .. tostring(player.UserId)) then
		return false, "No se pudo entregar."
	end
	print(string.format("[Admin] %s dio %s %s a %s", player.Name, Format.number(amount), currency, target.Name))
	S.PlayerService.updateLeaderstats(target)
	S.PlayerService.notify(target, "reward", "🎁 ¡Un administrador te ha dado " .. Format.price(amount) .. " " .. label .. "!")
	return true, { Name = target.DisplayName, Amount = amount, Currency = currency }
end

function AdminService.Init(services)
	S = services
	S.PlayerService.onLoaded(function(player, session)
		task.spawn(function()
			if not checkAdmin(player) or player.Parent ~= Players then return end
			admins[player] = true
			session.Derived._Session.IsAdmin = true
			S.PlayerService.sync(player, "_Session", "IsAdmin")
		end)
	end)
	S.PlayerService.onLeaving(function(player)
		admins[player] = nil
	end)
	Net.handle("AdminGrant", { Args = { { "integer", Min = -1e15, Max = 1e15 }, { "string", Max = 16 },
		{ "number", Min = 1, Max = Config.Economy.MaxCurrency } }, Cooldown = 0.3 }, grant)
end

function AdminService.Start() end

return AdminService
