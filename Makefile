.PHONY: lint style types test docs
NVIM ?= nvim
VIMRUNTIME ?= $(shell $(NVIM) --clean --headless +'lua io.write(vim.env.VIMRUNTIME)' +q 2>/dev/null)
lint:
	selene --config selene/config.toml lua/ tests/
	typos lua
style:
	stylua --check .
types:
	VIMRUNTIME=$(VIMRUNTIME) emmylua_check ./lua/ --config .emmyrc.json --warnings-as-errors
test:
	nvim --headless --clean --noplugin -u ./scripts/minimal_init.lua -c 'lua MiniTest.run()'

docs:
	python3 scripts/render_docs.py
