-- Panel de equipos: versión de Rex, sesiones y agentes por equipo. Actualizar y
-- reiniciar abren una terminal (fleet-action.sh) que pide confirmación.
-- Usa la API de bloques Lua, experimental y sin documentar (Rex 1.1.0-preview.4).

local CHANNEL = "preview"
local EVERY = 300 -- segundos entre consultas

-- Se ejecuta en cada equipo, local o por ssh.
local PROBE = [[
R=$(command -v rex || echo "$HOME/.local/bin/rex")
[ -x "$R" ] || R="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
"$R" server status --json
echo ===
"$R" version --json
echo ===
ps -u "$(id -un)" -o comm=,args=
]]

local FIND = [[
R=$(command -v rex) || R="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
exec "$R" hosts list --json
]]

local function hosts()
  local list = { { label = "mac", target = "-", argv = { "sh", "-s" } } }
  local r = rex.exec({ "sh", "-c", FIND }, { timeout = 8 })
  if not (r and r.ok) then return list, "no pude leer rex hosts list" end
  for _, item in ipairs(rex.json.decode(r.stdout).hosts or {}) do
    local h = item.host
    for _, endpoint in ipairs(h.endpoints or {}) do
      local target = endpoint:match("^ssh://(.+)$")
      if target then
        list[#list + 1] = { label = h.label, target = target, argv = {
          "ssh", "-o", "BatchMode=yes", "-o", "ConnectTimeout=6", target, "sh", "-s" } }
        break
      end
    end
  end
  return list
end

local function parse(label, r)
  local row = { label = label }
  if not (r and r.ok) then
    row.error = "sin acceso"
    return row
  end
  local json, version, procs = r.stdout:match("^(.-)\n===\n(.-)\n===\n(.*)$")
  local ok, status = pcall(rex.json.decode, json or "")
  if not ok or type(status) ~= "table" then
    row.error = "rex no responde"
    return row
  end
  row.version, row.sessions = status.rex_version, status.session_count
  local vok, installed = pcall(rex.json.decode, version or "")
  row.installed = vok and type(installed) == "table" and installed.rex_version or nil
  local claude, codex = 0, 0
  for line in (procs or ""):gmatch("[^\n]+") do
    local comm = line:match("^%s*(%S+)") or ""
    comm = comm:match("([^/]+)$") or comm
    if comm == "claude" then claude = claude + 1 end
    if comm == "codex" and not line:find("app-server", 1, true) then codex = codex + 1 end
  end
  row.claude, row.codex = claude, codex
  return row
end

local function latest()
  local r = rex.exec({ "curl", "-fsSL", "--max-time", "8",
    "https://blob.superlogical.com/api/releases/rex/" .. CHANNEL }, { timeout = 10 })
  if not (r and r.ok) then return nil end
  local ok, data = pcall(rex.json.decode, r.stdout)
  return ok and data.version or nil
end

local function refresh(self)
  if self.cache.busy then return end
  self.cache.busy = true
  self.state.busy = true
  local ok, err = pcall(function()
    local list, warning = hosts()
    local running = {}
    for i, h in ipairs(list) do
      local p = rex.exec.start(h.argv, { stdin = true, timeout = 15 })
      if p then
        p:write(PROBE)
        p:close_stdin()
      end
      running[i] = p
    end
    local newest = latest()
    local rows = {}
    for i, h in ipairs(list) do
      rows[i] = parse(h.label, running[i] and running[i]:wait(20))
      rows[i].target = h.target
    end
    self.state.rows, self.state.latest, self.state.warning = rows, newest, warning
    self.state.checked = os.date("%H:%M")
  end)
  self.cache.busy = false
  self.state.busy = false
  if not ok then
    self.state.warning = "falló la consulta; ver rex server logs"
    rex.log(tostring(err))
  end
end

-- Qué le falta a un equipo: "update", "restart", "ok" o nil si no se sabe.
local function pending(row, newest)
  if row.error then return nil end
  if newest and row.installed and row.installed ~= newest then return "update" end
  if row.installed and row.version ~= row.installed then return "restart" end
  if not newest then return nil end
  return "ok"
end

local function move(self, step)
  local n = #(self.state.rows or {})
  if n > 0 then self.state.sel = ((self.state.sel or 1) - 1 + step) % n + 1 end
end

