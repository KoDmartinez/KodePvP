-- KODE PvP - Firmas digitales (SHA-256 + RSA de 512 bits, en Lua puro)
-- Sirven para que nadie pueda hacerse pasar por el dueño o un administrador:
-- sus acciones van firmadas con una llave privada que solo está en su PC y
-- cualquiera puede comprobarlas con la llave pública, que viaja en el registro.
local ADDON, ns = ...
ns.defer(function() -- (1.0.2) se ejecuta en ADDON_LOADED (Boot.lua)
local K = {}
ns.Crypto = K

local floor = math.floor

---------------------------------------------------------------------------
-- Operaciones de bits de 32 bits (la librería "bit" del juego si existe)
---------------------------------------------------------------------------
local M32 = 4294967296
local band, bxor, bnot, rshift, lshift
local B = _G.bit
if B and B.band and B.bxor then
  local function u(x) if x < 0 then return x + M32 end return x end
  band = function(a, b) return u(B.band(a, b)) end
  bxor = function(a, b) return u(B.bxor(a, b)) end
  bnot = function(a) return u(B.bnot(a)) end
  rshift = function(a, n) return u(B.rshift(a, n)) end
  lshift = function(a, n) return u(B.lshift(a, n)) end
else
  -- Sin librería: por bloques de 4 bits con tablas
  local XOR4, AND4 = {}, {}
  for a = 0, 15 do
    for b = 0, 15 do
      local x, y, r1, r2, p = a, b, 0, 0, 1
      for _ = 1, 4 do
        local ba, bb = x % 2, y % 2
        if ba ~= bb then r1 = r1 + p end
        if ba == 1 and bb == 1 then r2 = r2 + p end
        x, y, p = (x - ba) / 2, (y - bb) / 2, p * 2
      end
      XOR4[a * 16 + b], AND4[a * 16 + b] = r1, r2
    end
  end
  local function op(t, a, b)
    local r, p = 0, 1
    for _ = 1, 8 do
      local x, y = a % 16, b % 16
      r = r + t[x * 16 + y] * p
      a, b, p = (a - x) / 16, (b - y) / 16, p * 16
    end
    return r
  end
  band = function(a, b) return op(AND4, a, b) end
  bxor = function(a, b) return op(XOR4, a, b) end
  bnot = function(a) return M32 - 1 - a end
  rshift = function(a, n) return floor(a / 2 ^ n) end
  lshift = function(a, n) return (a * 2 ^ n) % M32 end
end
local function rrot(x, n) return (rshift(x, n) + lshift(x, 32 - n)) % M32 end

---------------------------------------------------------------------------
-- SHA-256
---------------------------------------------------------------------------
local KT = {
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
}

function K.sha256(msg)
  local len = #msg
  msg = msg .. "\128" .. string.rep("\0", (55 - len) % 64)
  local bits = len * 8
  local tail = {}
  for i = 8, 1, -1 do tail[i] = string.char(bits % 256); bits = floor(bits / 256) end
  msg = msg .. table.concat(tail)
  local h = { 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 }
  local w = {}
  for chunk = 1, #msg, 64 do
    for i = 0, 15 do
      local a, b, c, d = msg:byte(chunk + i * 4, chunk + i * 4 + 3)
      w[i] = ((a * 256 + b) * 256 + c) * 256 + d
    end
    for i = 16, 63 do
      local x, y = w[i - 15], w[i - 2]
      local s0 = bxor(bxor(rrot(x, 7), rrot(x, 18)), rshift(x, 3))
      local s1 = bxor(bxor(rrot(y, 17), rrot(y, 19)), rshift(y, 10))
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % M32
    end
    local a, b, c, d, e, f, g, hh = h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8]
    for i = 0, 63 do
      local S1 = bxor(bxor(rrot(e, 6), rrot(e, 11)), rrot(e, 25))
      local ch = bxor(band(e, f), band(bnot(e), g))
      local t1 = (hh + S1 + ch + KT[i + 1] + w[i]) % M32
      local S0 = bxor(bxor(rrot(a, 2), rrot(a, 13)), rrot(a, 22))
      local maj = bxor(bxor(band(a, b), band(a, c)), band(b, c))
      local t2 = (S0 + maj) % M32
      hh, g, f, e, d, c, b, a = g, f, e, (d + t1) % M32, c, b, a, (t1 + t2) % M32
    end
    h[1], h[2], h[3], h[4] = (h[1] + a) % M32, (h[2] + b) % M32, (h[3] + c) % M32, (h[4] + d) % M32
    h[5], h[6], h[7], h[8] = (h[5] + e) % M32, (h[6] + f) % M32, (h[7] + g) % M32, (h[8] + hh) % M32
  end
  local out = {}
  -- (en dos mitades: el juego no formatea con %x numeros de 2^31 o mas)
  for i = 1, 8 do out[i] = string.format("%04x%04x", floor(h[i] / 65536), h[i] % 65536) end
  return table.concat(out)
