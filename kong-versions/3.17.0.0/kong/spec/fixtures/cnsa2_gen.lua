-- This software is copyright Kong Inc. and its licensors.
-- Use of the software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]

-- Writes the CNSA 2.0 test PKI into the directory arg[1].
-- spec/fixtures/pqc_tls.lua runs it with `resty`. CI has no OpenSSL 3.5
-- command line, but lua-resty-openssl uses the OpenSSL of the build.

local pkey = require "resty.openssl.pkey"
local x509 = require "resty.openssl.x509"
local name = require "resty.openssl.x509.name"
local extension = require "resty.openssl.x509.extension"
local bn = require "resty.openssl.bn"
local rand = require "resty.openssl.rand"

local dir = assert(arg[1], "usage: cnsa2_gen.lua <dir>")

local KEYS = {
  mldsa87 = { type = "ML-DSA-87" },
  mldsa65 = { type = "ML-DSA-65" },
  p384 = { type = "EC", curve = "secp384r1" },
  rsa3072 = { type = "RSA", bits = 3072 },
}

local made = {}

local function write(file, data)
  local f = assert(io.open(dir .. "/" .. file, "w"))
  assert(f:write(data))
  f:close()
end

local function issue(id, alg, cn, issuer, exts)
  local key = assert(pkey.new(KEYS[alg]))
  local subject = assert(name.new():add("O", "Kong Testing"):add("CN", cn))
  local now = ngx.time()

  local crt = assert(x509.new())
  assert(crt:set_version(3))
  assert(crt:set_serial_number(assert(bn.from_binary(assert(rand.bytes(8))))))
  assert(crt:set_subject_name(subject))
  assert(crt:set_issuer_name(issuer and made[issuer].crt:get_subject_name() or subject))
  assert(crt:set_not_before(now - 86400))
  assert(crt:set_not_after(now + 86400 * 36500))
  assert(crt:set_pubkey(key))
  for _, ext in ipairs(exts) do
    assert(crt:add_extension(assert(extension.new(ext[1], ext[2]))))
  end
  assert(crt:sign(issuer and made[issuer].key or key))

  made[id] = { key = key, crt = crt }
  write(id .. ".key", assert(key:to_PEM("private")))
  write(id .. ".crt", assert(crt:to_PEM()))
end

local CA = {
  { "basicConstraints", "critical,CA:TRUE" },
  { "keyUsage", "critical,keyCertSign,cRLSign" },
}

local function leaf(usage)
  return {
    { "basicConstraints", "critical,CA:FALSE" },
    { "keyUsage", "critical,digitalSignature" },
    { "extendedKeyUsage", usage },
    { "subjectAltName", "DNS:localhost,IP:127.0.0.1" },
  }
end

issue("ca", "mldsa87", "CNSA Test Root", nil, CA)
issue("rogue_ca", "mldsa87", "Rogue Test Root", nil, CA)
issue("classic_ca", "p384", "Classical Test Root", nil, CA)
issue("ica", "p384", "ECDSA Intermediate", "ca", CA)

for _, s in ipairs({
  { "server", "mldsa87", "ca" },
  { "server_ec", "p384", "ca" },
  { "server_rsa3072", "rsa3072", "ca" },
  { "server_mldsa65", "mldsa65", "ca" },
  { "server_via", "mldsa87", "ica" },
  { "server_rogue", "mldsa87", "rogue_ca" },
}) do
  issue(s[1], s[2], "localhost", s[3], leaf("serverAuth"))
end

for _, c in ipairs({
  { "client", "mldsa87", "ca" },
  { "client_mldsa65", "mldsa65", "ca" },
  { "client_ec", "p384", "ca" },
  { "client_via", "mldsa87", "ica" },
  { "client_rogue", "mldsa87", "rogue_ca" },
  { "client_classic", "p384", "classic_ca" },
}) do
  issue(c[1], c[2], "client", c[3], leaf("clientAuth"))
end

-- A leaf under the ECDSA intermediate, sent with its chain.
local ica = assert(made.ica.crt:to_PEM())
write("server_via_chain.crt", assert(made.server_via.crt:to_PEM()) .. ica)
write("client_via_chain.crt", assert(made.client_via.crt:to_PEM()) .. ica)
