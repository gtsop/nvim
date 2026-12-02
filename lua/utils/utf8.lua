local M = {}

local REPL = "\239\191\189" -- U+FFFD

local function seq_len(s, i)
  local n = #s
  local b1 = s:byte(i)
  if not b1 or b1 <= 0x7F then
    return b1 and 1 or nil
  end
  if b1 < 0xC2 or b1 > 0xF4 then
    return nil
  end

  local function cont(pos, min, max)
    if pos > n then
      return false
    end
    local b = s:byte(pos)
    return b >= (min or 0x80) and b <= (max or 0xBF)
  end

  if b1 <= 0xDF then
    return cont(i + 1) and 2 or nil
  end
  if b1 <= 0xEF then
    local min2, max2 = 0x80, 0xBF
    if b1 == 0xE0 then
      min2 = 0xA0
    elseif b1 == 0xED then
      max2 = 0x9F
    end
    if cont(i + 1, min2, max2) and cont(i + 2) then
      return 3
    end
    return nil
  end
  local min2, max2 = 0x80, 0xBF
  if b1 == 0xF0 then
    min2 = 0x90
  elseif b1 == 0xF4 then
    max2 = 0x8F
  end
  if cont(i + 1, min2, max2) and cont(i + 2) and cont(i + 3) then
    return 4
  end
  return nil
end

function M.sanitize(s)
  if type(s) ~= "string" or s == "" then
    return s
  end
  if s:find("\0", 1, true) then
    s = s:gsub("%z", REPL)
  end

  local parts = {}
  local i = 1
  local n = #s
  local dirty = false
  while i <= n do
    local len = seq_len(s, i)
    if len then
      if dirty then
        parts[#parts + 1] = s:sub(i, i + len - 1)
      end
      i = i + len
    else
      if not dirty then
        parts[#parts + 1] = s:sub(1, i - 1)
        dirty = true
      end
      parts[#parts + 1] = REPL
      i = i + 1
    end
  end
  if not dirty then
    return s
  end
  return table.concat(parts)
end

---Longest valid-UTF-8 prefix with byte length <= max_bytes.
function M.prefix_len(s, max_bytes)
  if type(s) ~= "string" or max_bytes <= 0 then
    return 0
  end
  if max_bytes >= #s then
    return #s
  end
  local cut = max_bytes
  while cut > 0 do
    local b = s:byte(cut)
    if b < 0x80 or b >= 0xC0 then
      break
    end
    cut = cut - 1
  end
  if cut == 0 then
    return 0
  end
  local len = seq_len(s, cut)
  if not len or cut + len - 1 > max_bytes then
    return cut - 1
  end
  return cut + len - 1
end

function M.is_binary(s)
  if type(s) ~= "string" or s == "" then
    return false
  end
  if s:find("\0", 1, true) then
    return true
  end
  local invalid = 0
  local i = 1
  local n = #s
  while i <= n do
    local len = seq_len(s, i)
    if len then
      i = i + len
    else
      invalid = invalid + 1
      i = i + 1
    end
  end
  return invalid >= 8 and (invalid / n) >= 0.3
end

function M.sanitize_deep(value, seen)
  local t = type(value)
  if t == "string" then
    return M.sanitize(value)
  end
  if t ~= "table" then
    return value
  end
  seen = seen or {}
  if seen[value] then
    return value
  end
  seen[value] = true
  for k, v in pairs(value) do
    local nk = type(k) == "string" and M.sanitize(k) or k
    local nv = M.sanitize_deep(v, seen)
    if nk ~= k then
      value[k] = nil
    end
    value[nk] = nv
  end
  return value
end

return M
