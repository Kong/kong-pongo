-- This software is copyright Kong Inc. and its licensors.
-- Use of the software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]


local throttle = require("kong.clustering.services.sync.throttle")

local HOLD_KEY = "sync-slot-holder:hold"

local try_acquire = throttle._try_acquire

-- While the hold flag is set, every slot of every worker looks taken.
function throttle:_try_acquire()
  if ngx.shared.kong:get(HOLD_KEY) then
    return nil
  end

  return try_acquire(self)
end


return {
  PRIORITY = 1,
  VERSION = "1.0.0",
}
