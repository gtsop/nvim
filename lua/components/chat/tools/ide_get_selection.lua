local shared = require("components.chat.tools._shared")
local selection = require("utils.selection")

local function exec(args)
  local sel = selection.get()
  if not sel then
    return "Error: no pinned selection. Select text in a project file and press gtl in visual mode."
  end

  local resolved, err = shared.resolve_project_path(sel.path, { must_exist = false })
  if err then
    return err
  end

  local header = string.format(
    "file: %s\nselection: %d:%d-%d:%d (%s)\nnote: pinned snapshot\n",
    shared.relativize(resolved),
    sel.start_line,
    sel.start_col,
    sel.end_line,
    sel.end_col,
    sel.mode_name or "char"
  )
  return shared.truncate_text(header .. (sel.text or ""), args and args.max_bytes)
end

local name = "ide.get_selection"

local schema = {
  type = "function",
  ["function"] = {
    name = "ide.get_selection",
    description = "Return the user's pinned visual selection from a project file (text, path, and range). The user pins it with gtl in visual mode. Call this when a pinned-selection note is present, or when the user refers to \"this\", \"the selection\", or selected code. This is a snapshot, not the live cursor.",
    parameters = {
      type = "object",
      properties = {
        max_bytes = {
          type = "number",
          description = "Hard cap on returned bytes.",
        },
      },
    },
  },
}

return {
  _enabled = true,
  exec = exec,
  name = name,
  schema = schema,
  mutates = false,
}
