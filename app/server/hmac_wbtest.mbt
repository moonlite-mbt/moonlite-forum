///|
test "sha256_digest matches NIST standard test vectors" {
  let empty_hex = bytes_to_lower_hex(sha256_digest(b""))
  if empty_hex != "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" {
    fail("empty SHA-256 mismatch: " + empty_hex)
  }
  let abc_hex = bytes_to_lower_hex(sha256_digest(b"abc"))
  if abc_hex != "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" {
    fail("abc SHA-256 mismatch: " + abc_hex)
  }
}

///|
test "hmac_sha256 matches RFC 4231 test cases 1, 2, and 3" {
  // Case 1: key = 20 x 0x0b, data = "Hi There"
  let k1 = Bytes::make(20, b'\x0b')
  let h1 = bytes_to_lower_hex(hmac_sha256(k1, b"Hi There"))
  if h1 != "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7" {
    fail("RFC 4231 case 1 mismatch: " + h1)
  }
  // Case 2: key = "Jefe", data = "what do ya want for nothing?"
  let h2 = bytes_to_lower_hex(hmac_sha256(b"Jefe", b"what do ya want for nothing?"))
  if h2 != "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843" {
    fail("RFC 4231 case 2 mismatch: " + h2)
  }
  // Case 3: key = 20 x 0xaa, data = 50 x 0xdd
  let k3 = Bytes::make(20, b'\xaa')
  let d3 = Bytes::make(50, b'\xdd')
  let h3 = bytes_to_lower_hex(hmac_sha256(k3, d3))
  if h3 != "773ea91e36800e46854db8ebd09181a72959098b3ef8c122d9635514ced565fe" {
    fail("RFC 4231 case 3 mismatch: " + h3)
  }
  // Signature header helper format
  let sig = webhook_signature_header("Jefe", "what do ya want for nothing?")
  if sig != "sha256=5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843" {
    fail("signature header format mismatch: " + sig)
  }
}
