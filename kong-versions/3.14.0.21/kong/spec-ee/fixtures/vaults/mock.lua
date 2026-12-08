-- This software is copyright Kong Inc. and its licensors.
-- Use of the software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]


-- using the full path so that we don't have to modify package.path in
-- this context
local test_vault = require "spec.fixtures.custom_vaults.kong.vaults.test"
local cjson = require "cjson"
local assert = require("luassert")
local http = require "resty.luasocket.http"
local deepcopy = require "pl.tablex".deepcopy
local fmt = string.format


-- HCV dependencies
local hcv = require "kong.vaults.hcv"


-- Conjur dependencies
local conjur = require "kong.vaults.conjur"
local conjur_authn = require "kong.vaults.conjur.authn"

local _M = {}

--- A vault test harness is a driver for vault backends, which implements
--- all the necessary glue for initializing a vault backend and performing
--- secret read/write operations.
---
--- All functions defined here are called as "methods" (e.g. harness:fn()), so
--- it is permitted to keep state on the harness object (self).
---
--- Every backend here runs inside the CI job, so these tests need no
--- external credentials. The AWS, Azure and GCP vaults are covered by unit
--- tests with stubbed clients: spec-ee/01-unit/00-kong/{29,30,31}-*_vault_spec.lua.
---
---@class harness
---
---@field name string
---
--- this table is passed directly to kong.db.vaults:insert()
---@field config table
---
--- create_secret() is called once per test run for a given secret
---@field create_secret fun(self: harness, secret: string, value: string, opts?: table)
---
--- update_secret() may be called more than once per test run for a given secret
---@field update_secret fun(self: harness, secret: string, value: string, opts?: table)
----
--- delete_secret() may be called more than once per test run for a given secret
---@field delete_secret fun(self: harness, secret: string)
---
--- setup() is called before kong is started and before any DB entities
--- have been created and is best used for things like validating backend
--- credentials and establishing a connection to a backend
---@field setup? fun(self: harness)
---
--- teardown() is exactly what you'd expect
---@field teardown? fun(self: harness)
---
--- fixtures() output is passed directly to `helpers.start_kong()`
---@field fixtures? fun(self: harness):table|nil
---
local function noop(...) end

local harness = {}
harness.setup = noop
harness.teardown = noop
harness.fixtures = noop

local harness_mt = {
  __index = function(self, key)
    return harness[key]
  end,
}

---@type harness[]
local VAULTS = {
  {
    name = "test",

    config = {
      default_value = "DEFAULT",
      default_value_ttl = 1,
    },

    create_secret = function(self, _, value)
      -- Currently, create_secret is called _before_ starting Kong.
      --
      -- This means our backend won't be available yet because it is
      -- piggy-backing on Kong as an HTTP mock fixture.
      --
      -- We can, however, inject a default value into our configuration.
      -- The test vault implementation uses the defaults just once, so that
      -- secrets can be loaded during startup.
      self.config.default_value = cjson.encode({secret = value})
    end,

    update_secret = function(_, secret, value, opts)
      return test_vault.client.put(secret, cjson.encode({secret = value}), opts)
    end,

    delete_secret = function(_, secret)
      return test_vault.client.delete(secret)
    end,

    fixtures = function()
      return {
        http_mock = {
          test_vault = test_vault.http_mock,
        }
      }
    end,
  },

  -- hashi vault
  {
    name = "hcv",

    config = {
      token = "vault-plaintext-root-token",
      host = "localhost",
      port = 8200,
      kv = "v2",
    },

    create_secret = function(self, ...)
      return self:update_secret(...)
    end,

    update_secret = function(self, secret, value, _)
      local _, err = hcv._request(
        self.config,
        secret,
        nil,
        {
          method = "POST",
          body = cjson.encode({data = { secret = value }})
        })
      assert.is_nil(err)
    end,

    delete_secret = function(self, secret)
      local _, err = hcv._request(
        self.config,
        secret,
        nil,
        {
          method = "DELETE",
        })
      assert.is_nil(err)
    end
  },

  -- conjur vault
  {
    name = "conjur",

    config = {
      endpoint_url = "http://localhost:8300",
      account = assert(os.getenv("CONJUR_TEST_ACCOUNT")),
      login = "host/BotApp/myDemoApp",
      api_key = assert(os.getenv("CONJUR_TEST_API_KEY"))
    },

    admin_config = {
      endpoint_url = "http://localhost:8300",
      account = assert(os.getenv("CONJUR_TEST_ACCOUNT")),
      login = "admin",
      api_key = assert(os.getenv("CONJUR_ADMIN_API_KEY"))
    },

    secret_prefix = "BotApp/",

    create_secret = function(self, secret, value, ...)
      local token, err = conjur_authn.vault_token_exchange(self.admin_config)
      assert.is_nil(err)
      local secret_name = secret:match("^BotApp/(.+)")
      local req_opts = {
        method = "PATCH",
        headers = {
          ["Authorization"] = "Token token=\"" .. token .. "\"",
        },
        body = fmt([[- !policy
  id: BotApp
  body:
  - !variable %s
  - !permit
    # Give permissions to the non-human identity to fetch the secret.
    role: !host myDemoApp
    privileges: [read, update, execute]
    resource:
      - !variable %s]], secret_name, secret_name)
      }
      local client, err = http.new()
      assert.is_not_nil(client, err)
      local url = fmt("%s/policies/%s/policy/root", self.admin_config.endpoint_url, self.admin_config.account)
      local res, err = client:request_uri(url, req_opts)
      assert.is_nil(err)
      assert.same(201, res.status)
      return self:update_secret(secret, value, ...)
    end,

    update_secret = function(self, secret, value, _)
      local token, err = conjur_authn.vault_token_exchange(self.admin_config)
      assert.is_nil(err)
      local req_opts = {
        method = "POST",
        headers = {
          ["Authorization"] = "Token token=\"" .. token .. "\"",
        },
        body = cjson.encode({secret = value})
      }
      local client, err = http.new()
      assert.is_not_nil(client, err)
      local res, err = client:request_uri(conjur._get_secret_url(self.admin_config, secret), req_opts)
      assert.is_nil(err)
      assert.same(201, res.status)
    end,

    delete_secret = function(self, secret)
      local token, err = conjur_authn.vault_token_exchange(self.admin_config)
      assert.is_nil(err)
      local req_opts = {
        method = "PATCH",
        headers = {
          ["Authorization"] = "Token token=\"" .. token .. "\"",
        },
        body = fmt([[- !delete
  record: !variable %s]], secret)
      }
      local client, err = http.new()
      assert.is_not_nil(client, err)
      local url = fmt("%s/policies/%s/policy/root", self.admin_config.endpoint_url, self.admin_config.account)
      local res, err = client:request_uri(url, req_opts)
      assert.is_nil(err)
      assert.same(201, res.status)
    end
  }
}

for i = 1, #VAULTS do
  setmetatable(VAULTS[i], harness_mt)
end

_M.get_vaults = function()
  return deepcopy(VAULTS)
end

_M.get_vault = function(name)
  for _, vault in ipairs(VAULTS) do
    if vault.name == name then
      return deepcopy(vault)
    end
  end

  error("Vault '" .. name .. "' not found")
end

return _M
