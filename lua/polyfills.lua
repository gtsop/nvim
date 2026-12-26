function table.contains(tbl, value)
  for _, v in ipairs(tbl) do
    if v == value then
      return true
    end
  end
  return false
end

function table.clone(orig, copies)
  copies = copies or {}
  local orig_type = type(orig)
  local copy
  if orig_type == "table" then
    if copies[orig] then
      copy = copies[orig]
    else
      copy = {}
      copies[orig] = copy
      for orig_key, orig_value in next, orig, nil do
        copy[table.clone(orig_key, copies)] = table.clone(orig_value, copies)
      end
      setmetatable(copy, table.clone(getmetatable(orig), copies))
    end
  else -- number, string, boolean, etc
    copy = orig
  end
  return copy
end

function table.extend(a, b)
  table.move(b, 1, #b, #a + 1, a)
end

function table.map(list, mapper)
  assert(type(list) == "table", "table.map: list must be a table")
  assert(type(mapper) == "function", "table.map: mapper must be a function")

  local into = {}

  for i = 1, #list do
    into[i] = mapper(list[i], i, list)
  end
  return into
end

function table.index_of(a, item)
  for i, v in ipairs(a) do
    if v == item then
      return i
    end
  end
  return nil
end

function table.reverse(t)
  local n = #t
  local r = {}
  for i = n, 1, -1 do
    r[#r + 1] = t[i]
  end
  return r
end

function table.merge(...)
  local result = {}

  for i = 1, select("#", ...) do
    local arr = select(i, ...)

    for j = 1, #arr do
      result[#result + 1] = arr[j]
    end
  end

  return result
end

function table.slice(arr, first, last)
  first = first or 1
  last = last or #arr

  if first < 0 then
    first = #arr + first + 1
  end

  if last < 0 then
    last = #arr + last + 1
  end

  local result = {}

  for i = math.max(1, first), math.min(last, #arr) do
    result[#result + 1] = arr[i]
  end

  return result
end