end

---------------------------------------------------------------------------
-- Enteros grandes: listas de "dígitos" de 24 bits (el menos significativo primero)
---------------------------------------------------------------------------
local BASE = 16777216 -- 2^24
local function trim(a) while #a > 1 and a[#a] == 0 do a[#a] = nil end return a end

local function fromHex(s)
  s = s:gsub("^0+", "")
  local a = {}
  local i = #s
  while i >= 1 do
    local j = math.max(1, i - 5)
    a[#a + 1] = tonumber(s:sub(j, i), 16)
    i = j - 1
  end
  if #a == 0 then a[1] = 0 end
  return a
end
local function toHex(a)
  local t = {}
  for i = #a, 1, -1 do t[#t + 1] = string.format("%06x", a[i]) end
  local s = table.concat(t):gsub("^0+", "")
  return s == "" and "0" or s
end
local function cmp(a, b)
  if #a ~= #b then return #a < #b and -1 or 1 end
  for i = #a, 1, -1 do if a[i] ~= b[i] then return a[i] < b[i] and -1 or 1 end end
  return 0
end
local function sub(a, b) -- a - b (a >= b)
  local r, c = {}, 0
  for i = 1, #a do
    local v = a[i] - (b[i] or 0) - c
    if v < 0 then v = v + BASE; c = 1 else c = 0 end
    r[i] = v
  end
  return trim(r)
end
local function mul(a, b)
  local r = {}
  for i = 1, #a + #b do r[i] = 0 end
  for i = 1, #a do
    local ai, c = a[i], 0
    if ai ~= 0 then
      for j = 1, #b do
        local v = r[i + j - 1] + ai * b[j] + c
        c = floor(v / BASE)
        r[i + j - 1] = v - c * BASE
      end
      local k = i + #b
      while c > 0 do
        local v = r[k] + c
        c = floor(v / BASE)
        r[k] = v - c * BASE
        k = k + 1
      end
    end
  end
  return trim(r)
end
local function addSmall(a, s)
  local r, c = {}, s
  for i = 1, #a do
    local v = a[i] + c
    c = floor(v / BASE)
    r[i] = v - c * BASE
  end
  if c > 0 then r[#r + 1] = c end
  return r
end
local function modSmall(a, m)
  local r = 0
  for i = #a, 1, -1 do r = (r * BASE + a[i]) % m end
  return r
end
local function divSmall(a, m)
  local q, r = {}, 0
  for i = #a, 1, -1 do
    local v = r * BASE + a[i]
    q[i] = floor(v / m)
    r = v - q[i] * m
  end
  return trim(q), r
end
local function bitLen(a)
  local top = a[#a]
  local n = (#a - 1) * 24
  while top > 0 do n = n + 1; top = floor(top / 2) end
  return n
end
local function getBit(a, i) -- i desde 0
  local limb = a[floor(i / 24) + 1] or 0
  return floor(limb / 2 ^ (i % 24)) % 2
end

-- Multiplicación de Montgomery (n impar, R = BASE^#n)
local function mont(n)
  local len = #n
  -- n' = -n^-1 mod BASE (Newton)
  local n0 = n[1]
  local inv = 1
  for _ = 1, 5 do inv = (inv * (2 - (n0 * inv) % BASE)) % BASE end
  local np = (BASE - inv) % BASE
  local function lo(x, y) -- (x*y) mod BASE sin perder precisión
    local xh, xl = floor(x / 4096), x % 4096
    return ((xh * y % BASE) * 4096 + xl * y) % BASE
  end
  local ctx = { n = n, len = len }
  function ctx.mul(a, b)
    local t = {}
    for i = 1, len * 2 + 2 do t[i] = 0 end
    for i = 1, len do
      local ai = a[i] or 0
      local c = 0
      for j = 1, len do
        local v = t[i + j - 1] + ai * (b[j] or 0) + c
        c = floor(v / BASE)
        t[i + j - 1] = v - c * BASE
      end
      local k = i + len
      while c > 0 do local v = t[k] + c; c = floor(v / BASE); t[k] = v - c * BASE; k = k + 1 end
      local m = lo(t[i], np)
      c = 0
      for j = 1, len do
        local v = t[i + j - 1] + m * n[j] + c
        c = floor(v / BASE)
        t[i + j - 1] = v - c * BASE
      end
      k = i + len
      while c > 0 do local v = t[k] + c; c = floor(v / BASE); t[k] = v - c * BASE; k = k + 1 end
    end
    local r = {}
    for i = 1, len + 1 do r[i] = t[i + len] end
    trim(r)
    if cmp(r, n) >= 0 then r = sub(r, n) end
    return r
  end
  -- R mod n y R^2 mod n (duplicando)
  local x = { 1 }
  for _ = 1, len * 24 * 2 do
    x = addSmall(x, 0)
    local c = 0
    for i = 1, #x do
      local v = x[i] * 2 + c
      c = floor(v / BASE)
      x[i] = v - c * BASE
    end
    if c > 0 then x[#x + 1] = c end
    if cmp(x, n) >= 0 then x = sub(x, n) end
  end
  ctx.r2 = x
  return ctx
end

local function modexp(base, e, n)
  local ctx = mont(n)
  local b = base
  while cmp(b, n) >= 0 do b = sub(b, n) end -- (solo se usa con base < n o base pequeña)
  local bm = ctx.mul(b, ctx.r2)
  local acc = ctx.mul({ 1 }, ctx.r2)
  for i = bitLen(e) - 1, 0, -1 do
    acc = ctx.mul(acc, acc)
    if getBit(e, i) == 1 then acc = ctx.mul(acc, bm) end
  end
  return ctx.mul(acc, { 1 })
end
K._modexp = function(b, e, n) return toHex(modexp(fromHex(b), fromHex(e), fromHex(n))) end

---------------------------------------------------------------------------
-- Aleatoriedad (varias fuentes mezcladas con SHA-256)
---------------------------------------------------------------------------
local pool = ""
local function entropy()
  local t = {}
  t[#t + 1] = tostring(GetTime and GetTime() or 0)
  t[#t + 1] = tostring(debugprofilestop and debugprofilestop() or os and os.clock and os.clock() or 0)
  t[#t + 1] = tostring(time and time() or 0)
  t[#t + 1] = tostring(collectgarbage("count"))
  t[#t + 1] = tostring({})
  t[#t + 1] = tostring(math.random())
  return table.concat(t, "/")
end
local counter = 0
local function randomHex(nhex)
  local out = {}
  local got = 0
  while got < nhex do
    counter = counter + 1
    pool = K.sha256(pool .. entropy() .. counter)
    out[#out + 1] = pool
    got = got + 64
  end
  return table.concat(out):sub(1, nhex)
end

---------------------------------------------------------------------------
-- Generación de llaves
---------------------------------------------------------------------------
local SMALL = {}
do
  local n = 3
  while #SMALL < 300 do
    local p = true
    for _, q in ipairs(SMALL) do if q * q > n then break end if n % q == 0 then p = false; break end end
    if p then SMALL[#SMALL + 1] = n end
    n = n + 2
  end
end

local function isProbablePrime(p)
  for _, q in ipairs(SMALL) do if modSmall(p, q) == 0 then return false end end
  -- Miller-Rabin
  local pm1 = sub(p, { 1 })
  local d, s = pm1, 0
  while d[1] % 2 == 0 do d = divSmall(d, 2); s = s + 1 end
  local ctx = mont(p)
  local one = ctx.mul({ 1 }, ctx.r2)
  local mone = ctx.mul(pm1, ctx.r2)
  for _, a in ipairs({ 2, 3, 5, 7, 11, 13 }) do
    local x = ctx.mul({ a }, ctx.r2)
    local acc = one
    for i = bitLen(d) - 1, 0, -1 do
      acc = ctx.mul(acc, acc)
      if getBit(d, i) == 1 then acc = ctx.mul(acc, x) end
    end
    if cmp(acc, one) ~= 0 and cmp(acc, mone) ~= 0 then
      local ok = false
      for _ = 1, s - 1 do
        acc = ctx.mul(acc, acc)
        if cmp(acc, mone) == 0 then ok = true; break end
      end
      if not ok then return false end
    end
  end
  return true
end

local E = 65537
local function randomPrime(bits, yield)
  while true do
    local h = randomHex(bits / 4)
    -- bit alto a 1 (tamaño exacto) y número impar
    local first = (tonumber(h:sub(1, 1), 16) % 4) + 12
    local last = tonumber(h:sub(-1), 16)
    if last % 2 == 0 then last = last + 1 end
    h = string.format("%x", first) .. h:sub(2, -2) .. string.format("%x", last)
    local p = fromHex(h)
    for _ = 1, 400 do -- busca el siguiente primo
      if modSmall(p, E) ~= 1 and isProbablePrime(p) then return p end
      p = addSmall(p, 2)
      if yield then yield() end
    end
  end
end

-- Genera un par de llaves { n = hex, d = hex }. Con yield, se puede repartir en varios fotogramas.
function K.generate(yield)
  local p = randomPrime(256, yield)
  local q
  repeat q = randomPrime(256, yield) until cmp(p, q) ~= 0
  local n = mul(p, q)
  local phi = mul(sub(p, { 1 }), sub(q, { 1 }))
  -- d = (1 + k*phi) / E con k tal que k*phi = -1 (mod E)
  local pm = modSmall(phi, E)
  local inv -- inverso de pm modulo E (E es primo): pm^(E-2)
  do
    local r, b, e = 1, pm, E - 2
    while e > 0 do
      if e % 2 == 1 then r = (r * b) % E end
      b = (b * b) % E
      e = floor(e / 2)
    end
    inv = r
  end
  local k = (E - inv) % E
  local d, rem = divSmall(addSmall(mul({ k }, phi), 1), E)
  if rem ~= 0 then return nil end
  return { n = toHex(n), d = toHex(d) }
end

---------------------------------------------------------------------------
-- Firmar y comprobar
---------------------------------------------------------------------------
-- Rellena el resumen SHA-256 hasta casi el tamaño de la llave (estilo PKCS#1)
local function padded(text, nHex)
  local h = K.sha256(text)
  local fill = #nHex - 2 - #h - 4
  if fill < 8 then return nil end
  return fromHex("1" .. string.rep("f", fill) .. "00" .. h)
end

function K.sign(text, key)
  if not key or not key.n or not key.d then return nil end
  local n = fromHex(key.n)
  local m = padded(text, key.n)
  if not m then return nil end
  return toHex(modexp(m, fromHex(key.d), n))
end

local cache = {}
function K.verify(text, sig, nHex)
  if type(sig) ~= "string" or type(nHex) ~= "string" or #nHex < 120 or #nHex > 140
    or not nHex:match("^[0-9a-f]+$") or not sig:match("^[0-9a-f]+$") then return false end
  local ck = nHex .. sig .. text
  if cache[ck] ~= nil then return cache[ck] end
  local ok = false
  local n = fromHex(nHex)
  local s = fromHex(sig)
  local m = padded(text, nHex)
  if m and n[1] % 2 == 1 and cmp(s, n) < 0 then
    ok = cmp(modexp(s, { E }, n), m) == 0
  end
  cache[ck] = ok
  return ok
end

-- Huella corta de una llave pública (para el código de la comunidad)
function K.fingerprint(nHex, salt)
  return K.sha256(tostring(nHex) .. ":" .. tostring(salt))
end
K.randomHex = randomHex

---------------------------------------------------------------------------
-- Mi llave (se guarda en KodePvPDB; se genera una vez por cuenta)
---------------------------------------------------------------------------
local gen -- corrutina en marcha
function K.myKey() return ns.db and ns.db.key end

-- Asegura que exista la llave. Sin "now", la genera poco a poco; con "now", termina ya.
function K.ensure(now)
  if not ns.db then return nil end
  if ns.db.key and ns.db.key.n and ns.db.key.d then return ns.db.key end
  if not gen then
    gen = coroutine.create(function()
      local steps = 0
      local key
      repeat
        key = K.generate(function()
          steps = steps + 1
          if steps % 3 == 0 then coroutine.yield() end
        end)
      until key
      return key
    end)
  end
  local function step()
    if not gen then return end
    local ok, key = coroutine.resume(gen)
    if not ok then gen = nil; ns.dbg("LLAVE", "Error: " .. tostring(key)); return end
    if coroutine.status(gen) == "dead" then
      gen = nil
      if key and not ns.db.key then ns.db.key = key; ns.fire("KEY_READY") end
      return
    end
    if not now then C_Timer.After(0.05, step) end
  end
  if now then
    while gen do step() end
  else
    step()
  end
  return ns.db.key
end

ns.listen("READY", function() C_Timer.After(5, function() K.ensure() end) end)
end) -- ns.defer
