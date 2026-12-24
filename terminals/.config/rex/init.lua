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

rex.bind("ctrl+shift+b", "abrir_rexboard")
rex.bind("ctrl+shift+f", "abrir_archivos")
rex.bind("ctrl+shift+m", "abrir_equipos")
