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

rex.bind("ctrl+shift+f", "abrir_archivos")
rex.bind("ctrl+shift+m", "abrir_equipos")
