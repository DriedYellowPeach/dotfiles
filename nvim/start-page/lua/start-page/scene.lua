-- A moving 3D scene above the menu, drawn by ~/source/ascii-dashboard (Bevy) in a
-- terminal window over empty lines of the page. dashboard-nvim has its own `preview`
-- for this, but it never stops the program and starts another one on every resize.
local M = {}

local PROGRAM = "ascii-dashboard"
local WIDTH, HEIGHT = 64, 20 -- in characters; M.resize changes them
-- Room that the menu and the last lines need below the scene, and the menu's width.
local MENU_LINES, MENU_COLUMNS = 18, 64

local state = {}
local failed = false

---@return boolean
function M.available()
  return not failed
    and vim.fn.executable(PROGRAM) == 1
    and vim.o.lines >= HEIGHT + MENU_LINES
    and vim.o.columns >= math.max(WIDTH, MENU_COLUMNS) + 4
end

---@param size { width: integer, height: integer }
function M.resize(size)
  WIDTH, HEIGHT = size.width, size.height
end

-- Empty lines for the scene to cover.
---@return string[]
function M.space()
  local lines = {}
  for i = 1, HEIGHT + 1 do
    lines[i] = ""
  end
  return lines
end

local function signal(name)
  if state.pid then
    pcall(vim.uv.kill, state.pid, name)
  end
end

function M.stop()
  local old = state
  signal("sigcont") -- a paused program cannot quit
  state = {}
  if old.group then
    pcall(vim.api.nvim_del_augroup_by_id, old.group)
  end
  if old.job then
    vim.fn.jobstop(old.job)
  end
  if old.win and vim.api.nvim_win_is_valid(old.win) then
    vim.api.nvim_win_close(old.win, true)
  end
  if old.buf and vim.api.nvim_buf_is_valid(old.buf) then
    vim.api.nvim_buf_delete(old.buf, { force = true })
  end
end

-- Go to another scene; the program remembers it for the next start.
---@param key "n"|"p" next or previous
function M.switch(key)
  if state.job then
    vim.fn.chansend(state.job, key)
  end
end

-- The scene ends just above the first menu entry, wherever the page puts that.
local function place(page_win, page_buf)
  for i, line in ipairs(vim.api.nvim_buf_get_lines(page_buf, 0, -1, false)) do
    if line:find("Find File", 1, true) then
      local row = i - 1 - HEIGHT - 1
      local col = math.floor((vim.api.nvim_win_get_width(page_win) - WIDTH) / 2)
      if row >= 0 and col >= 0 and i <= vim.api.nvim_win_get_height(page_win) then
        return { relative = "win", win = page_win, row = row, col = col, width = WIDTH, height = HEIGHT }
      end
    end
  end
end

---@param page_buf integer
---@param scene? string without it, the program shows the scene chosen last
---@param on_fail function called when the program stops by itself
function M.start(page_buf, scene, on_fail)
  local page_win = vim.fn.bufwinid(page_buf)
  if page_win == -1 or not M.available() then
    return
  end
  local where = place(page_win, page_buf)
  if state.page == page_buf and state.win and vim.api.nvim_win_is_valid(state.win) then
    if where then
      vim.api.nvim_win_set_config(state.win, where) -- the page was drawn again, such as after a resize
    else
      M.stop()
    end
    return
  end
  M.stop()
  if not where then
    return
  end

  local buf = vim.api.nvim_create_buf(false, true)
  local win = vim.api.nvim_open_win(
    buf,
    false,
    vim.tbl_extend("force", where, { style = "minimal", focusable = false, zindex = 10, noautocmd = true })
  )
  vim.wo[win].winhighlight = "NormalFloat:Normal"
  state = { page = page_buf, buf = buf, win = win }
  state.job = vim.api.nvim_buf_call(buf, function()
    return vim.fn.jobstart({ PROGRAM, scene }, { -- scene may be nil
      term = true,
      on_exit = function()
        if state.buf == buf then
          failed = true
          M.stop()
          on_fail()
        end
      end,
    })
  end)
  state.pid = vim.fn.jobpid(state.job)
  -- Neovim has the first picture early, but while it loads plugins it would only draw
  -- it with the next redraw, some 80 ms later.
  vim.api.nvim_buf_attach(buf, false, {
    on_lines = function()
      vim.schedule(function()
        vim.cmd("redraw")
      end)
      return true -- once is enough
    end,
  })

  state.group = vim.api.nvim_create_augroup("DashboardScene", { clear = true })
  vim.api.nvim_create_autocmd({ "BufWinLeave", "BufHidden", "BufWipeout" }, {
    group = state.group,
    buffer = page_buf,
    callback = vim.schedule_wrap(function()
      if state.page == page_buf and vim.fn.bufwinid(page_buf) == -1 then
        M.stop()
      end
    end),
  })
  -- Another window, such as Claude or the file finder, covers it: pause.
  vim.api.nvim_create_autocmd("WinEnter", {
    group = state.group,
    callback = function()
      signal(vim.api.nvim_get_current_win() == page_win and "sigcont" or "sigstop")
    end,
  })
  vim.api.nvim_create_autocmd("VimLeavePre", { group = state.group, callback = M.stop })
end

return M
