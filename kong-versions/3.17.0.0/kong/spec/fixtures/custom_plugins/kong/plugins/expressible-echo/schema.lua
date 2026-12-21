-- This software is copyright Kong Inc. and its licensors.
-- Use of the software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]


return {
  name = "expressible-echo",
  cloneable = true,
  fields = {
    {
      config = {
        type = "record",
        fields = {
          {
            message = {
              type = "string",
              required = true,
              default = "static-value",
              expressible = true
            }
          },
          {
            tier = {
              type = "string",
              required = true,
              default = "silver",
              one_of = { "gold", "silver" },
              expressible = true
            }
          },
          {
            code = {
              type = "string",
              required = true,
              default = "UNKNOWN",
              match = "^%u+$",
              expressible = true
            }
          },
          {
            -- The compat tests in spec/01-unit/19-hybrid/03-compat_spec.lua
            -- use this field as one that becomes expressible in a later
            -- version. This schema is the CP side of those tests, so the
            -- field is expressible here.
            lucky_number = {
              type = "number",
              required = true,
              default = 42,
              expressible = true
            }
          },
        },
      },
    },
  },
}
