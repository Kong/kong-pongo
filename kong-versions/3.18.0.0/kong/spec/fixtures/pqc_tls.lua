-- This software is copyright Kong Inc. and its licensors.
-- Use of the software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]

-- Test tools for the post-quantum and CNSA 2.0 TLS specs (KAG-11063).
--
-- The specs must control each part of a TLS handshake: the groups and the
-- key share, the cipher suites, the signature algorithms, the protocol and the
-- client certificate. The test process (resty) cannot set these per
-- connection, and CI has no OpenSSL 3.5 command line. So nginx itself is the
-- TLS client: a fixture server in the Kong nginx forwards each location to Kong
-- over TLS, with the client settings of that location. A refused handshake
-- shows as HTTP 502 from the fixture.
--
-- Loading this module writes the certificates into spec/fixtures/cnsa2 (see
-- spec/fixtures/cnsa2_gen.lua), once per checkout.

local helpers = require "spec.helpers"
local cjson = require "cjson"
local pl_path = require "pl.path"
local pl_file = require "pl.file"
local x509 = require "resty.openssl.x509"
local luassert = require "luassert"


local _M = {}


_M.DIR = pl_path.abspath("spec/fixtures/cnsa2") .. "/"

_M.MLDSA87_CIPHER = "TLS_AES_256_GCM_SHA384"

-- $ssl_sigalgs names a signature scheme by its TLS code point.
_M.SIGALG_CODES = { mldsa87 = "0x0906", mldsa65 = "0x0905", mldsa44 = "0x0904" }

-- The proxy TLS port of these specs. It is not the 9443 of kong_tests.conf, so
-- that the specs do not depend on what else runs on the host.
_M.PROXY_SSL_PORT = 16943
_M.PROXY_LISTEN = "0.0.0.0:9000, 0.0.0.0:" .. _M.PROXY_SSL_PORT .. " ssl"

-- bin/busted turns KONG_TEST_FIPS into KONG_FIPS. The FIPS test runs start
-- Kong with `fips = on`, and the test clients and backends run in the nginx
-- of Kong, so no part of a handshake has an X25519 or X448 group.
_M.FIPS = os.getenv("KONG_FIPS") == "on"


local FIPS_GROUP = { x25519 = "P-256", x448 = "P-384" }


