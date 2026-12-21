-- This software is copyright Kong Inc. and its licensors.
-- Use of the software is subject to the agreement between your organization
-- and Kong Inc. If there is no such agreement, use is governed by and
-- subject to the terms of the Kong Master Software License Agreement found
-- at https://konghq.com/enterprisesoftwarelicense/.
-- [ END OF LICENSE 0867164ffc95e54f04670b5169c09574bdbd9bba ]

-- Test-only RSA keys that are smaller than 2048 bits, and a JWE token for each key.
-- A FIPS OpenSSL cannot generate such a key or encrypt with it. It can load the
-- key and decrypt with it. Static fixtures let the FIPS test lane run the
-- strict_key_check size checks.
-- Each token encrypts the plaintext "testing cipher" with RSA-OAEP and A256GCM.
-- Generate a new set with a non-FIPS build:
--   pkey.new({ type = "RSA", bits = <bits>, exp = 65537 }):tostring("private", "JWK")
-- then call kong.pdk.jwe:encrypt("RSA-OAEP", "A256GCM", jwk, "testing cipher").
return {
  rsa_1024 = {
    kid = "weak-rsa",
    jwk = [[{"kid":"weak-rsa","q":"6rN0Y9y6VMCBe_opbvMSRt-iea6I1HNLOjnPPzmfy6d-PL-9Sza6li_8A8Yyi8DjYJJbUXz-Rv5ZdGL8ltOD2w","kty":"RSA","dp":"en9kz6UrGPLhUE8M6_XvNAcEYF1kiNHOvUFSmKeQnuNRtl-Ki0LuFataxfVaPGEHKuPwZeOt0xxz-a-52umnJQ","dq":"EOvRR2XhlTyv2TVnCVXDCpMTDrzTpqWNVexXEdLgv3ka89xLFIIkn7Fj9Q20FTlZ61uB8_UUDCBIaMi-N02Wow","n":"595EUU5gazi6M-mkcL0iQ06vB4u9dhdzJlD0Ua8_RsTSlate9RyUub29VG-f0nWR5kH8gZwDp5boZA7JTd3Axc9YJ2SA8U_ssOBTr8fzXg0CDpTQTTAjp3FchfhjPtdlOx9zpqrK1NMeDMT-tr9JWDHSZXZfSw0Z1Mi86WsQTA8","e":"AQAB","d":"ZOVdSRwX7NBkhk53Fe_XRv6oP1pZeVe-7b9wcVMW786Z7DMEQRjMxv5_soxYOZabhFzWafffxz9tpIyioFWMmjLuhEW8t7PZZ-KwMoEvORV7PuANokO5inZbfiNMiluKFRqcb6D9F9BuDikKoK9K-3kGpzpM4TZtOokfpjUfJRE","p":"_OkAc7JwZD6ymIo9djI0Wy6cDF6XQ7j-hD8hPBeG85JbMaYV0EjaE4Mg8GVLimCg4Bi8qnUlg_-SwXivgrvo3Q","qi":"TDslcXwND_ttWTwoM_49yQnf-1Q8Ar8fYftcsPlr-oeua4QXX5ko9tmUJ4yDadsh97THtZPAXxzEAE1qAStHRw"}]],
    token = [[eyJhbGciOiJSU0EtT0FFUCIsImVuYyI6IkEyNTZHQ00iLCJraWQiOiJ3ZWFrLXJzYSJ9.AVfIaXufGOeXouEUi9nzFd9p7jEKW0WFIirV7V2wYqFWN5fUXQcGGFTHRvmnj7aPn8h2QBzq4SZLbXxQ-ssgOpB9-UemjnckJcmVOzeW1DtFPSzrNn_yZzo7gfk_HPfY4LBWA0GSUX0owYdWkooDtf8yf9vaMYkvfMIXYWSOf3Y.Nh8mrMiaIXxoh-PG.wddeRdW4gMv6BhcDJWc.cJ33sIBhOWZjlv_mK_PPbg]],
  },
  rsa_2047 = {
    kid = "non-byte-aligned-rsa",
    jwk = [[{"kid":"non-byte-aligned-rsa","q":"cHqbmf0H9TfrzlfVq3OS7FUqz6yGkiRgpu0thnZlVzdj1obtch0PlEPdH8beUk3M1fQVRCn2q_ZZ54HOWYIfRAAfEXhUXNTDMj80aH7cFVWRSgpt_JBXaOFoj_23SQWgY7YzwXw3-uckVrgIFssU7YuUWQrq1RjiWL2u9URQP50","kty":"RSA","dp":"dpq61aKEPsffpPOEBqo2UDnSpPUfsm-_uZuu6RfBg5elfiOBC5J0doBgtxQBEmWpDesf9oWQOyeNri06y-iNIqi9Z3fDPR-6MygpKJBAVx1Apo14sydvPgP0vJfwex243_eFbfxI5dSUKSSlVUvtIndx4RnbACJCbjCVUjRZDmk","dq":"ZzE1XHt2N5WMc4zF7TxlSQmB83HXLHDPc5YZtEkfBHs-z2yOn6jlyCLS1fp_sYbLLGd4s0bEllO3e9vtUtU8lgh-eGqrC1fvlUPDczMf-zq7xu_2pEZQy1oxshkVdJsC4TgiF5s9SKWTAzRnx3Gdy6nI-kA33jWsQ7oSr9ZywUk","n":"ax0ovWrGUTZM6hYWDSM_Y0dqZV3j8SD9OeITYTEFfUyR5gj1hZPCKVk_KlKdADUc8kof0xHiCb0cyuwSqmYaNoWueLQjtYXnGqLDV-hk7ucBmKmLqZaMHC8L8r6WH4CprdpP7wpcdxZW3mXI9uy_WNUF86ykKGL650daFNWdfALgrWIHADzpR7WLgCNDa8j8BXvrrNWiLV8oLT9iq09cQ4IgELXQuTPu93vdz0nF5dklTnvWM1j79asoIR_hgbsjR0oWHDgauNFcRbNbK7MXn6tuuFF-bf3RnAM8sz0Wvub2-Dxr6SZcGmPCb17-GmTd5FCrm7KNlR-R3DaRPGU2gw","e":"AQAB","d":"MpGFlkc-cUDNdwYOSw2E833XwRtebYxBgH423_-gs9LeXleEcheb5qF3rKdr75kjnU9ZTvB2YlqhqTtiZIfngC4EfH-vDBe3T1_gETRp0k_E9Sm2Ac5NP1EGtwc7IIxBjw4uBpBBrwcg48Xx5oFGpM2NDclHhrmT8nRBFuzyeITLEzU24SsxyL2KRSCNSPbV7fDEtDrc3lfAFEGov50y7QG4MD3-OmJO-J5gNaWPIpF3bymcjGDFWjwqk-UjuMYYjj6nXHXZTRRpdJkNdFCWLe_QAhfJBG-13PcMnGb3Hq-o5l-UfoW5sVR66cBA8Agf21MxffXFDeM4P_Dyf5n14Q","p":"88oOU6yTnhP2uZgUQDf8nYAByeoBaNsNJYHZ0d6_kbi1001MNHEttZfO24WCWQQ8JpLBSjOBNcsULtlfK4ts_y4Waz8AhV8G7Z3CJktJxC4NlWwxuKNtduN4eR3QCue4TC7u7RjhmkyU35nbiAXtzyfTv3nZu7LQDcUgbYfIRJ8","qi":"eCt2SUB6Ho0rJdnNqfShsKInl9UX1106rjSuff0IvU7SU6wUiaYSmcpne62mf0O2Um2iFSf_yP3Ut6enTCG_tjBM4KdLe1s94Hfcyjs3s8gsTC5L6daCcioLjbxgEi6tLZ3-SWRU53YPVRefDmPTyOHNUTp94ralilQYUC4s2n8"}]],
    token = [[eyJhbGciOiJSU0EtT0FFUCIsImVuYyI6IkEyNTZHQ00iLCJraWQiOiJub24tYnl0ZS1hbGlnbmVkLXJzYSJ9.RHn8WWvL8Esxy6i_zTwApru4PIw8IBtAKDvlMHqkNYySkLTxgEpTyWWbwiGjip8qYOscpS5o2KwpRB0vMVog_99pe-czjAjHngMk_JxkGt-fHEuOzTXbl_7eiA7RaPsbn9m68UPGuzcGZ4k1zBDORbjESnTFksOJRhHtzWshVlAa1jhtrfRCX_cr-MJfzUxqqRaArjX2FcuEKN_VBp2NOxp1eTlvrpBDFm9hPh_EAJh9rgAbA009dT_U2-twyyEIabX1QwwYzVdTNtwABlw67EVvJECyWlIQT1V8oIOGMJtRgxxYDRy0bgGg99Ptcu3xCkuU3UKzSedhcBUiGGqVwg.RW9y7PQSzvtW21NM.tggUx4gZpC32EkklTQg.amXNWfbbh9nnO_9NgKEiVg]],
  },
}
