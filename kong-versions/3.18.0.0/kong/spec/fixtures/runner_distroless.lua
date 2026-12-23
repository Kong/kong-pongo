-- This software is copyright Kong Inc. and its licensors.
-- Use of the software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]

setmetatable(_G, nil)

local pl_utils = require "pl.utils"
local process = require "kong.cmd.utils.process"
local inject_confs = require "kong.cmd.utils.inject_confs"

-- Apply the simulation after configuration setup to target the entrypoint launch.
local io_open = io.open
local compile_confs = inject_confs.compile_confs
inject_confs.compile_confs = function(...)
  local confs = compile_confs(...)
  rawset(io, "open", function(path, ...)
    if path == "/bin/sh" then
      return nil
    end
    return io_open(path, ...)
  end)

  pl_utils.execute = function()
    error("the distroless launch path must not call pl_utils.execute")
  end

  return confs
end

local exec = process.exec
process.exec = function(file, argv)
  assert(file == "resty")
  assert(argv[1] == "resty")
  io.stdout:write("distroless exec\n")
  io.stdout:flush()
  return exec(file, argv)
end

assert(loadfile("./bin/kong"))()
