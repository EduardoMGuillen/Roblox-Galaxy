-- Panel de admin (permiso, entrega y rechazo), capsulas finales con apertura x3 y "Abrir otra", y
-- jugadores con UserId negativo (asi los numera Studio en Test > Clients and Servers).
local SIM = ...
SIM.loadProject()
SIM.quiet = true
SIM.isStudio = false -- como en un servidor publicado: solo el dueño (CreatorId = 1) es admin
SIM.start()
SIM.advance(1)
local owner = SIM.addPlayer(1, "Dueno")
local kid = SIM.addPlayer(-2, "Peque")
SIM.advance(3)
SIM.assertNoErrors("arranque")

local Remotes = SIM.getService("ReplicatedStorage").Remotes
local PlayerService
SIM.run("server", function()
	PlayerService = SIM.G.require(SIM.getService("ServerScriptService").Server.Services.PlayerService)
end)
local po, pk = PlayerService.profile(owner), PlayerService.profile(kid)
local function call(p, name, ...)
	local args = table.pack(...)
	SIM.advance(1)
	return SIM.run(p, function() return Remotes[name]:InvokeServer(table.unpack(args, 1, args.n)) end)
end
local function find(container, name)
	local inst = container:FindFirstChild(name, true)
	assert(inst, "no existe el elemento de UI: " .. name)
	return inst
end
local function click(container, name, wait)
	local b = find(container, name)
	assert(SIM.isVisible(b), "boton no visible: " .. name)
	assert(not b:GetAttribute("Disabled"), "boton deshabilitado: " .. name)
	SIM.click(b)
	SIM.advance(wait or 0.7)
	SIM.assertNoErrors("click " .. name)
end

---------------------------------------------------------------- permisos
local rootOwner, rootKid = owner.PlayerGui.MainHUD.Root, kid.PlayerGui.MainHUD.Root
assert(find(rootOwner, "Admin").Visible, "el dueño no ve el boton Admin")
assert(not find(rootKid, "Admin").Visible, "un jugador normal ve el boton Admin")
local before = pk.Energy
assert(not call(kid, "AdminGrant", -2, "Energy", 1e9).Ok and pk.Energy == before, "un jugador normal pudo regalarse Energy")
assert(not call(owner, "AdminGrant", -2, "Planets", 5).Ok, "moneda invalida aceptada")
assert(not call(owner, "AdminGrant", -2, "Energy", -5).Ok, "cantidad negativa aceptada")
assert(not call(owner, "AdminGrant", -2, "Energy", 0 / 0).Ok, "NaN aceptado")
assert(not call(owner, "AdminGrant", 999, "Energy", 5).Ok, "jugador inexistente aceptado")
assert(pk.Energy == before)

---------------------------------------------------------------- entrega desde el panel
click(rootOwner, "Admin")
local panel = owner.PlayerGui.Panels.Root.AdminUI
assert(find(panel, "Give"):GetAttribute("Disabled"), "se puede dar sin cantidad")
click(panel, "Target_-2")
find(panel, "Amount").Text = "300T"
SIM.advance(0.2)
click(panel, "Give")
assert(pk.Energy == before + 300e12, "Energy entregada: " .. pk.Energy)
assert(pk.TotalEnergy == 0 and pk.RunEnergy == 0, "lo regalado no debe contar como generado")
find(panel, "Amount").Text = "no se"
SIM.advance(0.2)
assert(find(panel, "Give"):GetAttribute("Disabled"), "cantidad ilegible aceptada")
for _, b in ipairs(SIM.findAll(panel, function(i) return rawget(i, "__class") == "TextButton" and i.Text:find("Cores") and i.Name == "TextButton" end)) do
	SIM.click(b)
end
SIM.advance(0.2)
click(panel, "Quick4")
click(panel, "Give")
assert(pk.Cores == 25, "Cores entregados: " .. pk.Cores)

---------------------------------------------------------------- UserId negativo: viajar y visitar
call(kid, "SkipTutorial")
local r = call(kid, "Teleport", "universe")
assert(r.Ok and r.Data.Location == "u:-2", "UserId negativo no puede ir a su universo: " .. tostring(r.Error))
SIM.advance(1)
assert(find(rootKid, "OrbitsPanel").Visible, "no se dibuja el universo")
assert(call(owner, "VisitUniverse", -2).Ok, "no se puede visitar a un UserId negativo")

---------------------------------------------------------------- capsulas finales
assert(not call(kid, "OpenCapsule", "extreme", 1).Ok, "Extreme sin Infinity System")
SIM.run("server", function()
	for _, id in ipairs({ "nebula", "void", "celestial", "infinity" }) do
		pk.Systems[id], pk.Slots[id], pk.Placed[id] = true, 3, {}
	end
	pk.Upgrades.core_multi = 1
	PlayerService.sync(kid, "Systems") PlayerService.sync(kid, "Upgrades")
	PlayerService.sync(kid, "Slots") PlayerService.sync(kid, "Placed")
end)
SIM.advance(1)
local endgame = { abyssal = true, nihilus = true, oblivion = true, titanus = true, colossus = true, hyperion = true,
	extremis = true, omega = true, genesis = true }
click(rootKid, "OpenCapsule")
local capsules = kid.PlayerGui.Panels.Root.CapsuleUI
local overlay = kid.PlayerGui.Overlay.Root
for _, id in ipairs({ "void", "titan", "extreme" }) do
	click(capsules, "Capsule_" .. id)
	local energy = pk.Energy
	click(capsules, id == "extreme" and "Open3" or "Open1", 4.5)
	assert(pk.Energy < energy, "no se cobro " .. id)
	local opening = find(overlay, "CapsuleOpening")
	if id == "titan" then
		click(opening, "Again", 4.5) -- repetir sin volver al panel
		assert(math.abs(energy - pk.Energy - 2 * 750e9) < 1e6, "Abrir otra no cobro una segunda capsula")
		opening = find(overlay, "CapsuleOpening")
	elseif id == "extreme" then
		assert(find(opening, "Result3"), "faltan miniaturas en la apertura x3")
		assert(find(opening, "Again"):GetAttribute("Disabled"), "Abrir otra deberia estar deshabilitado sin saldo")
	end
	click(opening, "Keep")
	assert(not overlay:FindFirstChild("CapsuleOpening"), "la apertura no se cerro")
end
local count = 0
for _, inst in pairs(pk.Planets) do
	assert(endgame[inst.Id], "planeta inesperado: " .. inst.Id)
	count = count + 1
end
assert(count == 6, "se esperaban 6 planetas, hay " .. count)
SIM.assertNoErrors("fin")
print("OK admin y capsulas finales")
