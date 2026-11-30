-- rex-goto: fuzzy-search every Rex pane's scrollback and agent transcript. See README.md for setup.
local M = {}

-- Rex may load this without a file name, so setup also takes the checkout as opts.root. Only an absolute
-- module path gives a usable root: a relative one would resolve against the new pane's directory.
local default_root = (debug.getinfo(1, "S").source or ""):match("^@(/.*)/lua/[^/]*$")

-- The pane, and so the script, may run on another host: a remote session's panes run on its own machine, where
-- this checkout's path means nothing. So the script travels as text, and this launcher, run with python -c,
-- caches it on the pane's host by content (under XDG_CACHE_HOME or ~/.cache) and runs it from there.
-- argv: the script's name and text, then --, then the script's arguments.
local launcher = [=[
import hashlib, os, sys
args = sys.argv[1:]
split = args.index("--")
files, args = [os.fsencode(arg) for arg in args[:split]], args[split + 1 :]
cache = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
directory = os.path.join(os.fsencode(cache), b"rex-goto", hashlib.sha256(b"\0".join(files)).hexdigest()[:16].encode())
os.makedirs(directory, exist_ok=True)
for name, text in zip(files[::2], files[1::2]):
    path = os.path.join(directory, name)
    if not os.path.isfile(path):
        temp = path + b".%d" % os.getpid()
        with open(temp, "wb") as file:
            file.write(text)
        os.replace(temp, path)
os.execv(sys.executable, [sys.executable, os.path.join(directory, files[0]), *args])
]=]
M.launcher = launcher

local function read(path)
  local file, err = io.open(path, "rb")
  if not file then
    error("rex-goto: can't read " .. path .. " (" .. tostring(err) .. "); is root the checkout directory?", 0)
  end
  local text = file:read("*a")
  file:close()
  return text
end

-- Options that only the Lua side reads; the rest become the script's long flags (_ becomes -), lists joined by commas.
local lua_only = { action = true, python = true, bounds = true, root = true }

-- The client is the app that shows the chosen pane's session when the picker goes to it.
local function script_args(opts, ctx)
  local command = {}
  local names = {}
  for name in pairs(opts) do
    if not lua_only[name] then
      names[#names + 1] = name
    end
  end
  table.sort(names)
  for _, name in ipairs(names) do
    local value = opts[name]
    -- A list, such as sessions = { "dev", "ops" }, becomes one comma-separated flag.
    if type(value) == "table" then
      local parts = {}
      for index = 1, #value do
        parts[index] = tostring(value[index])
      end
      value = table.concat(parts, ",")
    end
    table.insert(command, "--" .. name:gsub("_", "-"))
    table.insert(command, tostring(value))
  end
  if ctx.client_id then
    table.insert(command, "--client")
    table.insert(command, ctx.client_id)
  end
  table.insert(command, ctx.session_id)
  table.insert(command, ctx.block_id)
  return command
end
M.script_args = script_args

-- python -c launcher rex_goto.py <text> -- <args>. Without io, the script runs from root on the pane's host.
local function command_for(opts, ctx)
  local root = opts.root or default_root
  if not root then
    error("rex-goto: pass root, the checkout directory, to setup", 0)
  end
  local python = opts.python or "python3"
  local command
  if io and io.open then
    command = { python, "-c", launcher, "rex_goto.py", read(root .. "/rex_goto.py"), "--" }
  else
    command = { python, root .. "/rex_goto.py" }
  end
  for _, arg in ipairs(script_args(opts, ctx)) do
    table.insert(command, arg)
  end
  return command
end
M.command_for = command_for

-- Defines the action (default name "rex_goto"); bind it like any other action.
function M.setup(opts)
  opts = opts or {}
  rex.action({
    name = opts.action or "rex_goto",
    title = "Search All Panes and Agent Transcripts",
    keywords = "rex-goto search find grep fuzzy fzf scrollback history transcript agent pi claude codex goto jump",
    run = function(ctx)
      if not ctx.block_id then
        error("no focused pane", 0)
      end
      local _, err = rex.session.new_layer({
        bounds = opts.bounds or { 0.05, 0.05, 0.9, 0.9 },
        focus = true,
        layout = rex.layout.block({
          flavor = "com.superlogical.terminal.shell",
          options = { command = command_for(opts, ctx) },
        }),
      })
      if err ~= nil then
        error(err, 0)
      end
    end,
  })
end

return M
