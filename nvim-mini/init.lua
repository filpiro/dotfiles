-- Default nvim: read, check diffs, write markdown. LazyVim is in ../nvim (`lv`).

vim.g.mapleader = " "

-- Options --------------------------------------------------------------------
local o = vim.opt
o.number = true
o.relativenumber = true
o.cursorline = true
o.signcolumn = "yes"
o.termguicolors = true
o.ignorecase = true
o.smartcase = true
o.expandtab = true
o.shiftwidth = 2
o.tabstop = 2
o.linebreak = true
o.breakindent = true
o.scrolloff = 4
o.splitright = true
o.laststatus = 3 -- one bar for all windows
o.cmdheight = 0 -- command line shares the row with the bar
o.showmode = false
o.undofile = true -- undo survives closing the file
o.clipboard = "unnamedplus"
o.diffopt:append("algorithm:histogram")

-- Flash the copied text.
vim.api.nvim_create_autocmd("TextYankPost", {
  callback = function() vim.hl.on_yank({ timeout = 250 }) end,
})

-- Claude and Codex edit files while they are open here: poll, because an
-- unfocused pane gets no event. Unsaved changes trigger nvim's own warning.
vim.uv.new_timer():start(2000, 2000, vim.schedule_wrap(function()
  if vim.fn.mode() ~= "c" and vim.fn.getcmdwintype() == "" then
    vim.cmd("silent! checktime")
  end
end))

-- Markdown -------------------------------------------------------------------
-- Enter in a list starts the next item; on an empty item it ends the list.
local function list_enter()
  local line = vim.api.nvim_get_current_line()
  local indent, marker, rest = line:match("^(%s*)([-*+]) +(.*)$")
  if not marker then
    indent, marker, rest = line:match("^(%s*)(%d+[.)]) +(.*)$")
  end
  if not marker then return "<CR>" end

  local box = rest:match("^%[[ xX]%]")
  local text = box and rest:sub(4) or rest
  if not text:find("%S") then return '<Esc>0"_C' end
  if vim.fn.col(".") <= #line - #text then return "<CR>" end

  local number = tonumber(marker:match("^%d+"))
  local next_marker = number and (number + 1) .. marker:sub(-1) or marker
  return "<CR>" .. next_marker .. " " .. (box and "[ ] " or "") -- autoindent adds the indent
end

local function toggle_checkbox()
  local line = vim.api.nvim_get_current_line()
  local before, mark, after = line:match("^(%s*[-*+] +%[)([ xX])(%].*)$")
  if not mark then
    before, mark, after = line:match("^(%s*%d+[.)] +%[)([ xX])(%].*)$")
  end
  if mark then
    vim.api.nvim_set_current_line(before .. (mark == " " and "x" or " ") .. after)
  end
end

vim.api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  callback = function(ev)
    vim.treesitter.start(ev.buf)
    vim.keymap.set("i", "<CR>", list_enter, { buffer = ev.buf, expr = true })
    vim.keymap.set("n", "<leader>x", toggle_checkbox, { buffer = ev.buf, desc = "Checkbox on/off" })
  end,
})

-- Status bar: mode, branch, file | macro being recorded, position -------------
local modes = {
  n = { "NORMAL", "blue" },
  i = { "INSERT", "green" },
  v = { "VISUAL", "mauve" },
  V = { "V-LINE", "mauve" },
  ["\22"] = { "V-BLOCK", "mauve" },
  s = { "SELECT", "mauve" },
  S = { "S-LINE", "mauve" },
  ["\19"] = { "S-BLOCK", "mauve" },
  R = { "REPLACE", "red" },
  c = { "COMMAND", "peach" },
  t = { "TERMINAL", "green" },
}

