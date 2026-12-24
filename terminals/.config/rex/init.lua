require("tuios").setup({ backend = { keys = false }, keys = { tuios_new_tab = "ctrl+shift+t" } }) -- added by tuios integration
rex.bind("ctrl+shift+d", "tuios_split", { direction = "right" })
rex.bind("ctrl+shift+e", "tuios_split", { direction = "down" })

-- Panel de equipos (fleet.lua), explorador de archivos y visor.
rex.plugin({ name = "local.fleet", module = "fleet" })

local function split(ctx, flavor, options)
  local reply, err = rex.call("session.new_split", {
    session_id = ctx.session_id,
    anchor_id = ctx.block_id,
    direction = "horizontal",
    side = "after",
    focus = true,
    layout = { block = { flavor = flavor, options = options } },
  })
  if not reply then error(err) end
end

rex.action({
  name = "abrir_archivos",
  title = "Abrir explorador de archivos",
  run = function(ctx)
    local options
    local ok, reply = pcall(function() return rex.block(ctx.block_id):process({}) end)
    local proc = ok and type(reply) == "table" and (reply.foreground or reply.child)
    if proc and proc.cwd and proc.cwd ~= "" then
      options = { working_dir = proc.cwd }
    end
    split(ctx, "com.superlogical.fs.browser", options)
  end,
})

rex.action({
  name = "abrir_equipos",
  title = "Abrir panel de equipos",
  run = function(ctx) split(ctx, "local.fleet.panel") end,
})

rex.action({
  name = "abrir_rexboard",
  title = "Abrir rexboard",
  run = function(ctx)
    local reply, err = rex.call("session.new_window", {
      session_id = ctx.session_id,
      window_label = "rexboard",
      layout = { block = { flavor = "com.superlogical.terminal.shell",
        options = { command = { "/opt/homebrew/bin/rexboard", "board" } } } },
    })
    if not reply then error(err) end
    -- La ventana nueva queda activa en el servidor, pero la app no cambia de
    -- pestaña sola: hay que pedírselo a quien pulsó la tecla.
    if ctx.client_id and reply.window_id then
      local ok, fail = rex.call("client.perform", {
        client_id = ctx.client_id,
        action = "session.select",
        args = { session_id = ctx.session_id, window_id = reply.window_id },
        origin = "api",
        timeout_ms = 3000,
      })
      if not ok then rex.log("abrir_rexboard: no pude cambiar de pestaña: " .. tostring(fail)) end
    end
  end,
})

-- Saltar a un agente de cualquier equipo, también por SSH (rexboard solo salta
-- a remotos con identidad Tailscale).
local function call(api, method, args)
  local reply, err = api(method, args)
  if not reply then error(method .. ": " .. tostring(type(err) == "table" and err.message or err)) end
  return reply
end

local function app_label(client_id)
  for _, c in ipairs(call(rex.call, "client.list").clients) do
    if c.client_id == client_id and c.info then return c.info.label end
  end
end

local function jump(ctx, agent)
  local api, apps = rex.call, { ctx.client_id }
  if agent.host ~= "local" then
    api = rex.server(agent.host).call
    -- En el remoto la app es otro cliente: se reconoce por la etiqueta de la Mac.
    local label, matches = app_label(ctx.client_id), {}
    for _, c in ipairs(call(api, "client.list").clients) do
      if c.info and c.info.kind == "app" and c.info.platform == "macos" and c.info.label == label then
        matches[#matches + 1] = c.client_id
      end
    end
    if #matches == 0 then error("tu app no está conectada a " .. agent.host) end
    apps = matches
    call(api, "session.attach", { session_id = agent.session_id })
  end
  call(api, "session.focus_block", { session_id = agent.session_id, block_id = agent.block_id })
  -- La app de Mac puede figurar con varias conexiones y solo una tiene la
  -- ventana: las demás responden not_supported.
  local last
  for _, app in ipairs(apps) do
    local ok, err = api("client.perform", {
      client_id = app,
      action = "session.select",
      args = { session_id = agent.session_id, window_id = agent.window_id },
      origin = "api",
      timeout_ms = 8000,
    })
    if ok then return end
    last = tostring(type(err) == "table" and (err.message or err.code) or err)
    if not (last:find("not_supported", 1, true) or (type(err) == "table" and err.code == "not_supported")) then break end
  end
  error("la app no cambió de sesión: " .. tostring(last))
end

local ORDER = { needs_you = 1, working = 2 }

rex.action({
  name = "saltar_agente",
  title = "Saltar a un agente",
  run = function(ctx)
    local r, err = rex.exec({ "/opt/homebrew/bin/rexboard", "ls", "--json" },
      { env = { PATH = rex.exec.login_path() }, timeout = 10 })
    if not (r and r.ok) then error("rexboard ls falló: " .. tostring(err or r.stderr)) end
    local agents = rex.json.decode(r.stdout)
    table.sort(agents, function(a, b)
      local x, y = ORDER[a.group] or 3, ORDER[b.group] or 3
      if x ~= y then return x < y end
      return a.key < b.key
    end)
    local items, by_key = {}, {}
    for _, a in ipairs(agents) do
      by_key[a.key] = a
      items[#items + 1] = {
        id = a.key,
        title = a.title or a.pane or a.key,
        subtitle = table.concat({ a.host, a.session, a.tab }, " · "),
        detail = (a.group == "needs_you" and "te espera · " or "") .. a.state,
      }
    end
    local key = rex.ui.pick({ title = "Saltar a un agente", items = items })
    if key and by_key[key] then jump(ctx, by_key[key]) end
  end,
})

rex.bind("ctrl+shift+j", "saltar_agente")
rex.bind("ctrl+shift+b", "abrir_rexboard")
rex.bind("ctrl+shift+f", "abrir_archivos")
rex.bind("ctrl+shift+m", "abrir_equipos")
