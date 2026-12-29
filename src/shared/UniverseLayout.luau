-- UniverseLayout: geometria compartida del universo personal (parcelas, orbitas, plataforma).
-- La usan el servidor (construye la estructura fija) y el cliente (dibuja estrella, orbitas y planetas).
-- La distancia orbital solo organiza la presentacion: nunca afecta a la produccion.
local Config = require(script.Parent.Config)
local World = Config.World

local Layout = {}

Layout.DeckOffset = Vector3.new(0, 30, 262)
Layout.DeckRadius = 38
Layout.OverviewOffset = Vector3.new(0, 210, 300)

-- Sistemas secundarios: los sistemas que no estan activos se ven como sistemas en miniatura al fondo
-- del universo (detras de la estrella, vistos desde la plataforma), inclinados hacia el jugador.
-- Con escala 0.7 la orbita exterior mide ~125 studs: a 480 del centro no toca al sistema activo
-- (orbita exterior 179) ni a sus vecinos (separados mas de 320).
Layout.SatelliteScale = 0.7
Layout.SatelliteDistance = 480
Layout.SatelliteTilt = math.rad(24)
local SATELLITE_SPOTS = { { -62, 110 }, { -22, 200 }, { 22, 200 }, { 62, 110 } } -- { angulo desde -Z, altura }

-- CFrame (centro + plano orbital) del sistema secundario que ocupa el puesto `spot` (1..4)
function Layout.satelliteCFrame(center, spot)
	local s = SATELLITE_SPOTS[((spot - 1) % #SATELLITE_SPOTS) + 1]
	local angle = math.rad(s[1])
	local pos = center + Vector3.new(math.sin(angle) * Layout.SatelliteDistance, s[2], -math.cos(angle) * Layout.SatelliteDistance)
	return CFrame.new(pos) * CFrame.Angles(Layout.SatelliteTilt, 0, 0)
end

function Layout.plotCenter(index)
	return World.PlotOrigin + Vector3.new((index - 1) * World.PlotSpacing, 0, 0)
end

function Layout.orbitRadius(slot)
	return World.OrbitBaseRadius + (slot - 1) * World.OrbitSpacing
end

function Layout.outerRadius()
	return Layout.orbitRadius(Config.Economy.SlotsPerSystem)
end

-- Centro de la plataforma de observacion (el jugador mira hacia la estrella, direccion -Z)
function Layout.deckPosition(center)
	return center + Layout.DeckOffset
end

function Layout.spawnCFrame(center, seed)
	local deck = Layout.deckPosition(center)
	local angle = ((seed or 0) % 8) / 8 * math.pi * 2
	local pos = deck + Vector3.new(math.cos(angle) * 5, 4, 8 + math.sin(angle) * 5)
	return CFrame.new(pos, Vector3.new(center.X, pos.Y, center.Z))
end

-- Angulo orbital sincronizado: depende solo del slot, de la velocidad del planeta y del reloj del servidor
function Layout.orbitAngle(slot, orbitSpeed, serverTime)
	local radius = Layout.orbitRadius(slot)
	local angular = 0.16 * (orbitSpeed or 1) * math.sqrt(World.OrbitBaseRadius / radius)
	return slot * 2.399963 + serverTime * angular
end

function Layout.orbitPosition(center, slot, angle)
	local radius = Layout.orbitRadius(slot)
	return center + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

return Layout
