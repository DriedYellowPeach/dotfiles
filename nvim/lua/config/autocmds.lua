
-- snacks.image: `:bdelete` keeps the old inline renderer's autocmds, so reopening the same file
-- starts a second renderer and every formula is drawn twice. Drop the old one with the buffer.
vim.api.nvim_create_autocmd("BufDelete", {
  group = vim.api.nvim_create_augroup("snacks_image_no_duplicates", { clear = true }),
  callback = function(ev)
    pcall(vim.api.nvim_del_augroup_by_name, "snacks.image.inline." .. ev.buf)
  end,
})
