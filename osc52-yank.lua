-- ghostty-yank.lua
-- Neovim plugin for Ghostty: OSC52 yank + file reference copy
-- No tmux, no system clipboard integration needed.
--
-- Keybindings (visual mode):
--   <leader>y   → Yank selected text to clipboard via OSC52
--   <leader>ry  → Copy @relative/path:L{start}-L{end} reference to clipboard via OSC52, for claude code!!
--
-- Installation: copy this file to ~/.config/nvim/plugin/ghostty-yank.lua
--               or source it from your init.lua: require("ghostty-yank")

local M = {}

--- Encode string to base64 (pure Lua, no external dependency)
---@param data string
---@return string
local function base64_encode(data)
	local b = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	return (data:gsub(".", function(x)
		local r, byte = "", x:byte()
		for i = 8, 1, -1 do
			r = r .. (byte % 2 ^ i - byte % 2 ^ (i - 1) > 0 and "1" or "0")
		end
		return r
	end) .. "0000"):gsub("%d%d%d?%d?%d?%d?", function(x)
		if #x < 6 then
			return ""
		end
		local c = 0
		for i = 1, 6 do
			c = c + (x:sub(i, i) == "1" and 2 ^ (6 - i) or 0)
		end
		return b:sub(c + 1, c + 1)
	end) .. ({ "", "==", "=" })[#data % 3 + 1]
end

--- Write string to clipboard via OSC52 escape sequence
--- Works in Ghostty, kitty, alacritty, wezterm, etc.
---@param text string
local function osc52_copy(text)
	local encoded = base64_encode(text)
	local osc = string.format("\027]52;c;%s\a", encoded)

	-- Write to the terminal directly via Neovim's stderr (tty)
	local success = pcall(function()
		vim.fn.chansend(vim.v.stderr, osc)
	end)

	if not success then
		-- Fallback: write to /dev/tty
		local tty = io.open("/dev/tty", "w")
		if tty then
			tty:write(osc)
			tty:close()
		else
			vim.notify("[ghostty-yank] Failed to write OSC52 to terminal", vim.log.levels.ERROR)
			return
		end
	end

	vim.notify("[ghostty-yank] Copied to clipboard", vim.log.levels.INFO)
end

--- Get the project root (first .git ancestor, or CWD)
---@return string
local function get_project_root()
	-- Try Neovim 0.10+ root detection
	local root_markers = { ".git", ".gitignore", "Makefile", "Cargo.toml", "go.mod", "package.json", "pyproject.toml" }

	local buf_path = vim.api.nvim_buf_get_name(0)
	if buf_path == "" then
		return vim.fn.getcwd()
	end

	-- Walk up to find .git
	local dir = vim.fn.fnamemodify(buf_path, ":p:h")
	while dir ~= "/" do
		for _, marker in ipairs(root_markers) do
			if vim.fn.isdirectory(dir .. "/" .. marker) == 1 or vim.fn.filereadable(dir .. "/" .. marker) == 1 then
				return dir
			end
		end
		dir = vim.fn.fnamemodify(dir, ":h")
	end

	return vim.fn.getcwd()
end

--- Get relative file path from project root
---@return string
local function get_relative_path()
	local abs_path = vim.api.nvim_buf_get_name(0)
	if abs_path == "" then
		return "[no file]"
	end

	local root = get_project_root()
	-- Remove root prefix to get relative path
	if abs_path:sub(1, #root) == root then
		local rel = abs_path:sub(#root + 2) -- +2 to skip trailing /
		return rel
	end

	return vim.fn.fnamemodify(abs_path, ":~:.")
end

--- Get visual selection line range
---@return integer, integer
local function get_visual_line_range()
	local start_line = vim.fn.line("'<")
	local end_line = vim.fn.line("'>")
	return start_line, end_line
end

--- Get visually selected text
---@return string
local function get_visual_selection()
	-- Use register z to avoid polluting default register
	local old_reg = vim.fn.getreg("z")
	local old_regtype = vim.fn.getregtype("z")

	-- gv reselects the last visual selection before yanking
	vim.cmd('noautocmd normal! gv"zy')

	local text = vim.fn.getreg("z")
	vim.fn.setreg("z", old_reg, old_regtype)

	return text
end

--- <leader>y — Yank visual selection to clipboard via OSC52
function M.yank_to_clipboard()
	local text = get_visual_selection()
	if text == "" then
		vim.notify("[ghostty-yank] Nothing selected", vim.log.levels.WARN)
		return
	end
	osc52_copy(text)
end

--- <leader>ry — Copy file reference @path:L{start}-L{end} to clipboard via OSC52
function M.yank_reference()
	local start_line, end_line = get_visual_line_range()
	local rel_path = get_relative_path()

	local ref
	if start_line == end_line then
		ref = string.format("@%s:L%d", rel_path, start_line)
	else
		ref = string.format("@%s:L%d-L%d", rel_path, start_line, end_line)
	end

	osc52_copy(ref)
	vim.notify("[ghostty-yank] " .. ref, vim.log.levels.INFO)
end

-- Register keybindings
vim.keymap.set("v", "<leader>y", ":<C-u>lua require('ghostty-yank').yank_to_clipboard()<CR>", {
	noremap = true,
	silent = true,
	desc = "Yank selection to clipboard (OSC52)",
})

vim.keymap.set("v", "<leader>ry", ":<C-u>lua require('ghostty-yank').yank_reference()<CR>", {
	noremap = true,
	silent = true,
	desc = "Copy @file:line reference to clipboard (OSC52)",
})

return M