function _G.statusline()
  local mode = modes[vim.fn.mode()] or modes.n
  local branch = ((vim.b.gitsigns_status_dict or {}).head or ""):gsub("%%", "%%%%")
  local macro = vim.fn.reg_recording()
  return table.concat({
    "%#Bar_" .. mode[2] .. "# " .. mode[1] .. " ",
    branch ~= "" and "%#BarBranch#  " .. branch .. " " or "",
    "%#BarFile# %<%t %m%r%=",
    macro ~= "" and "%#BarMacro#recording @" .. macro .. " " or "",
    "%#BarBranch# %l:%c ",
  })
end
o.statusline = "%!v:lua.statusline()"

-- Scheduled: on leave the register still counts as recording.
local redraw_bar = vim.schedule_wrap(function() vim.cmd.redrawstatus() end)
vim.api.nvim_create_autocmd({ "RecordingEnter", "RecordingLeave" }, { callback = redraw_bar })
vim.api.nvim_create_autocmd("User", { pattern = "GitSignsUpdate", callback = redraw_bar })

local function bar_colors()
  local c = require("catppuccin.palettes").get_palette("mocha")
  for _, mode in pairs(modes) do
    vim.api.nvim_set_hl(0, "Bar_" .. mode[2], { fg = c[mode[2]], bg = c.base })
  end
  vim.api.nvim_set_hl(0, "BarBranch", { fg = c.overlay1, bg = c.base })
  vim.api.nvim_set_hl(0, "BarFile", { fg = c.subtext0, bg = c.base })
  vim.api.nvim_set_hl(0, "BarMacro", { fg = c.peach, bg = c.base })
end

