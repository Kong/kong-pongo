-- This software is copyright Kong Inc. and its licensors.
-- Use of the software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]


local HOLD_KEY = "sync-slot-holder:hold"
-- The TTL ends the hold if a test forgets to release it.
local HOLD_TTL = 120


-- Every worker reads the flag from the shared dict, because the Admin API
-- reaches one worker only.
return {
  ["/sync-slot-holder"] = {
    PUT = function()
      assert(ngx.shared.kong:set(HOLD_KEY, true, HOLD_TTL))

      return kong.response.exit(204)
    end,

    DELETE = function()
      ngx.shared.kong:delete(HOLD_KEY)

      return kong.response.exit(204)
    end,
  },
}
