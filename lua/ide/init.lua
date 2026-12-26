local M = {}
local ide = M

local utils = require("utils")
local is_file = require("utils.fs.is_file")
local state = require("state")
local project_dir = state.get_project_dir()
local edited_files = {}
local Panel = require("utils.ui.panel_v2")

local leftPanel = Panel:new({
  name = "left_panel",
  position = "left",
})

local bottomPanel = Panel:new({
  name = "bottom_panel",
  position = "bottom",
  autoclose = true,
})

require("components.image-paste.controller")

---------------------------
-- AUTOCOMPLETE
---------------------------
require("components.autocomplete.controller").new({ ide = ide })

---------------------------
-- BRIDGE
---------------------------
require("components.bridge.controller").new({ ide = ide })

vim.keymap.set("n", "gtc", "<esc>:BridgeEditCodeFile<cr>")
vim.keymap.set("n", "gtt", "<esc>:BridgeEditTestFile<cr>")

---------------------------
-- Chat
---------------------------
require("components.chat.controller").new({
  ide = ide,
  panel = leftPanel,
  window_width = 60,
})

vim.keymap.set("n", "gtl", "<esc>:ChatShow<cr>")
-- ':' from visual mode so '< '> are set before ChatPinSelection reads them.
vim.keymap.set("x", "gtl", ":ChatPinSelection<CR>", { silent = true, desc = "Pin visual selection for the LLM" })
vim.keymap.set("n", "gtL", "<cmd>ChatClearSelection<CR>", { silent = true, desc = "Clear pinned visual selection" })

---------------------------
-- EXPLORER
---------------------------
require("components.explorer.controller").new({
  base_path = project_dir,
  ide = ide,
  panel = leftPanel,
  window_width = 30,
})

vim.keymap.set("n", "gte", "<esc>:ExplorerFindFile<cr>")
vim.keymap.set("n", "<Leader>e", "<esc>:ExplorerShow<cr>")

---------------------------
-- FindFile
---------------------------
local findFile = require("components.find-file.controller").new({
  panel = bottomPanel,
})

---------------------------
-- FindText
---------------------------

local findText = require("components.find-text.controller").new({
  base_path = project_dir,
})
findText:register("ide", function()
  return M
end)

