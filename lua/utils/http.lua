local M = {}

local utf8util = require("utils.utf8")

local last_curl_request = {}
local last_curl_response = {}

---Perform an HTTP request via curl.
---@param opts { url: string, headers?: string[], data?: table|nil, stdout_buffered?: boolean, on_stdout: fun(code: integer, data: string[]), on_exit?: fun(code: integer) }
---@return integer job_id
function M.curl(opts)
  local args = {
    "curl",
    "-sN",
    opts.url,
  }

  local headers = opts.headers or {}
  local has_content_type = false
  for _, header in ipairs(headers) do
    if header:lower():match("^content%-type:") then
      has_content_type = true
    end
    vim.list_extend(args, { "-H", header })
  end
  if not has_content_type then
    vim.list_extend(args, { "-H", "Content-Type: application/json" })
  end

  if opts.data ~= nil then
    vim.list_extend(args, {
      "--data-binary",
      "@-",
    })
  end

  if opts.data ~= nil then
    utf8util.sanitize_deep(opts.data)
  end

  last_curl_request = { args = args, data = opts.data }

  local job_id = vim.fn.jobstart(args, {
    stdout_buffered = opts.stdout_buffered,
    on_stdout = function(code, data)
      last_curl_response = data
      opts.on_stdout(code, data)
    end,
    on_stderr = function(_, data)
      last_curl_response = data
    end,
    on_exit = function(_, code)
      if opts.on_exit then
        opts.on_exit(code)
      end
    end,
  })

  if opts.data ~= nil then
    local ok, encoded = pcall(vim.fn.json_encode, opts.data)
    if not ok then
      vim.notify("http.curl: failed to encode request: " .. tostring(encoded), vim.log.levels.ERROR)
      pcall(vim.fn.jobstop, job_id)
      return job_id
    end
    vim.fn.chansend(job_id, encoded)
  end

  vim.fn.chanclose(job_id, "stdin")

  return job_id
end

function M.get_last_request()
  return last_curl_request
end

function M.get_last_response()
  return last_curl_response
end

return M
