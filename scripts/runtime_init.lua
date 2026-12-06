vim.opt.rtp:prepend(vim.uv.cwd())
vim.opt.rtp:append(vim.env.OBSIDIAN_NVIM_PATH or "deps/obsidian.nvim")
