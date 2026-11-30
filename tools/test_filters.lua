-- Teste fora do jogo: abrir o treinador e comprar não pode mudar os filtros que o jogador deixou.
-- Uso (na pasta do addon): luajit tools/test_filters.lua
-- shortcut: a API do WoW é um objeto "qualquer coisa"; só o treinador e o C_Timer são simulados de verdade.

local any
any = setmetatable({}, {
  __index = function() return any end,
  __call = function() return any end,
  __concat = function() return "" end,
  __tostring = function() return "any" end,
  __add = function() return 0 end, __sub = function() return 0 end,
  __mul = function() return 0 end, __div = function() return 0 end,
  __unm = function() return 0 end,
})

local now, timers, frames = 0, {}, {}
local filter = { available = true, unavailable = false, used = false } -- o padrão do jogador
local updates = 0 -- quantas vezes os filtros dispararam TRAINER_UPDATE

local function fire(event, ...)
  for _, fr in ipairs(frames) do
    if fr.events[event] and fr.scripts.OnEvent then fr.scripts.OnEvent(fr, event, ...) end
  end
end

local function newFrame()
  local fr = { events = {}, scripts = {} }
  frames[#frames + 1] = fr
  return setmetatable(fr, {
    __index = function(_, k)
      if k == "RegisterEvent" or k == "RegisterUnitEvent" then
        return function(self, e) self.events[e] = true end
      elseif k == "SetScript" then
        return function(self, name, fn) self.scripts[name] = fn end
      elseif k == "IsShown" then
        return function() return false end
      end
      return any
    end,
  })
end

setmetatable(_G, { __index = function() return any end })
CreateFrame = function() return newFrame() end
GetTime = function() return now end
C_Timer = { After = function(d, fn) timers[#timers + 1] = { at = now + d, fn = fn } end, NewTicker = any }
print = function() end
GetNumTrainerServices = function() return 0 end
SetTrainerServiceTypeFilter = function(t, on)
  assert(type(on) == "boolean", "Forever pede booleano")
  filter[t] = on
  updates = updates + 1
  fire("TRAINER_UPDATE") -- o jogo avisa na hora que a lista mudou
end
GetTrainerServiceTypeFilter = function(t) return filter[t] end
EAD_SkillPreviewDB = {}

local function advance(sec)
  local stop = now + sec
  while true do
    table.sort(timers, function(a, b) return a.at < b.at end)
    local t = timers[1]
    if not t or t.at > stop then break end
    table.remove(timers, 1)
    now = t.at
    t.fn()
  end
  now = stop
end

local ns = { L = setmetatable({}, { __index = function(_, k) return k end }) }
for _, file in ipairs({ "Data.lua", "Professions.lua", "Core.lua" }) do
  assert(loadfile(file))("EAD_SkillPreview", ns)
end
fire("ADDON_LOADED", "EAD_SkillPreview")

local function same(where)
  assert(filter.available == true and filter.unavailable == false and filter.used == false,
    where .. ": filtros mudaram (" .. tostring(filter.available) .. "," .. tostring(filter.unavailable)
      .. "," .. tostring(filter.used) .. ")")
end

-- abrir o treinador
fire("TRAINER_SHOW")
assert(filter.unavailable and filter.used, "a leitura precisa de todos os filtros ligados")
advance(1)
same("depois de abrir")

-- comprar algo: um TRAINER_UPDATE de verdade, bem depois
advance(1)
local before = updates
fire("TRAINER_UPDATE")
advance(1)
same("depois de comprar")
assert(updates == before + 6, "a releitura liga e devolve os 3 filtros uma vez só")

-- sem compra, nada mais roda (as nossas trocas de filtro não viram releitura sem fim)
before = updates
advance(5)
assert(updates == before, "releitura em laço: " .. (updates - before) .. " trocas sem compra")

io.write("OK: filtros preservados ao abrir e ao comprar\n")
