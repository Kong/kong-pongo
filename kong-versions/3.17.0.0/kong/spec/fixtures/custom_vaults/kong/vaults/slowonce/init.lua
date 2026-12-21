-- This software is copyright Kong Inc. and its licensors.
-- Use of the software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]

local pl_path = require "pl.path"


-- The first resolve yields after it sets a worker-local latch. With `latency`,
-- concurrent resolves return immediately, to model two independent iterator
-- builds. With `release_file`, every resolve waits for the file: Kong caches
-- the resolved value in the node-wide `kong_secrets` dict, so a resolve that
-- completed before the release would let the other workers skip the vault
-- instead of blocking their iterator builds.
local slowonce = {
  VERSION = "1.0.0",
}


local blocked = false


function slowonce.init()
end


function slowonce.get(conf, resource, version)
  local latency = tonumber(conf.latency) or 0

  if conf.release_file then
    local first = not blocked
    blocked = true

    if first then
      ngx.log(ngx.NOTICE, "slowonce: first resolve started blocking")
    else
      ngx.log(ngx.NOTICE, "slowonce: additional resolve started blocking")
    end

    local path = ngx.config.prefix() .. "/" .. conf.release_file
    local deadline = ngx.now() + (tonumber(conf.timeout) or 30)
    while not pl_path.isfile(path) do
      if ngx.now() >= deadline then
        return nil, "timed out waiting for " .. path
      end
      if ngx.worker.exiting() then
        return nil, "worker stopped before release"
      end
      ngx.sleep(0.05)
    end

    if first then
      ngx.log(ngx.NOTICE, "slowonce: first resolve resumed")
    else
      ngx.log(ngx.NOTICE, "slowonce: additional resolve resumed")
    end

  elseif latency > 0 and not blocked then
    -- Set the latch before yielding so a concurrent resolver skips the sleep.
    blocked = true
    ngx.log(ngx.NOTICE, "slowonce: first resolve started blocking")
    ngx.sleep(latency)
    ngx.log(ngx.NOTICE, "slowonce: first resolve resumed")

  elseif blocked then
    ngx.log(ngx.NOTICE, "slowonce: later resolve completed without blocking")
  end

  return conf.default_value or "resolved"
end


return slowonce
