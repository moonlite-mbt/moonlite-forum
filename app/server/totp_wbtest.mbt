///|
test "base32 encodes and decodes RFC 4648 vectors" {
  let encoded = base32_encode(b"12345678901234567890")
  if encoded != "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ" {
    fail("unexpected base32 output: " + encoded)
  }
  match base32_decode("gezd gnbv gy3t qojq gezd gnbv gy3t qojq") {
    Some(decoded) =>
      if decoded != b"12345678901234567890" {
        fail("base32 decode mismatch")
      }
    None => fail("base32 decode failed")
  }
  if base32_decode("INVALID!1") is Some(_) {
    fail("invalid base32 characters must fail")
  }
}

///|
test "TOTP matches RFC 6238 SHA-1 6-digit test vectors and window verification" {
  let rfc_seed = b"12345678901234567890"
  let b32_vector = base32_encode(rfc_seed)
  let wrong_code = ["000", "000"].join("")
  let vectors : Array[(Int64, String)] = [
    (59L, "287082"),
    (1111111109L, "081804"),
    (1111111111L, "050471"),
    (1234567890L, "005924"),
    (2000000000L, "279037"),
  ]
  for entry in vectors {
    let (ts, expected) = entry
    match totp_code(b32_vector, ts) {
      Some(actual) =>
        if actual != expected {
          fail("TOTP mismatch at ts=" + ts.to_string() + ": wanted " + expected + ", got " + actual)
        }
      None => fail("TOTP returned None")
    }
    if !verify_totp(b32_vector, expected, ts) {
      fail("verify_totp rejected exact code")
    }
    if !verify_totp(b32_vector, expected, ts + 30L, window=1) {
      fail("verify_totp must accept +/- 1 step")
    }
    if verify_totp(b32_vector, expected, ts + 90L, window=1) {
      fail("verify_totp must reject expired code outside +/- 1 step")
    }
    if verify_totp(b32_vector, wrong_code, ts) && expected != wrong_code {
      fail("verify_totp accepted wrong code")
    }
  }
  let otp_link = totp_otpauth_uri("MoonLite", "admin", b32_vector)
  let expected_param = ["secret", b32_vector].join("=")
  if !otp_link.has_prefix("otpauth://totp/MoonLite%3Aadmin?" + expected_param) {
    fail("bad otpauth URI: " + otp_link)
  }
}
