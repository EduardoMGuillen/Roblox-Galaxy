-- CameraController: "vista orbital" opcional para contemplar el sistema completo desde arriba.
-- La camara normal del personaje se restaura al salir o al cambiar de lugar.
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Camera = {}
local ctx = nil
local active = false
local angle = 0
local zoom = 1

-- { distancia horizontal, altura, punto al que mira (relativo a la estrella) }
-- La ultima es la "vista de galaxia": encuadra tambien los sistemas secundarios del fondo.
local ZOOMS = {
	{ 340, 190, Vector3.new(0, 0, 0) },
	{ 230, 110, Vector3.new(0, 0, 0) },
	{ 430, 330, Vector3.new(0, 0, 0) },
	{ 900, 520, Vector3.new(0, 70, -170) },
}
local GALAXY_ZOOM = #ZOOMS

local function stop()
	if not active then return end
	active = false
	RunService:UnbindFromRenderStep("PlanetCollectorOverview")
	local camera = Workspace.CurrentCamera
	if camera then camera.CameraType = Enum.CameraType.Custom end
end

local function step(dt)
	local center = ctx.Universe and ctx.Universe.currentCenter()
	local camera = Workspace.CurrentCamera
	if not center or not camera then
		stop()
		return
	end
	angle = angle + dt * 0.06
	local z = ZOOMS[zoom]
	local pos = center + Vector3.new(math.sin(angle) * z[1], z[2], math.cos(angle) * z[1])
	camera.CameraType = Enum.CameraType.Scriptable
	-- se desliza hasta la vista en vez de saltar (al entrar y al cambiar de zoom)
	local goal = CFrame.lookAt(pos, center + z[3])
	camera.CFrame = camera.CFrame:Lerp(goal, 1 - math.exp(-dt * 3.2))
end

function Camera.isOverview()
	return active
end

local function start(index)
	zoom = index
	if active then return end
	active = true
	RunService:BindToRenderStep("PlanetCollectorOverview", Enum.RenderPriority.Camera.Value + 1, step)
end

-- Alterna: normal -> vista orbital -> zoom cercano -> zoom lejano -> vista de galaxia -> normal
function Camera.toggleOverview()
	if not active then
		if not (ctx.Universe and ctx.Universe.currentCenter()) then return end
		start(1)
		ctx.UI.toast("Vista orbital: pulsa otra vez para cambiar el zoom, ver la galaxia y salir.", "info")
	elseif zoom < #ZOOMS then
		zoom = zoom + 1
		if zoom == GALAXY_ZOOM then ctx.UI.toast("Vista de galaxia: todos tus sistemas.", "info") end
	else
		stop()
	end
end

-- Entra directamente en la vista de galaxia (o sale si ya esta activa)
function Camera.toggleGalaxy()
	if active and zoom == GALAXY_ZOOM then
		stop()
		return
	end
	if not (ctx.Universe and ctx.Universe.currentCenter()) then return end
	start(GALAXY_ZOOM)
end

function Camera.init(context)
	ctx = context
	ctx.Camera = Camera
	ctx.State.on("_Session", function()
		if not ctx.State.locationOwner() then stop() end
	end)
end

return Camera
