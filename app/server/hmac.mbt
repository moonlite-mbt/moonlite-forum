//! Pure-MoonBit SHA-256 and HMAC-SHA256 for webhook payload signing.

///|
fn sha256_rotr(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
let sha256_k : FixedArray[UInt] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U,
  0x3956c25bU, 0x59f111f1U, 0x923f82a4U, 0xab1c5ed5U,
  0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U,
  0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U,
  0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU,
  0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
  0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U,
  0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U,
  0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U,
  0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U,
  0xa2bfe8a1U, 0xa81a664bU, 0xc24b8b70U, 0xc76c51a3U,
  0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
  0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U,
  0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
  0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U,
  0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U,
]

///|
pub fn sha256_digest(data : Bytes) -> Bytes {
  let msg_len = data.length()
  let bit_len = msg_len.to_uint64() * 8UL
  let rem = (msg_len + 1) % 64
  let zero_pad = if rem <= 56 { 56 - rem } else { 120 - rem }
  let total_len = msg_len + 1 + zero_pad + 8
  let padded = FixedArray::make(total_len, b'\x00')
  for i = 0; i < msg_len; i = i + 1 {
    padded[i] = data[i]
  }
  padded[msg_len] = b'\x80'
  for i = 0; i < 8; i = i + 1 {
    padded[total_len - 1 - i] = ((bit_len >> (i * 8)) & 0xFFUL).to_byte()
  }
  let mut h0 = 0x6a09e667U
  let mut h1 = 0xbb67ae85U
  let mut h2 = 0x3c6ef372U
  let mut h3 = 0xa54ff53aU
  let mut h4 = 0x510e527fU
  let mut h5 = 0x9b05688cU
  let mut h6 = 0x1f83d9abU
  let mut h7 = 0x5be0cd19U
  let w : FixedArray[UInt] = FixedArray::make(64, 0U)
  let padded_bytes = Bytes::from_array(padded[:])
  let mut offset = 0
  while offset < total_len {
    for i = 0; i < 16; i = i + 1 {
      w[i] = read_be32(padded_bytes, offset + i * 4)
    }
    for i = 16; i < 64; i = i + 1 {
      let w15 = w[i - 15]
      let w2 = w[i - 2]
      let s0 = sha256_rotr(w15, 7) ^ sha256_rotr(w15, 18) ^ (w15 >> 3)
      let s1 = sha256_rotr(w2, 17) ^ sha256_rotr(w2, 19) ^ (w2 >> 10)
      w[i] = w[i - 16] + s0 + w[i - 7] + s1
    }
    let mut a = h0
    let mut b = h1
    let mut c = h2
    let mut d = h3
    let mut e = h4
    let mut f = h5
    let mut g = h6
    let mut h = h7
    for i = 0; i < 64; i = i + 1 {
      let big_s1 = sha256_rotr(e, 6) ^ sha256_rotr(e, 11) ^ sha256_rotr(e, 25)
      let ch = (e & f) ^ (e.lnot() & g)
      let temp1 = h + big_s1 + ch + sha256_k[i] + w[i]
      let big_s0 = sha256_rotr(a, 2) ^ sha256_rotr(a, 13) ^ sha256_rotr(a, 22)
      let maj = (a & b) ^ (a & c) ^ (b & c)
      let temp2 = big_s0 + maj
      h = g
      g = f
      f = e
      e = d + temp1
      d = c
      c = b
      b = a
      a = temp1 + temp2
    }
    h0 = h0 + a
    h1 = h1 + b
    h2 = h2 + c
    h3 = h3 + d
    h4 = h4 + e
    h5 = h5 + f
    h6 = h6 + g
    h7 = h7 + h
    offset = offset + 64
  }
  let out = FixedArray::make(32, b'\x00')
  write_be32(out, 0, h0)
  write_be32(out, 4, h1)
  write_be32(out, 8, h2)
  write_be32(out, 12, h3)
  write_be32(out, 16, h4)
  write_be32(out, 20, h5)
  write_be32(out, 24, h6)
  write_be32(out, 28, h7)
  Bytes::from_array(out[:])
}

///|
pub fn hmac_sha256(key : Bytes, message : Bytes) -> Bytes {
  let block_size = 64
  let key_block = FixedArray::make(block_size, b'\x00')
  let actual_key = if key.length() > block_size { sha256_digest(key) } else { key }
  for i = 0; i < actual_key.length(); i = i + 1 {
    key_block[i] = actual_key[i]
  }
  let ipad_msg = FixedArray::make(block_size + message.length(), b'\x00')
  for i = 0; i < block_size; i = i + 1 {
    ipad_msg[i] = (key_block[i].to_int() ^ 0x36).to_byte()
  }
  for i = 0; i < message.length(); i = i + 1 {
    ipad_msg[block_size + i] = message[i]
  }
  let inner = sha256_digest(Bytes::from_array(ipad_msg[:]))
  let opad_inner = FixedArray::make(block_size + 32, b'\x00')
  for i = 0; i < block_size; i = i + 1 {
    opad_inner[i] = (key_block[i].to_int() ^ 0x5c).to_byte()
  }
  for i = 0; i < 32; i = i + 1 {
    opad_inner[block_size + i] = inner[i]
  }
  sha256_digest(Bytes::from_array(opad_inner[:]))
}

///|
fn bytes_to_lower_hex(data : Bytes) -> String {
  let digits = "0123456789abcdef"
  let sb = StringBuilder()
  for i = 0; i < data.length(); i = i + 1 {
    let b = data[i].to_int()
    let hi = (b >> 4) & 0xF
    let lo = b & 0xF
    sb.write_char(digits[hi].unsafe_to_char())
    sb.write_char(digits[lo].unsafe_to_char())
  }
  sb.to_string()
}

///|
pub fn hmac_sha256_hex(signing_key : String, payload : String) -> String {
  bytes_to_lower_hex(hmac_sha256(@utf8.encode(signing_key), @utf8.encode(payload)))
}

///|
pub fn webhook_signature_header(signing_key : String, payload : String) -> String {
  "sha256=" + hmac_sha256_hex(signing_key, payload)
}
