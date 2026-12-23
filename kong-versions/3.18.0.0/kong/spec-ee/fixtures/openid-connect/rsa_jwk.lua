-- This software is copyright Kong Inc. and its licensors.
-- Use of the software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]

local cjson = require "cjson.safe"

-- RSA-2048 key pair simulating Keycloak's signing key (RS256 with kid).
local signing_key = {
  kty = "RSA",
  alg = "RS256",
  kid = "Le_uhxiylkaRlqp2i8xhpTqXCJVwvCx47bAg7KYIWYE",
  use = "sig",
  n   = "40XKVZNFI2rPhfFcTB8-3SjsMFzNXW7Paes6xfUQ0suo8TG6JIQBVSo06HqZrnPvty4T0rdT1tGM2pzKfZfyQEwscPEDn7L_g0uKcmOYkGUVUK-1XR4X3OFgucLqfw-5ybXDzbPChfprcxdAS0aiTIliHDMAwVPfxrF9iTwUtdTXxK3tyFlEUmKLr7DCmY6bc7hRro-nMpxP8pZG5y_tx0eYVslcS-fTUmkPvupwQwj10ipXYZdjHhqWwd_wPmpWnA42Kp2KHiwQ0ijZvNOvKpNCfeheyiUFi9_eQBHCo0Yt8ddvdoMBsUMyGOKEp9K2nIQyDOUbumEkc7jmb0CUEw",
  e   = "AQAB",
  d   = "x0l8SZuwpYTUYhQppcpEOnPW3_WQUtyG3c7Zo5nn3Z-eDZlYKwrhjEdNS4mt1s5spgiuczg0OQtY4p1X5ddmIkFpOsPsNI4mBYAo73Mr5XntvenFM9jefd3XDiy_qRkmBZzwDCETcp4KuEnsI9XVHR3evPFwORYOBFHAzaS0WFeaoI3toOfZ2gHXHg54yswymJotOxAMoqgk7GUcv0F4d8MyEu95GFp9NeGZA1BTsmNogAHR5WfvrDAwQEAf8WpYa7ihQbP2ViZlZ9zg1-ZQBwxSiktL2kE083hKKgtxfDbXop9pxP15tp_8dfysQJa_TfDnXXviwGtYZeC2L9kjiQ",
  p   = "9ateOx8okTBeuC6-Vn1UxvgywJmHjisNw6xCdaw6G3SBdawazo907etSNnIiTau2fIH5lzdjdy4lb8A5Hj0x_P-d3rOlAW8CLdh9x1ZvVSPI3Xi96CCM9K9FbWe8pcXBQ95k6TCBuhyuUwmdhCM4Dot8zabFpZgvmcWiFUgGpNc",
  q   = "7NRhfB0L9nClkouXVSiFYEORH3-y65MjTDe-EibkBY5gFAlsMP-R8Wyi4Rm-Dvgi6CG4win9X4PHkdHtKyemWNOmibr9OFoA9D6_GgXjcy0jy0IJOeN6f7gZo2sJk3OmrEhGmoOSnvfo9Vwym3zslqCs2TIeBF8rYI8_oGKCJyU",
  dp  = "zbLRUbuDIh5YEOvCn3SNeZP0GuPyZo2SFtazRwgQF1Dz3O1f_LiNdXDmA4SJSHOQdqv1qjHMbMwMuIdAzBr9MhNtwjy02oByWKS-nBu5WJZ_50Dj8erfWzkubq6_fCYa7pLV95KP7J97LzgL1coPc85Dj4YmU8MbiCu8zQjj1z0",
  dq  = "F_ZZMryhpDq7lftHwZcK_7V2bpB2Iv3NOX3-XknPEnzYXc6iQsbpFltek5YOM-eJaKFY11R2TX7A55EtBQvK-fvYQuFHk7cPl6btoQ1teQ7dK0iwNEo-78NJ3M4Mtv2hpJbfhezAHhOJX6IHgNIAAjGZq5Q1k02pzuhPkMPG1X0",
  qi  = "sxe63q2IKiOGIDQd333GjzkXOCT94Zc6JizkiKNYO2gph9pHlJ9G5eBsty9AMLkUwDvPKx1i3B7-imPwB1Hijzagqva5xSfbepqG0ndoUGKZY64uU4ZAWdWq_f5N06Dim1zwXV2aJb1k-4Wh4JCvcLa1b7ep8w5ldDfCGrMnLNA",
}

local public_key = {
  kty = signing_key.kty,
  alg = signing_key.alg,
  kid = signing_key.kid,
  use = signing_key.use,
  n   = signing_key.n,
  e   = signing_key.e,
}

return {
  signing_key      = signing_key,
  public_key       = public_key,
  signing_key_json = cjson.encode(signing_key),
  public_key_json  = cjson.encode(public_key),
}