vim.keymap.set("n", "<C-f>", "/", { noremap = true })
vim.keymap.set("x", "<C-f>", [["zy/<C-r>z<CR>]], { noremap = true, silent = true })
vim.keymap.set("n", " ", function()
  local pat = vim.fn.getreg("/") or ""
  if pat ~= "" then
    vim.api.nvim_feedkeys(":FindText " .. pat, "n", false)
  else
    vim.api.nvim_feedkeys(":FindText ", "n", false)
  end
end, { noremap = true, silent = true })

vim.keymap.set("x", " ", '"zy:<C-u>FindText <C-r>z<CR>', { noremap = true, silent = true })

---------------------------
-- LINTER
---------------------------

local linter = require("components.linter.controller").new()

---------------------------
-- FORMATTER
---------------------------

local formatter = require("components.formatter.controller").new()

---------------------------
-- Git
---------------------------

local git = require("components.git.controller").new({ ide = M })

---------------------------
-- TREE SITTER
---------------------------

vim.treesitter.language.register("javascript", { "javascriptreact", "typescript", "typescriptreact" })
vim.treesitter.language.register("html", { "handlebars" })

-- fix json detection for some reason
vim.api.nvim_create_autocmd({ "BufNewFile", "BufEnter", "VimEnter" }, {
  pattern = "*.json",
  callback = function(args)
    vim.bo[args.buf].filetype = "json"
  end,
})

---------------------------
-- FILE TYPES
---------------------------

vim.filetype.add({
  extension = { feature = "gherkin" },
})

local function is_editting_window(win_id)
  local avoid_filetypes = { "explorer", "chat", "input", "file-finder" }

  return not table.contains(avoid_filetypes, utils.win_get_buf_filetype(win_id))
end

local last_editable_window_id = nil
vim.api.nvim_create_autocmd("WinLeave", {
  group = vim.api.nvim_create_augroup("last_widow", {}),
  callback = function()
    local win_id = vim.api.nvim_get_current_win()
    if is_editting_window(win_id) then
      last_editable_window_id = win_id
    end
  end,
})

local function get_file_edit_window()
  if last_editable_window_id then
    return last_editable_window_id
  end

  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if is_editting_window(win) then
      return win
    end
  end

  return vim.api.nvim_get_current_win()
end

M.edit = function(full_path, line)
  line = line or 1

  if utils.is_dir(full_path) then
    return
  end

  if not table.contains(edited_files, full_path) then
    table.insert(edited_files, full_path)
  end

  local buff_id = vim.fn.bufadd(full_path)
  local win_id = nil

  win_id = get_file_edit_window()

  vim.api.nvim_win_set_buf(win_id, buff_id)
  vim.api.nvim_set_current_win(win_id)
  vim.api.nvim_win_set_cursor(win_id, { line, 0 })

  vim.api.nvim_exec2("normal! zz", { output = false })
end

-- REVIEW(chat-tools): add silent non-UI variants for LLM tools —
-- create_file_silent(path), delete_file_silent(path), move_file_silent(path, new_path),
-- copy_file_silent(path, new_path) — so chat tools can stop reimplementing FS ops locally.
-- Also add is_under_project(path) that does not require the file to already exist
-- (unlike is_project_file), plus get_buffer_range(bufnr, start, end).
function M.create_file(path, callback)
  local dir
  if utils.is_dir(path) then
    dir = path
  else
    dir = vim.fs.dirname(path)
  end

  local new_file = vim.fn.input("New file: ", dir .. "/", "file")

  if #new_file > 0 then
    vim.fn.mkdir(vim.fs.dirname(new_file), "p")

    -- create file
    if new_file:sub(-1) ~= "/" then
      vim.fn.writefile({}, new_file)
    end

    if callback then
      callback(new_file)
    end
  end
end

function M.delete_file(path, callback)
  vim.ui.input({ prompt = "Are you sure you want to delete '" .. path .. "' ? [y/n]: " }, function(answer)
    if answer == "y" then
      vim.fn.delete(path, "rf")
      if callback then
        callback()
      end
    end
  end)
end

function M.move_file(path, callback)
  vim.ui.input({ prompt = "Give new file location for: ", default = path }, function(new_file)
    if new_file then
      vim.fn.rename(path, new_file)
      if callback then
        callback()
      end
    end
  end)
end

function M.copy_file(path, callback)
  vim.ui.input({ prompt = "Copy file to new location: ", default = path }, function(new_file)
    if new_file then
      vim.fn.mkdir(vim.fn.fnamemodify(new_file, ":h"), "p")
      vim.fn.writefile(vim.fn.readfile(path), new_file)
      if callback then
        callback()
      end
    end
  end)
end

function M.get_edited_files()
  return table.clone(edited_files)
end

function M.is_project_file(path)
  if not path or path == "" then
    return false
  end

  -- Use the project_dir already defined in your init.lua
  local root = vim.fn.simplify(project_dir)

  -- Resolve the absolute path and simplify it (removes '..' and '.')
  -- expand() handles relative paths and ~
  local absolute_path = vim.fn.simplify(vim.fn.expand(path))

  -- Security Check: Ensure the resolved path starts with the project root
  -- We use a plain string search (true) starting at index 1
  if absolute_path:find(root, 1, true) ~= 1 then
    return false
  end

  -- Existence Check: Ensure the file actually exists and is readable
  return vim.fn.filereadable(absolute_path) == 1
end

function M.get_project_files()
  return state.get_project_files()
end

function M.get_current_file()
  return vim.api.nvim_buf_get_name(0)
end

function M.get_current_line()
  return vim.api.nvim_win_get_cursor(0)[1]
end

---------------------------
-- PROJECT LOCAL CONFIG
---------------------------

local project_nvim = project_dir .. "/.nvim.lua"
if is_file(project_nvim) then
  local config = dofile(project_nvim)
  if config and type(config.init) == "function" then
    config.init(ide)
  end
end

return M
