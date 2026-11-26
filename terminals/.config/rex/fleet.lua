-- Panel de equipos: versión de Rex, sesiones y agentes por equipo. Solo lee.
-- Usa la API de bloques Lua, experimental y sin documentar (Rex 1.1.0-preview.4).

local CHANNEL = "preview"
local EVERY = 300 -- segundos entre consultas

-- Se ejecuta en cada equipo, local o por ssh.
local PROBE = [[
R=$(command -v rex || echo "$HOME/.local/bin/rex")
[ -x "$R" ] || R="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
"$R" server status --json
echo ===
ps -u "$(id -un)" -o comm=,args=
]]

local FIND = [[
R=$(command -v rex) || R="$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS/rex"
exec "$R" hosts list --json
]]

local function hosts()
  local list = { { label = "mac", argv = { "sh", "-s" } } }
  local r = rex.exec({ "sh", "-c", FIND }, { timeout = 8 })
  if not (r and r.ok) then return list, "no pude leer rex hosts list" end
  for _, item in ipairs(rex.json.decode(r.stdout).hosts or {}) do
    local h = item.host
    for _, endpoint in ipairs(h.endpoints or {}) do
      local target = endpoint:match("^ssh://(.+)$")
      if target then
        list[#list + 1] = { label = h.label, argv = {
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
  local json, procs = r.stdout:match("^(.-)\n===\n(.*)$")
  local ok, status = pcall(rex.json.decode, json or "")
  if not ok or type(status) ~= "table" then
    row.error = "rex no responde"
    return row
  end
  row.version, row.sessions = status.rex_version, status.session_count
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
    frame:print(2, 3, dim(pad("EQUIPO", 16) .. pad("VERSIÓN", 20) .. pad("SES", 5) ..
      pad("CLAUDE", 8) .. pad("CODEX", 7) .. "ESTADO"))
    local y = 4
    for _, row in ipairs(s.rows or {}) do
      if row.error then
        frame:print(2, y, pad(row.label, 16), red(row.error))
      else
        local state = green("al día")
        if not s.latest then
          state = dim("?")
        elseif row.version ~= s.latest then
          state = yellow("actualizar")
        end
        frame:print(2, y, pad(row.label, 16) .. pad(row.version or "?", 20) ..
          pad(tostring(row.sessions or "?"), 5) .. pad(tostring(row.claude), 8) ..
          pad(tostring(row.codex), 7), state)
      end
      y = y + 1
    end
    if s.warning then frame:print(2, y + 1, red(s.warning)) y = y + 2 end
    local foot = s.busy and "consultando…" or (s.checked and ("consultado " .. s.checked) or "")
    frame:print(2, y + 1, dim(foot .. "   r: volver a consultar"))
  end,
  methods = {
    refresh = { title = "Volver a consultar", keys = "r", run = refresh },
  },
})
