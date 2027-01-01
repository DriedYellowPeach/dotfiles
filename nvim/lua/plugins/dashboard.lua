return {
  {
    -- Our own plugin, in this config: start-page/
    dir = vim.fn.stdpath("config") .. "/start-page",
    name = "start-page",
    main = "start-page",
    lazy = false,
    dependencies = { { "nvimdev/dashboard-nvim", lazy = false, config = function() end } },
    opts = {
      size = { width = 64, height = 20 }, -- of the scene, in characters
      mode = "dynamic", -- "static": text art, "dynamic": moving 3D scene
      -- scene = "rocket", -- always start with this one; otherwise the one chosen last with s
    },
  },
}
