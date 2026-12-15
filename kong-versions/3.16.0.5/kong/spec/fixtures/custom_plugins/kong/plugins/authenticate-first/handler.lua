-- This software is copyright Kong Inc. and its licensors.
-- Use of the software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]

-- Binds a Consumer without a credential before the authentication plugins that
-- run at a lower priority, so a later anonymous fallback has groups to clear.
local AuthenticateFirst = {
  VERSION  = "0.1.0",
  PRIORITY = 1800,
}


function AuthenticateFirst:access(conf)
  local consumer, err = kong.db.consumers:select_by_username(conf.consumer)
  if not consumer then
    kong.log.err("authenticate-first: cannot load consumer ", conf.consumer, ": ",
                 err or "not found")
    return kong.response.exit(500, { message = "consumer not found" })
  end

  kong.client.authenticate(consumer)
end


return AuthenticateFirst
