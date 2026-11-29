-- Neovim 0.11+. Source this file from init.lua.
local uv = vim.uv
local api = vim.api

local function relative_path(base, path)
  local prefix = ""
  while base do
    local relative = vim.fs.relpath(base, path)
    if relative then
      return prefix .. relative
    end
    local parent = vim.fs.dirname(base)
    if parent == base then
      break
    end
    base = parent
    prefix = prefix .. "../"
  end
  return path
end

local function suggest_image_path(base)
  local root = vim.fs.root(base, ".git") or vim.fn.getcwd()
  local folders = { "img", "images", "assets" }

  -- Prefer folders beside the current file, then common project locations.
  for _, directory in ipairs({ base, root, root .. "/public", root .. "/src" }) do
    for _, folder in ipairs(folders) do
      local candidate = vim.fs.joinpath(directory, folder)
      if vim.fn.isdirectory(candidate) == 1 then
        return relative_path(base, candidate) .. "/"
      end
    end
  end

  return "image.png"
end

local function paste_image()
  local command
  if vim.env.WAYLAND_DISPLAY and vim.fn.executable("wl-paste") == 1 then
    command = { "wl-paste", "--no-newline", "--type", "image/png" }
  elseif vim.env.DISPLAY and vim.fn.executable("xclip") == 1 then
    command = { "xclip", "-selection", "clipboard", "-t", "image/png", "-o" }
  elseif vim.fn.has("mac") == 1 and vim.fn.executable("pngpaste") == 1 then
    command = { "pngpaste", "-" }
  else
    vim.notify("Install wl-clipboard (Wayland), xclip (X11), or pngpaste (macOS).", vim.log.levels.WARN)
    return
  end

  local buffer = api.nvim_get_current_buf()
  local row, column = unpack(api.nvim_win_get_cursor(0))
  local tick = api.nvim_buf_get_changedtick(buffer)
  local name = api.nvim_buf_get_name(buffer)
  local base = name == "" and vim.fn.getcwd() or vim.fs.dirname(name)
  local filetype = vim.bo[buffer].filetype

  vim.system(
    command,
    { text = false },
    vim.schedule_wrap(function(result)
      local png = result.stdout
      if result.code ~= 0 or not png or png:sub(1, 8) ~= "\137PNG\r\n\26\n" then
        vim.notify("Could not read a PNG from the clipboard.", vim.log.levels.WARN)
        return
      end

      vim.ui.input({
        prompt = "Save PNG relative to " .. base .. ": ",
        default = suggest_image_path(base),
      }, function(input)
        if not input or input == "" then
          return
        end

        local path = vim.fs.normalize(input)
        if path:sub(-4):lower() ~= ".png" then
          path = path .. ".png"
        end
        if path:sub(1, 1) ~= "/" then
          path = vim.fs.normalize(base .. "/" .. path)
        end

        local ok, mkdir_error = pcall(vim.fn.mkdir, vim.fs.dirname(path), "p")
        if not ok then
          vim.notify(tostring(mkdir_error), vim.log.levels.ERROR)
          return
        end
        local fd, open_error = uv.fs_open(path, "wx", 420)
        if not fd then
          vim.notify(open_error, vim.log.levels.ERROR)
          return
        end
        local count, write_error = uv.fs_write(fd, png, 0)
        local closed, close_error = uv.fs_close(fd)
        if count ~= #png or not closed then
          uv.fs_unlink(path)
          vim.notify(write_error or close_error or "Incomplete PNG write", vim.log.levels.ERROR)
          return
        end

        local reference = relative_path(base, path):gsub("[^%w%-%._~/]", function(char)
          return string.format("%%%02X", char:byte())
        end)
        local snippet
        if filetype == "html" then
          snippet = '<img src="' .. reference .. '" alt="">'
        elseif filetype == "css" then
          snippet = 'url("' .. reference .. '")'
        end

        if snippet then
          if
            api.nvim_buf_is_loaded(buffer)
            and vim.bo[buffer].modifiable
            and api.nvim_buf_get_changedtick(buffer) == tick
          then
            api.nvim_buf_set_text(buffer, row - 1, column, row - 1, column, { snippet })
          else
            vim.notify(
              "Saved PNG to " .. path .. ". The original buffer changed or is unavailable.",
              vim.log.levels.WARN
            )
            return
          end
        end
        vim.notify("Saved PNG to " .. path)
      end)
    end)
  )
end

vim.keymap.set("n", "<leader>ip", paste_image, { desc = "Save clipboard image and insert reference" })
