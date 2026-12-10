-- This software is copyright Kong Inc. and its licensors.
-- Use of the software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]

-- Stands in for a second authentication plugin in a logical-OR chain, such as
-- openid-connect after key-auth fell back to its anonymous consumer.
local ReAuthenticate = {
  VERSION  = "0.1.0",
  PRIORITY = 1000, -- after key-auth (1250), before acl (950)
}


function ReAuthenticate:access(conf)
  local consumer, err = kong.db.consumers:select_by_username(conf.consumer)
  if not consumer then
    kong.log.err("re-authenticate: cannot load consumer ", conf.consumer, ": ",
                 err or "not found")
    return kong.response.exit(500, { message = "consumer not found" })
  end

  local credential
  if conf.with_credential then
    credential = {
      id          = "00000000-0000-0000-0000-000000000001",
      consumer_id = consumer.id,
    }
  end

  kong.client.authenticate(consumer, credential)
end


return ReAuthenticate
