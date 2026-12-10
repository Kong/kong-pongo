-- This software is copyright Kong Inc. and its licensors.
-- Use of the software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]

-- A fixture that binds an identity the way an older third-party plugin may:
-- it assigns the context fields directly and never calls the PDK. It proves
-- the consumer consistency check follows the context, not a PDK entry point.
--
-- It only acts when the request carries the `x-fixture-consumer` header, and
-- the header names a Consumer username that exists. Two optional headers
-- change what it does after binding, so a spec can reproduce the states that
-- the check has to tolerate or preserve:
--
--   x-fixture-clear-credential: drop the credential, keep the Consumer. A
--     plugin that clears the credential must not arm the check.
--   x-fixture-exit: answer the request with its own 401 and a
--     `WWW-Authenticate` header, after binding. The consistency check must
--     keep that response instead of replacing it with a 403.

local kong = kong


return {
  PRIORITY = 1200,
  VERSION = "1.0.0",

  access = function()
    local username = kong.request.get_header("x-fixture-consumer")
    if not username then
      return
    end

    local consumer = kong.db.consumers:select_by_username(username)
    if not consumer then
      return
    end

    -- The whole point of the fixture: a direct write, no PDK call.
    ngx.ctx.authenticated_consumer = consumer
    ngx.ctx.authenticated_credential = {
      id = "fixture-credential-" .. consumer.id,
    }

    if kong.request.get_header("x-fixture-clear-credential") then
      ngx.ctx.authenticated_credential = nil
    end

    if kong.request.get_header("x-fixture-exit") then
      return kong.response.exit(401,
        { message = "the plugin's own rejection" },
        { ["WWW-Authenticate"] = 'Probe realm="own"' })
    end

    -- Bind a second Consumer and then crash, so the request ends with a 500
    -- that carries a resolved identity. The check must not report a conflict
    -- for a request that already failed.
    if kong.request.get_header("x-fixture-raise") then
      error("fixture crash after binding a Consumer")
    end
  end,
}