local function open_action(self, action, rows)
  if #rows == 0 then
    self.state.note = "no hay equipos para eso"
    return
  end
  local command = { "/bin/sh", rex.fs.script_dir() .. "/fleet-action.sh", action }
  for _, row in ipairs(rows) do command[#command + 1] = row.label .. "=" .. row.target end
  local reply, err = rex.call("session.new_split", {
    session_id = rex.block(self.id).session_id,
    anchor_id = self.id,
    direction = "vertical",
    side = "after",
    focus = true,
    layout = { block = { flavor = "com.superlogical.terminal.shell",
      options = { shell = "none", command = command } } },
  })
  if not reply then rex.log("no pude abrir la terminal: " .. tostring(err)) end
  self.state.note = not reply and "no pude abrir la terminal; ver rex server logs" or nil
end

local function selected(self)
  local row = (self.state.rows or {})[self.state.sel or 1]
  if row and not row.error then return { row } end
  return {}
end

local function outdated(self)
  local rows = {}
  for _, row in ipairs(self.state.rows or {}) do
    local what = pending(row, self.state.latest)
    if what == "update" then rows[#rows + 1] = row end
  end
  return rows
end

local function start(self)
  if self.cache.started then return end
  self.cache.started = true
  self.state.busy = false
  self:after(0.1, function() refresh(self) end)
  self:every(EVERY, function() refresh(self) end)
end

local bold = rex.tui.style({ bold = true })
local dim = rex.tui.style({ dim = true })
local green = rex.tui.style({ fg = "green" })
local yellow = rex.tui.style({ fg = "yellow" })
local red = rex.tui.style({ fg = "red" })

local pad = rex.text.pad

rex.block_type({
  name = "local.fleet.panel",
  title = "Equipos",
  create = start,
  draw = function(self, frame)
    start(self) -- tras reiniciar el servidor no vuelve a llamarse create
    local s = self.state
    local head = "Equipos Rex"
    if s.latest then head = head .. "  ·  última " .. CHANNEL .. ": " .. s.latest end
    frame:print(2, 1, bold(head))
    frame:print(2, 3, dim("  " .. pad("EQUIPO", 15) .. pad("EN SERVICIO", 17) ..
      pad("INSTALADA", 17) .. pad("SES", 4) .. pad("CLAUDE", 7) .. pad("CODEX", 6) .. "ESTADO"))
    local y = 4
    local sel = s.sel or 1
    for i, row in ipairs(s.rows or {}) do
      local mark = i == sel and "› " or "  "
      local name = pad(row.label, 15)
      if i == sel then name = bold(name) end
      if row.error then
        frame:print(2, y, mark, name, red(row.error))
      else
        local what = pending(row, s.latest)
        local state = dim("?")
        if what == "ok" then state = green("al día")
        elseif what == "update" then state = yellow("actualizar")
        elseif what == "restart" then state = yellow("reiniciar") end
        frame:print(2, y, mark, name, pad(row.version or "?", 17) .. pad(row.installed or "?", 17) ..
          pad(tostring(row.sessions or "?"), 4) .. pad(tostring(row.claude), 7) ..
          pad(tostring(row.codex), 6), state)
      end
      y = y + 1
    end
    if s.warning then frame:print(2, y + 1, red(s.warning)) y = y + 2 end
    if s.note then frame:print(2, y + 1, yellow(s.note)) y = y + 2 end
    local foot = s.busy and "consultando…" or (s.checked and ("consultado " .. s.checked) or "")
    frame:print(2, y + 1, dim(foot))
    frame:print(2, y + 2, dim("↑↓/jk elegir · u actualizar · a actualizar todos · s reiniciar"))
    frame:print(2, y + 3, dim("r volver a consultar · q cerrar"))
  end,
  methods = {
    refresh = { title = "Volver a consultar", keys = "r", run = refresh },
    previous = { title = "Equipo anterior", keys = { "up", "k" }, run = function(self) move(self, -1) end },
    next = { title = "Equipo siguiente", keys = { "down", "j" }, run = function(self) move(self, 1) end },
    update = { title = "Actualizar equipo elegido", keys = "u", run = function(self)
      local rows = selected(self)
      if rows[1] and pending(rows[1], self.state.latest) ~= "update" then
        self.state.note = rows[1].label .. " no necesita actualizar"
        return
      end
      open_action(self, "update", rows)
    end },
    update_all = { title = "Actualizar todos los desactualizados", keys = "a",
      run = function(self) open_action(self, "update", outdated(self)) end },
    restart = { title = "Reiniciar servidor del equipo elegido", keys = "s",
      run = function(self) open_action(self, "restart", selected(self)) end },
    quit = { title = "Cerrar panel", keys = "q", run = function(self) self:close() end },
  },
})
