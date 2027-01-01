-- Start page with one piece of art above the menu (drawn by dashboard-nvim).
--
--   mode = "static"    text art: a random name on top, the car below
--   mode = "dynamic"   a moving 3D scene; see scene.lua. On the page, s shows the next
--                      scene and S the previous one. `scene` always starts with that one.
--
-- :StartPage static|dynamic switches and remembers the choice, :StartPage reset goes
-- back to the configured mode, and :StartPage alone opens the page. "dynamic" falls
-- back to "static" when the program is missing, fails, or the window is too small.
local M = {}

local MODES = { static = true, dynamic = true }

local options = { mode = "static", scene = nil, size = { width = 64, height = 20 } }
local chosen -- mode picked with :StartPage
local shown -- mode of the page as last prepared
local choice_file = vim.fn.stdpath("state") .. "/start-page-mode"

local function current_mode()
  local mode = chosen or options.mode
  if mode == "dynamic" and not require("start-page.scene").available() then
    return "static"
  end
  return mode
end

local function menu()
  local items = {
    { action = "lua LazyVim.pick()()", desc = " Find File", icon = " ", key = "f" },
    { action = "ene | startinsert", desc = " New File", icon = " ", key = "n" },
    { action = 'lua LazyVim.pick("oldfiles")()', desc = " Recent Files", icon = " ", key = "r" },
    { action = "lua LazyVim.pick.config_files()()", desc = " Config", icon = " ", key = "c" },
    { action = 'lua vim.api.nvim_input("<cmd>qa<cr>")', desc = " Quit", icon = " ", key = "q" },
  }
  if shown == "dynamic" then
    local action = 'lua require("start-page.scene").switch("n")'
    table.insert(items, #items, { action = action, desc = " Next Scene", icon = " ", key = "s" })
  end
  for _, item in ipairs(items) do
    item.desc = item.desc .. string.rep(" ", 43 - #item.desc)
    item.key_format = "%s"
  end
  return items
end

function M.stats()
  local stats = require("lazy").stats()
  local ms = math.floor(stats.startuptime * 100 + 0.5) / 100
  return "⚡ Neilvim loaded " .. stats.loaded .. "/" .. stats.count .. " plugins in " .. ms .. "ms"
end

-- Tell dashboard-nvim what to draw. It saves these functions to disk without their
-- local variables, so they may only use `require`.
local function prepare()
  shown = current_mode()
  local header, footer
  if shown == "dynamic" then
    header = require("start-page.scene").space()
    footer = function()
      return { "", require("start-page").stats() }
    end
  else
    local names = require("start-page.art").headers()
    header = vim.split(string.rep("\n", 3) .. names[math.random(#names)] .. "\n", "\n")
    footer = function()
      local lines = require("start-page.art").ascii_art()
      lines[#lines + 1] = require("start-page").stats()
      return lines
    end
  end
  require("dashboard").setup({
    theme = "doom",
    -- lualine takes care of the statusline; hiding it here breaks laststatus later.
    hide = { statusline = false },
    config = { header = header, center = menu(), footer = footer },
  })
end

local function page()
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "dashboard" then
      return win, buf
    end
  end
end

-- Draw the page again if it is open, or open it in the current window.
function M.open()
  local dashboard = require("dashboard")
  local _, buf = page()
  require("start-page.scene").stop()
  prepare()
  if not buf then
    dashboard:instance()
    return
  end
  -- Redraw in the same buffer: opening the page on top of itself makes
  -- dashboard-nvim think it was closed, and it drops its settings halfway.
  vim.api.nvim_clear_autocmds({ event = "VimResized", buffer = buf }) -- draws the old art
  vim.api.nvim_buf_clear_namespace(buf, -1, 0, -1)
  vim.bo[buf].modifiable = true
  dashboard:load_theme(dashboard.opts)
end

local function refresh()
  if page() and current_mode() ~= shown then
    M.open()
  end
end

local function command(args)
  local word = args.args
  if word == "reset" then
    chosen = nil
    vim.fn.delete(choice_file)
  elseif MODES[word] then
    chosen = word
    vim.fn.writefile({ word }, choice_file)
  elseif word ~= "" then
    vim.notify("StartPage: use static, dynamic or reset", vim.log.levels.ERROR)
    return
  end
  if word == "" or page() then
    M.open()
  end
  if word ~= "" and current_mode() ~= (chosen or options.mode) then
    vim.notify("StartPage: the 3D scene cannot be shown here, so you get the text art")
  end
end

function M.setup(opts)
  options = vim.tbl_extend("force", options, opts or {})
  if not MODES[options.mode] then
    vim.notify('start-page: mode must be "static" or "dynamic"', vim.log.levels.ERROR)
    options.mode = "static"
  end
  if vim.fn.filereadable(choice_file) == 1 then
    local saved = vim.fn.readfile(choice_file, "", 1)[1]
    chosen = MODES[saved] and saved or nil
  end
  require("start-page.scene").resize(options.size)
  math.randomseed(os.time())
  prepare()

  local group = vim.api.nvim_create_augroup("StartPage", { clear = true })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "DashboardLoaded",
    callback = function()
      local _, buf = page()
      if buf and shown == "dynamic" then
        local scene = require("start-page.scene")
        scene.start(buf, options.scene, vim.schedule_wrap(refresh))
        vim.keymap.set("n", "S", function()
          scene.switch("p")
        end, { buffer = buf, nowait = true, desc = "Start page: previous scene" })
      end
    end,
  })
  vim.api.nvim_create_autocmd("VimResized", { group = group, callback = vim.schedule_wrap(refresh) })
  -- Opened while the lazy.nvim window was in front: show the page once that closes.
  if vim.o.filetype == "lazy" then
    vim.api.nvim_create_autocmd("WinClosed", {
      pattern = tostring(vim.api.nvim_get_current_win()),
      once = true,
      callback = vim.schedule_wrap(function()
        vim.api.nvim_exec_autocmds("UIEnter", { group = "dashboard" })
      end),
    })
  end
  vim.api.nvim_create_user_command("StartPage", command, {
    nargs = "?",
    desc = "Open the start page, or choose its art",
    complete = function()
      return { "static", "dynamic", "reset" }
    end,
  })
end

return M