-- Keys -----------------------------------------------------------------------
local map = vim.keymap.set
map({ "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", { expr = true })
map({ "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", { expr = true })
map("n", "<Esc>", "<cmd>nohlsearch<cr>")

-- Side by side with the last commit; same key closes it.
local function toggle_diff()
  local old = vim.tbl_filter(function(win)
    return vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(win)):find("^gitsigns://")
  end, vim.api.nvim_tabpage_list_wins(0))
  if #old > 0 then
    vim.cmd("diffoff!") -- first: nvim 0.11 segfaults if the window closes while diffing
    for _, win in ipairs(old) do
      vim.api.nvim_win_close(win, true)
    end
  elseif (vim.b.gitsigns_status_dict or {}).added then
    require("gitsigns").diffthis()
  else
    vim.notify("No diff: file is new or not in a git repo")
  end
end

local function hunk(direction)
  return function() require("gitsigns").nav_hunk(direction) end
end

-- fzf file search. Enter opens, Ctrl-v opens beside.
local function find(prompt, dir, source)
  local spec = {
    source = source,
    dir = dir,
    options = { "--prompt", prompt .. "> " },
  }
  -- As Vimscript: the callback fzf#wrap adds does not survive a trip through Lua.
  vim.cmd.call("fzf#run(fzf#wrap(" .. vim.fn.string(spec) .. "))")
end

local all_files = "fd --type f --hidden --strip-cwd-prefix --exclude .git"
local changed_files = "git diff --name-only --diff-filter=d HEAD; git ls-files --others --exclude-standard"

local function project() return vim.fs.root(0, ".git") end

local function find_changed()
  if project() then
    find("Changed", project(), changed_files)
  else
    vim.notify("Not in a git repo")
  end
end

local function find_text()
  local dir = project() or vim.fn.getcwd()
  vim.fn["fzf#run"]({
    source = "rg --line-number --no-heading --color=always --hidden --glob '!.git' --max-columns 500 ''",
    dir = dir,
    window = { width = 0.9, height = 0.6 },
    options = { "--prompt", "Text> ", "--ansi", "--exact", "--no-multi", "--delimiter", ":", "--nth", "3..", "--expect", "ctrl-v" },
    ["sink*"] = function(lines)
      local file, line = (lines[2] or ""):match("^(.-):(%d+):")
      if file then
        local open = lines[1] == "ctrl-v" and "vsplit" or "edit"
        vim.cmd(open .. " +" .. line .. " " .. vim.fn.fnameescape(dir .. "/" .. file))
      end
    end,
  })
end

local function file_dir()
  local dir = vim.fn.expand("%:p:h")
  return vim.fn.isdirectory(dir) == 1 and dir or vim.fn.getcwd()
end

map("n", "<leader>f", function() find("Project", project() or vim.fn.getcwd(), all_files) end, { desc = "Find in project" })
map("n", "<leader>F", function() find("Folder", file_dir(), all_files) end, { desc = "Find in this file's folder" })
map("n", "<leader>/", find_text, { desc = "Find text in project" })
map("n", "<leader>g", find_changed, { desc = "Find changed files (git)" })
map("n", "<leader>d", toggle_diff, { desc = "Diff on/off" })
map("n", "<leader>p", function() require("gitsigns").preview_hunk() end, { desc = "Preview change" })
map("n", "]h", hunk("next"), { desc = "Next change" })
map("n", "[h", hunk("prev"), { desc = "Previous change" })
map("n", "<leader>m", "<cmd>RenderMarkdown toggle<cr>", { desc = "Markdown pretty/raw" })
map("n", "<leader>w", "<cmd>write<cr>", { desc = "Save" })
map("n", "<leader>q", "<cmd>quit<cr>", { desc = "Quit" })

-- Plugins --------------------------------------------------------------------
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.uv.fs_stat(lazypath) then
  local out = vim.fn.system({
    "git", "clone", "--filter=blob:none", "--branch=stable",
    "https://github.com/folke/lazy.nvim.git", lazypath,
  })
  if vim.v.shell_error ~= 0 then
    error("lazy.nvim clone failed:\n" .. out)
  end
end
o.rtp:prepend(lazypath)

require("lazy").setup({
  {
    "catppuccin/nvim",
    name = "catppuccin",
    priority = 1000,
    config = function()
      vim.cmd.colorscheme("catppuccin-mocha")
      bar_colors()
    end,
  },
  -- base HEAD: changes already in `git add` stay visible.
  { "lewis6991/gitsigns.nvim", opts = { base = "HEAD" } },
  {
    "MeanderingProgrammer/render-markdown.nvim",
    opts = { html = { enabled = false }, latex = { enabled = false }, yaml = { enabled = false } },
  },
  { dir = vim.fn.expand("~/.fzf"), name = "fzf" }, -- vim plugin shipped with fzf
  {
    "lukas-reineke/indent-blankline.nvim",
    main = "ibl",
    opts = {
      indent = { char = "│" },
      scope = { enabled = false }, -- needs parsers we do not install
      exclude = { filetypes = { "markdown" } },
    },
  },
  { "folke/which-key.nvim", opts = { icons = { mappings = false } } },
}, { rocks = { enabled = false } })

-- After the plugins: these must run once filetype and .editorconfig are set.
-- Reopen a file at the last position.
vim.api.nvim_create_autocmd("BufReadPost", {
  callback = function(ev)
    local line = vim.api.nvim_buf_get_mark(ev.buf, '"')[1]
    if line > 0 and line <= vim.api.nvim_buf_line_count(ev.buf) and vim.bo[ev.buf].filetype ~= "gitcommit" then
      vim.cmd('normal! g`"')
    end
  end,
})

-- Use the file's own indent width, so lines and Tab match it.
vim.api.nvim_create_autocmd("BufReadPost", {
  callback = function(ev)
    if (vim.b[ev.buf].editorconfig or {}).indent_size then return end
    local width
    for _, line in ipairs(vim.api.nvim_buf_get_lines(ev.buf, 0, 200, false)) do
      local spaces = #line:match("^ *")
      if spaces > 1 and spaces < #line and (not width or spaces < width) then width = spaces end
    end
    if width and width <= 8 then vim.bo[ev.buf].shiftwidth = width end
  end,
})
