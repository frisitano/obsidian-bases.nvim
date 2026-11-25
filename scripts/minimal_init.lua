package.path = "deps/penlight/lua/?.lua;deps/penlight/lua/?/init.lua;" .. package.path
vim.opt.rtp:prepend(vim.uv.cwd())
vim.opt.rtp:append(vim.env.OBSIDIAN_NVIM_PATH or "deps/obsidian.nvim")
vim.opt.rtp:append "deps/mini.test"
require("mini.test").setup()
