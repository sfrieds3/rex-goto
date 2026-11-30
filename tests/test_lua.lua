-- Run from the repository root with lua5.1, luajit or nvim -l: lua tests/test_lua.lua
local defined, layers = {}, {}
rex = {
  action = function(def)
    defined[def.name] = def
  end,
  layout = {
    block = function(block)
      return { block = block }
    end,
  },
  session = {
    new_layer = function(args)
      layers[#layers + 1] = args
      return { block_ids = { "block:picker" } }
    end,
  },
}
package.path = "lua/?.lua;" .. package.path
local rex_goto = require("rex_goto")

local function same(actual, expected)
  assert(#actual == #expected, ("length %d, expected %d: %s"):format(#actual, #expected, table.concat(actual, " ")))
  for index = 1, #expected do
    assert(actual[index] == expected[index], ("[%d] %s, expected %s"):format(index, tostring(actual[index]), expected[index]))
  end
end

local ctx = { session_id = "session:a", block_id = "block:b", client_id = "client:c" }

-- Flags come out sorted; Lua-only options are left out and values become strings. The client comes last.
same(
  rex_goto.script_args({
    root = "/opt/rex-goto",
    action = "find",
    python = "/usr/bin/python3",
    bounds = { 0, 0, 1, 1 },
    scope = "session",
    max_lines = 500,
    transcripts = false,
  }, ctx),
  {
    "--max-lines", "500",
    "--scope", "session",
    "--transcripts", "false",
    "--client", "client:c",
    "session:a", "block:b",
  }
)

-- Lists become one comma-separated flag; a window position may be a number.
same(
  rex_goto.script_args({ root = "/r", sessions = { "dev", "ops" }, windows = { 2, "logs" }, hosts = "all" }, ctx),
  {
    "--hosts", "all",
    "--sessions", "dev,ops",
    "--windows", "2,logs",
    "--client", "client:c",
    "session:a", "block:b",
  }
)

-- Without a client there is no --client flag.
same(rex_goto.script_args({ root = "/r" }, { session_id = "s", block_id = "b" }), { "s", "b" })

-- The script travels as text, so it runs on a remote session's host too: python -c launcher, name, text, --, args.
local checkout = assert(os.getenv("PWD"), "run from the repository root")
local file = assert(io.open(checkout .. "/rex_goto.py", "rb"))
local source = file:read("*a")
file:close()
same(
  rex_goto.command_for({ root = checkout, python = "/usr/bin/python3", scope = "window" }, ctx),
  {
    "/usr/bin/python3", "-c", rex_goto.launcher, "rex_goto.py", source, "--",
    "--scope", "window", "--client", "client:c", "session:a", "block:b",
  }
)

-- A root that isn't a checkout fails with the path, not deep in the pane.
local ok, err = pcall(rex_goto.command_for, { root = "/nonexistent" }, ctx)
assert(not ok and err:find("/nonexistent/rex_goto.py", 1, true), "a bad root names the missing script")

-- Without io, the script runs from root.
local saved_io = io
io = nil
same(rex_goto.command_for({ root = "/r" }, { session_id = "s", block_id = "b" }), { "python3", "/r/rex_goto.py", "s", "b" })
io = saved_io

-- Loaded by a relative path, the module can't know its root and asks for one.
ok, err = pcall(rex_goto.command_for, {}, ctx)
assert(not ok and err:find("pass root"), "a relative load needs root")

-- Loaded by an absolute path, the module finds its own root.
local absolute = dofile(checkout .. "/lua/rex_goto.lua")
assert(absolute.command_for({}, ctx)[5] == source, "an absolute load reads its own checkout")

-- The launcher caches the script on the pane's host and runs it with the arguments after --.
local function quote(arg)
  return "'" .. arg:gsub("'", "'\\''") .. "'"
end
local cache = os.tmpname()
os.remove(cache)
local command = rex_goto.command_for({ root = checkout }, { session_id = "s", block_id = "b" })
command[#command - 1], command[#command] = "--help", nil
local words = {}
for index, arg in ipairs(command) do
  words[index] = quote(arg)
end
local pipe = assert(io.popen("XDG_CACHE_HOME=" .. quote(cache) .. " " .. table.concat(words, " ") .. " 2>&1"))
local output = pipe:read("*a")
pipe:close()
assert(output:find("usage: rex_goto.py", 1, true), "the launcher runs the script: " .. output)
local listing = io.popen("ls " .. quote(cache) .. "/rex-goto/*")
local cached = listing:read("*a")
listing:close()
for _, name in ipairs({ "rex_goto.py" }) do
  assert(cached:find(name, 1, true), "the launcher caches " .. name)
end
os.execute("rm -rf " .. quote(cache))

rex_goto.setup({ root = checkout })
local action = assert(defined.rex_goto, "setup defines the rex_goto action")
assert(not pcall(action.run, {}), "fails without a focused pane")
action.run(ctx)
local layer = assert(layers[1], "the action opens a layer")
assert(layer.focus, "the layer takes focus")
same({ unpack(layer.layout.block.options.command, 7) }, { "--client", "client:c", "session:a", "block:b" })

rex_goto.setup({ root = checkout, action = "find" })
assert(defined.find, "action renames the action")

print("ok")
