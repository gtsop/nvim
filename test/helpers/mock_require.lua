return function(name, replacement)
  package.loaded[name] = replacement

  if replacement == nil then
    local module = require(name)
    return module
  end

  return replacement
end
