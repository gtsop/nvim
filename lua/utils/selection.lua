-- Snapshot of a visual selection, captured while the edit buffer is current.
-- Tool calls run later from the chat window, so they must not re-read '< '> there.
local state = require("state")

local M = {}

local ns = vim.api.nvim_create_namespace("chat_pinned_selection")
local HL = "ChatPinnedSelection"
local BLOCK = "\22"

local pinned = nil

local function ensure_hl()
  vim.api.nvim_set_hl(0, HL, { bg = "#3d3420", underline = true })
end

local function strip_slash(path)
  if path and path ~= "/" and path:sub(-1) == "/" then
    return path:sub(1, -2)
  end
  return path
end

local function project_root()
  return strip_slash(vim.fn.simplify(state.get_project_dir() or ""))
end

local function under_project(path)
  local root = project_root()
  if root == "" or not path or path == "" then
    return false
  end
  local absolute = strip_slash(vim.fn.simplify(path))
  return absolute == root or absolute:find(root .. "/", 1, true) == 1
end

local function relativize(path)
  local absolute = strip_slash(vim.fn.simplify(path))
  local prefix = project_root() .. "/"
  if absolute:find(prefix, 1, true) == 1 then
    return absolute:sub(#prefix + 1)
  end
  return absolute
end

local function mode_name(vmode)
  if vmode == "V" then
    return "line"
  end
  if vmode == BLOCK then
    return "block"
  end
  return "char"
end

local function line_at(bufnr, row)
  local lines = vim.api.nvim_buf_get_lines(bufnr, row - 1, row, false)
  return lines[1] or ""
end

-- col_1 is the 1-based byte index of the last included character.
local function char_end_exclusive(line, col_1)
  if line == "" or not col_1 or col_1 >= vim.v.maxcol then
    return #line
  end
  local byte_0 = math.max(0, col_1 - 1)
  if byte_0 >= #line then
    return #line
  end
  local char_i = vim.fn.charidx(line, byte_0)
  if not char_i or char_i < 0 then
    return math.min(byte_0 + 1, #line)
  end
  local next_byte = vim.fn.byteidx(line, char_i + 1)
  if not next_byte or next_byte < 0 then
    return #line
  end
  return next_byte
end

local function clear_hl(bufnr)
  if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
    vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)
  end
end

local function highlight(bufnr, regions, exclusive)
  if not regions then
    return
  end
  ensure_hl()
  clear_hl(bufnr)
  for _, span in ipairs(regions) do
    local a, b = span[1], span[2]
    if type(a) == "table" and type(b) == "table" and a[2] and a[2] > 0 then
      local row = a[2]
      local line = line_at(bufnr, row)
      local start_b = math.max(0, (a[3] or 1) - 1)
      local end_b
      if exclusive then
        end_b = math.max(0, (b[3] or 1) - 1)
      else
        end_b = char_end_exclusive(line, b[3] or 1)
      end
      start_b = math.min(start_b, #line)
      end_b = math.min(end_b, #line)
      if end_b >= start_b then
        pcall(vim.api.nvim_buf_set_extmark, bufnr, ns, row - 1, start_b, {
          end_row = row - 1,
          end_col = end_b,
          hl_group = HL,
          hl_eol = end_b >= #line,
          hl_mode = "combine",
          priority = 200,
        })
      end
    end
  end
end

local function copy(pin)
  if not pin then
    return nil
  end
  return {
    bufnr = pin.bufnr,
    path = pin.path,
    relpath = pin.relpath,
    mode = pin.mode,
    mode_name = pin.mode_name,
    start_line = pin.start_line,
    start_col = pin.start_col,
    end_line = pin.end_line,
    end_col = pin.end_col,
    text = pin.text,
  }
end

function M.get()
  return copy(pinned)
end

function M.hint()
  local pin = pinned
  if not pin then
    return nil
  end
  return string.format(
    "[pinned selection] %s:%d:%d-%d:%d (%s). Call ide.get_selection to read it.",
    pin.relpath,
    pin.start_line,
    pin.start_col,
    pin.end_line,
    pin.end_col,
    pin.mode_name
  )
end

function M.clear()
  if pinned then
    clear_hl(pinned.bufnr)
  end
  pinned = nil
end

---Capture the last visual selection in the current buffer. Call after leaving visual mode.
function M.pin()
  local bufnr = vim.api.nvim_get_current_buf()
  if not vim.api.nvim_buf_is_valid(bufnr) or vim.bo[bufnr].buftype ~= "" then
    return nil, "Selection must be in a project file"
  end

  local ft = vim.bo[bufnr].filetype
  if ft == "chat" or ft == "explorer" or ft == "input" or ft == "file-finder" then
    return nil, "Selection must be in a project file"
  end

  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" then
    return nil, "Selection buffer has no path"
  end

  local absolute = strip_slash(vim.fn.simplify(vim.fn.fnamemodify(name, ":p")))
  local real = vim.uv.fs_realpath(absolute)
  if real then
    real = strip_slash(vim.fn.simplify(real))
  end
  local stored = real or absolute
  if not under_project(absolute) or (real and not under_project(real)) then
    return nil, "Selection is outside the project"
  end

  local vmode = vim.fn.visualmode()
  if vmode ~= "v" and vmode ~= "V" and vmode ~= BLOCK then
    return nil, "No visual selection"
  end

  local pos1 = vim.fn.getpos("'<")
  local pos2 = vim.fn.getpos("'>")
  if pos1[2] == 0 or pos2[2] == 0 then
    return nil, "No visual selection"
  end

  local exclusive = vim.o.selection == "exclusive"
  local opts = { type = vmode, exclusive = exclusive }
  local ok, lines = pcall(vim.fn.getregion, pos1, pos2, opts)
  if not ok or type(lines) ~= "table" or #lines == 0 then
    return nil, "Failed to read visual selection"
  end

  local start_line, start_col = pos1[2], pos1[3]
  local end_line, end_col = pos2[2], pos2[3]
  if vmode == BLOCK then
    if start_line > end_line then
      start_line, end_line = end_line, start_line
    end
    if start_col > end_col then
      start_col, end_col = end_col, start_col
    end
  elseif start_line > end_line or (start_line == end_line and start_col > end_col) then
    start_line, end_line = end_line, start_line
    start_col, end_col = end_col, start_col
  end

  local regions = nil
  local hl_exclusive = exclusive
  if vim.fn.getregionpos then
    local pos_ok, got = pcall(vim.fn.getregionpos, pos1, pos2, opts)
    if pos_ok and type(got) == "table" and #got > 0 then
      regions = got
      local a = got[1][1]
      local b = got[#got][2]
      if type(a) == "table" and type(b) == "table" then
        start_line = a[2] or start_line
        start_col = a[3] or start_col
        end_line = b[2] or end_line
        end_col = b[3] or end_col
        if exclusive and vmode ~= "V" and end_col > 1 and end_col < vim.v.maxcol then
          end_col = end_col - 1
        end
      end
    end
  end

  if vmode == "V" then
    start_col = 1
    end_col = math.max(#line_at(bufnr, end_line), 1)
  elseif end_col >= vim.v.maxcol then
    end_col = math.max(#line_at(bufnr, end_line), 1)
  end
  start_col = math.max(start_col, 1)
  end_col = math.max(end_col, 1)

  if not regions then
    regions = {}
    hl_exclusive = false
    for row = start_line, end_line do
      local line = line_at(bufnr, row)
      local col = vmode == BLOCK and start_col or 1
      local ecol = vmode == BLOCK and end_col or math.max(#line, 1)
      regions[#regions + 1] = {
        { 0, row, col, 0 },
        { 0, row, ecol, 0 },
      }
    end
  end

  if pinned then
    clear_hl(pinned.bufnr)
  end

  pinned = {
    bufnr = bufnr,
    path = stored,
    relpath = relativize(stored),
    mode = vmode,
    mode_name = mode_name(vmode),
    start_line = start_line,
    start_col = start_col,
    end_line = end_line,
    end_col = end_col,
    text = table.concat(lines, "\n"),
  }
  highlight(bufnr, regions, hl_exclusive)
  return copy(pinned)
end

return M