-- The form of a group list for this run. A FIPS run replaces X25519 with
-- P-256 and X448 with P-384, and drops a group that the list then repeats.
-- The hybrid groups stay: the FIPS provider implements them.
function _M.groups(list)
  if not _M.FIPS or type(list) ~= "string" then
    return list
  end

  local out, seen = {}, {}
  local pending_sep

  for sep, token in ("" .. list):gmatch("([:/]?)([^:/]+)") do
    local prefix, name = token:match("^([%*%?%-]*)(.*)$")
    name = FIPS_GROUP[name:lower()] or name

    if seen[name:lower()] then
      -- Keep a tuple boundary for the next group.
      if sep == "/" then
        pending_sep = "/"
      end

    else
      seen[name:lower()] = true
      if #out == 0 then
        sep = ""
      elseif pending_sep then
        sep = pending_sep
      end
      pending_sep = nil
      out[#out + 1] = sep .. prefix .. name
    end
  end

  return table.concat(out)
end


-- The form of a group list that `$ssl_curves` gives in this run: the groups
-- of groups(), with the OpenSSL names of the NIST curves.
function _M.offered(list)
  local NIST = { ["p-256"] = "prime256v1", ["p-384"] = "secp384r1" }
  local mapped = _M.groups(list)

  if not _M.FIPS or type(mapped) ~= "string" then
    return mapped
  end

  return (mapped:gsub("[^:/]+", function(name)
    return NIST[name:lower()] or name
  end))
end


-- The name that `$ssl_curve` gives a group in this run.
function _M.curve(name)
  if _M.FIPS and type(name) == "string" and FIPS_GROUP[name:lower()] then
    return ({ x25519 = "prime256v1", x448 = "secp384r1" })[name:lower()]
  end

  return name
end


-- The groups of the OpenSSL 3.5 default list, without the pure ML-KEM groups.
_M.CLASSICAL = _M.groups("X25519:P-256:P-384")

_M.TEMPLATE = "spec/fixtures/custom_nginx.template"
_M.ADMIN_SSL_PORT = 9444
_M.ADMIN_LISTEN = "127.0.0.1:9001, 127.0.0.1:" .. _M.ADMIN_SSL_PORT .. " ssl"


function _M.path(name)
  return _M.DIR .. name
end


function _M.read(name)
  return assert(pl_file.read(_M.DIR .. name))
end


-- Writes the certificates when the directory does not exist yet. The writer
-- runs in its own process with the default provider only: on a FIPS build the
-- FIPS provider cannot make ML-DSA keys, and the test process keeps its own
-- provider state. A rename makes the directory appear complete or not at all.
function _M.ensure()
  local dir = _M.DIR:sub(1, -2)
  if pl_path.exists(dir) then
    return true
  end

  local tmp = dir .. ".tmp." .. ngx.worker.pid() .. "." .. math.random(1e9)
  assert(pl_path.mkdir(tmp))
  local cnf = tmp .. "/openssl.cnf"
  assert(pl_file.write(cnf, "openssl_conf = c\n[c]\nproviders = p\n" ..
                            "[p]\ndefault = d\n[d]\nactivate = 1\n"))

  local ok = os.execute("OPENSSL_CONF=" .. cnf .. " resty spec/fixtures/cnsa2_gen.lua "
                        .. tmp .. " >/dev/null 2>&1")
  os.remove(cnf)

  if (ok == 0 or ok == true) and os.rename(tmp, dir) then
    return true
  end

  -- Another process won the rename, or the build cannot make the keys.
  os.execute("rm -rf " .. tmp)
  return pl_path.exists(dir)
end


-- These specs need ML-DSA and ML-KEM in the OpenSSL of the build. A build
-- without them reports them as pending.
function _M.supported()
  local ok, res = pcall(function()
    local crt = assert(x509.new(_M.read("server.crt")))
    return assert(crt:get_pubkey()):get_key_type() ~= nil
  end)

  return ok and res == true
       and require("kong.tls.pqc").openssl_offers_pqc()
end


local function directives(lines, opts)
  if opts.protocols then
    lines[#lines + 1] = "proxy_ssl_protocols " .. opts.protocols .. ";"
  end

  if opts.ciphers then
    lines[#lines + 1] = "proxy_ssl_ciphers " .. opts.ciphers .. ";"
  end

  -- Always set a conf command: else the location takes the upstream commands
  -- that Kong renders in the http or stream block.
  lines[#lines + 1] = "proxy_ssl_conf_command Groups "
                      .. _M.groups(opts.groups or "X25519MLKEM768:X25519") .. ";"

  if opts.ciphersuites then
    lines[#lines + 1] = "proxy_ssl_conf_command Ciphersuites "
                        .. opts.ciphersuites .. ";"
  end

  if opts.sigalgs then
    lines[#lines + 1] = "proxy_ssl_conf_command SignatureAlgorithms "
                        .. opts.sigalgs .. ";"
  end

  if opts.cert then
    lines[#lines + 1] = "proxy_ssl_certificate " .. _M.path(opts.cert .. ".crt") .. ";"
    lines[#lines + 1] = "proxy_ssl_certificate_key " .. _M.path(opts.key or opts.cert .. ".key") .. ";"
  end

  lines[#lines + 1] = "proxy_ssl_server_name on;"
  lines[#lines + 1] = "proxy_ssl_name " .. (opts.sni or "localhost") .. ";"
  lines[#lines + 1] = "proxy_ssl_verify off;"
  lines[#lines + 1] = "proxy_ssl_session_reuse off;"
end


-- An http server that listens on `port` in the clear. For each entry of
-- `clients`, `GET /<name>/` opens a new TLS connection to
-- `127.0.0.1:<target><path>` (default: the proxy TLS port and `/echo`)
-- with these settings:
--   target, path, protocols, ciphers (TLS 1.2), groups (the first group gets
--   the key share), ciphersuites, sigalgs, cert (a fixture name), sni.
function _M.client_server(port, clients)
  local out = { "server {", "    listen 127.0.0.1:" .. port .. ";" }

  for name, opts in pairs(clients) do
    local lines = {}
    lines[#lines + 1] = "location = /" .. name .. "/ {"
    lines[#lines + 1] = "proxy_pass https://127.0.0.1:" .. (opts.target or _M.PROXY_SSL_PORT)
                        .. (opts.path or "/echo") .. ";"
    lines[#lines + 1] = "proxy_set_header Host " .. (opts.sni or "localhost") .. ";"
    directives(lines, opts)
    lines[#lines + 1] = "}"

    out[#out + 1] = "    " .. table.concat(lines, "\n        ")
  end

  out[#out + 1] = "}"
  return table.concat(out, "\n")
end


-- A stream server that listens on `port` in the clear and forwards to the
-- Kong TLS listener `target` with the client settings `opts`.
function _M.stream_client(port, target, opts)
  local lines = {
    "server {",
    "listen 127.0.0.1:" .. port .. ";",
    "proxy_pass 127.0.0.1:" .. target .. ";",
    "proxy_ssl on;",
  }
  directives(lines, opts)
  lines[#lines + 1] = "}"
  return table.concat(lines, "\n    ")
end


-- A TLS backend on `port`. It answers with what it negotiated and with what
-- the client (Kong) offered in its ClientHello, separated by "|":
-- protocol, cipher, group, offered groups, offered ciphers, offered signature
-- algorithms. Settings: cert (a fixture name, default "server"), protocols,
-- groups, ciphersuites, ciphers (TLS 1.2), extra (more directives).
function _M.backend_server(port, opts)
  opts = opts or {}
  local cert = opts.cert or "server"
  local lines = {
    "server {",
    "listen 127.0.0.1:" .. port .. " ssl;",
    "ssl_certificate " .. _M.path((opts.chain or cert) .. ".crt") .. ";",
    "ssl_certificate_key " .. _M.path(cert .. ".key") .. ";",
    "ssl_protocols " .. (opts.protocols or "TLSv1.3") .. ";",
    "ssl_ecdh_curve " .. _M.groups(opts.groups or "MLKEM1024:X25519MLKEM768:X25519") .. ";",
    "ssl_session_tickets off;",
    "ssl_session_cache off;",
  }

  if opts.ciphersuites then
    lines[#lines + 1] = "ssl_conf_command Ciphersuites " .. opts.ciphersuites .. ";"
  end

  if opts.ciphers then
    lines[#lines + 1] = "ssl_ciphers " .. opts.ciphers .. ";"
  end

  for _, line in ipairs(opts.extra or {}) do
    lines[#lines + 1] = line
  end

  lines[#lines + 1] = "keepalive_requests 0;"
  lines[#lines + 1] = 'location / { return 200 "$ssl_protocol|$ssl_cipher|'
                      .. '$ssl_curve|$ssl_curves|$ssl_ciphers|$ssl_sigalgs"; }'
  lines[#lines + 1] = "}"

  return table.concat(lines, "\n    ")
end


-- Parses the answer of backend_server().
function _M.parse_backend(body)
  local protocol, cipher, curve, curves, ciphers, sigalgs =
    body:match("^([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)|([^|]*)$")

  return {
    protocol = protocol, cipher = cipher, curve = curve,
    curves = curves, ciphers = ciphers, sigalgs = sigalgs,
  }
end


-- The access phase code of a pre-function plugin that answers with the TLS
-- parameters of the downstream session. Needs `untrusted_lua = on`.
_M.ECHO = [[
  return kong.response.exit(200, {
    protocol = ngx.var.ssl_protocol,
    cipher = ngx.var.ssl_cipher,
    curve = ngx.var.ssl_curve,
    sigalg = ngx.var.ssl_sigalg,
    client_verify = ngx.var.ssl_client_verify,
  })
]]


-- Sends `GET /<name>/` to the client server on `port`. Returns the status and
-- the body; a JSON body is decoded.
function _M.get(port, name)
  local client = helpers.http_client("127.0.0.1", port, 20000)
  local res = assert(client:send({ method = "GET", path = "/" .. name .. "/" }))
  local body = res:read_body()
  client:close()

  local ok, json = pcall(cjson.decode, body)
  return res.status, ok and json or body
end


-- Sends `data` to the stream client on `port`. Returns the answer, or nil when
-- the connection closes first.
function _M.stream(port, data)
  local sock = ngx.socket.tcp()
  sock:settimeout(10000)
  assert(sock:connect("127.0.0.1", port))
  assert(sock:send(data))
  local res = sock:receive("*a")
  sock:close()

  if res == "" then
    return nil
  end

  return res
end


-- The number of entries in a file-log file.
function _M.log_count(path)
  local n = 0
  for _ in (pl_file.read(path) or ""):gmatch("[^\n]+") do
    n = n + 1
  end
  return n
end


-- The last JSON entry of a file-log file, once it has more than `count`
-- entries.
function _M.last_log_entry(path, count)
  local entry

  luassert
    .with_timeout(10)
    .ignore_exceptions(true)
    .eventually(function()
      local data = assert(pl_file.read(path))
      local last
      local n = 0
      for line in data:gmatch("[^\n]+") do
        last = line
        n = n + 1
      end
      assert(n > (count or 0), "no new log entry")
      entry = cjson.decode(last)
    end)
    .has_no_error("the log file has an entry")

  return entry
end


-- A new table with the fields of each argument. A later argument wins. The
-- group lists take the form of this run (see groups()).
function _M.merge(...)
  local out = {}
  for i = 1, select("#", ...) do
    for k, v in pairs(select(i, ...) or {}) do
      if type(v) == "string" and (k:find("curve", 1, true)) then
        v = _M.groups(v)

      elseif type(v) == "string" and k:find("conf_command", 1, true) then
        local name, value = v:match("^%s*(%S+)%s+(.-)%s*$")
        if name and (name:lower() == "groups" or name:lower() == "curves") then
          v = name .. " " .. _M.groups(value)
        end
      end

      out[k] = v
    end
  end
  return out
end


-- A route on `path` where the `handler` plugin (default: pre-function)
-- answers with ECHO.
function _M.insert_echo(bp, path, handler)
  local route = bp.routes:insert({ paths = { path } })
  bp.plugins:insert({
    name = handler or "pre-function",
    route = { id = route.id },
    config = { access = { _M.ECHO } },
  })
  return route
end


-- A service and the route `/up/<name>` for each backend_server() of
-- `backends` (name -> opts with `port`). Returns the http mocks.
function _M.insert_backends(bp, backends)
  local mocks = {}
  for name, backend in pairs(backends) do
    local service = bp.services:insert({
      name = "up-" .. name, protocol = "https", host = "127.0.0.1",
      port = backend.port,
    })
    bp.routes:insert({ service = service, paths = { "/up/" .. name } })
    mocks["pqc_backend_" .. name] = _M.backend_server(backend.port, backend)
  end
  return mocks
end


-- A stream server on `port` in the clear that answers with `message`.
function _M.stream_echo(port, message)
  return "server { listen 127.0.0.1:" .. port .. "; return \""
         .. message:gsub("\n", "\\n") .. "\"; }"
end


-- Sends `GET /up/<name>` to the Kong proxy. Returns the status, and the parsed
-- backend answer on 200 or else the body.
function _M.upstream(name)
  local client = helpers.proxy_client()
  local res = assert(client:get("/up/" .. name))
  local body = res:read_body()
  client:close()
  return res.status, res.status == 200 and _M.parse_backend(body) or body
end


-- Sends an Admin API request with a JSON body. Returns the status and the body.
function _M.admin(method, path, body)
  local client = helpers.admin_client()
  local res = assert(client:send({
    method = method, path = path, body = body,
    headers = { ["Content-Type"] = "application/json" },
  }))
  local raw = res:read_body()
  client:close()
  return res.status, raw
end


-- Runs each case of `cases` (name -> expected) through `fetch`: a client
-- server port for get(), or a function like upstream(). A number expects that
-- status. A table expects 200 and these fields in the answer.
function _M.check(fetch, cases)
  if type(fetch) == "number" then
    local port = fetch
    fetch = function(name) return _M.get(port, name) end
  end

  for name, want in pairs(cases) do
    local status, res = fetch(name)
    if type(want) == "number" then
      luassert.equal(want, status, name)
    else
      luassert.equal(200, status, name)
      for field, value in pairs(want) do
        if field == "curve" then
          value = _M.curve(value)
        elseif field == "curves" then
          value = _M.offered(value)
        end
        luassert.equal(value, res[field], name .. " " .. field)
      end
    end
  end
end


_M.ensure()


return _M
