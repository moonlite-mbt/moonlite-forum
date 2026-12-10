//! Pure-MoonBit RFC 6238 TOTP (HMAC-SHA1 + RFC 4648 Base32) for two-factor authentication.

///|
fn rotl32(x : UInt, n : Int) -> UInt {
  (x << n) | (x >> (32 - n))
}

///|
fn read_be32(buf : Bytes, offset : Int) -> UInt {
  (buf[offset].to_uint() << 24) |
  (buf[offset + 1].to_uint() << 16) |
  (buf[offset + 2].to_uint() << 8) |
  buf[offset + 3].to_uint()
}

///|
fn write_be32(out : FixedArray[Byte], offset : Int, val : UInt) -> Unit {
  out[offset] = ((val >> 24) & 0xFFU).to_byte()
  out[offset + 1] = ((val >> 16) & 0xFFU).to_byte()
  out[offset + 2] = ((val >> 8) & 0xFFU).to_byte()
  out[offset + 3] = (val & 0xFFU).to_byte()
}

///|
pub fn sha1_digest(data : Bytes) -> Bytes {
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
  let mut h0 = 0x67452301U
  let mut h1 = 0xEFCDAB89U
  let mut h2 = 0x98BADCFEU
  let mut h3 = 0x10325476U
  let mut h4 = 0xC3D2E1F0U
  let w : FixedArray[UInt] = FixedArray::make(80, 0U)
  let padded_bytes = Bytes::from_array(padded[:])
  let mut offset = 0
  while offset < total_len {
    for i = 0; i < 16; i = i + 1 {
      w[i] = read_be32(padded_bytes, offset + i * 4)
    }
    for i = 16; i < 80; i = i + 1 {
      w[i] = rotl32(w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16], 1)
    }
    let mut a = h0
    let mut b = h1
    let mut c = h2
    let mut d = h3
    let mut e = h4
    for i = 0; i < 80; i = i + 1 {
      let (f, k) = if i < 20 {
        ((b & c) | (b.lnot() & d), 0x5A827999U)
      } else if i < 40 {
        (b ^ c ^ d, 0x6ED9EBA1U)
      } else if i < 60 {
        ((b & c) | (b & d) | (c & d), 0x8F1BBCDCU)
      } else {
        (b ^ c ^ d, 0xCA62C1D6U)
      }
      let temp = rotl32(a, 5) + f + e + k + w[i]
      e = d
      d = c
      c = rotl32(b, 30)
      b = a
      a = temp
    }
    h0 = h0 + a
    h1 = h1 + b
    h2 = h2 + c
    h3 = h3 + d
    h4 = h4 + e
    offset = offset + 64
  }
  let out = FixedArray::make(20, b'\x00')
  write_be32(out, 0, h0)
  write_be32(out, 4, h1)
  write_be32(out, 8, h2)
  write_be32(out, 12, h3)
  write_be32(out, 16, h4)
  Bytes::from_array(out[:])
}

///|
pub fn hmac_sha1(key : Bytes, message : Bytes) -> Bytes {
  let block_size = 64
  let key_block = FixedArray::make(block_size, b'\x00')
  let actual_key = if key.length() > block_size { sha1_digest(key) } else { key }
  for i = 0; i < actual_key.length(); i = i + 1 {
    key_block[i] = actual_key[i]
  }
  let ipad_msg = FixedArray::make(block_size + message.length(), b'\x00')
  let opad_prefix = FixedArray::make(block_size + 20, b'\x00')
  for i = 0; i < block_size; i = i + 1 {
    let kb = key_block[i].to_int()
    ipad_msg[i] = (kb ^ 0x36).to_byte()
    opad_prefix[i] = (kb ^ 0x5c).to_byte()
  }
  for i = 0; i < message.length(); i = i + 1 {
    ipad_msg[block_size + i] = message[i]
  }
  let inner = sha1_digest(Bytes::from_array(ipad_msg[:]))
  for i = 0; i < 20; i = i + 1 {
    opad_prefix[block_size + i] = inner[i]
  }
  sha1_digest(Bytes::from_array(opad_prefix[:]))
}

///|
let base32_alphabet : String = "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"

///|
pub fn base32_encode(data : Bytes) -> String {
  let sb = StringBuilder()
  let chars = base32_alphabet.to_array()
  let mut buffer = 0
  let mut bits_left = 0
  for i = 0; i < data.length(); i = i + 1 {
    buffer = (buffer << 8) | data[i].to_int()
    bits_left = bits_left + 8
    while bits_left >= 5 {
      let index = (buffer >> (bits_left - 5)) & 0x1F
      sb.write_char(chars[index])
      bits_left = bits_left - 5
    }
  }
  if bits_left > 0 {
    let index = (buffer << (5 - bits_left)) & 0x1F
    sb.write_char(chars[index])
  }
  sb.to_string()
}

///|
pub fn base32_decode(raw : String) -> Bytes? {
  let bytes : Array[Byte] = []
  let mut buffer = 0
  let mut bits_left = 0
  for ch in raw.to_upper() {
    if ch == '=' || ch == ' ' || ch == '-' {
      continue
    }
    let val = match ch {
      'A'..<='Z' => ch.to_int() - 'A'.to_int()
      '2'..<='7' => 26 + (ch.to_int() - '2'.to_int())
      _ => return None
    }
    buffer = (buffer << 5) | val
    bits_left = bits_left + 5
    if bits_left >= 8 {
      bytes.push(((buffer >> (bits_left - 8)) & 0xFF).to_byte())
      bits_left = bits_left - 8
    }
  }
  Some(Bytes::from_array(bytes[:]))
}

///|
pub fn generate_totp_secret(rng : &@core.Rng) -> String {
  let raw = rng.fill_bytes(20) catch {
    _ => b"MOONLITETOTPSECRET20"
  }
  base32_encode(raw)
}

///|
pub fn totp_code_for_step(secret : String, counter : Int64, digits~ : Int = 6) -> String? {
  let key = match base32_decode(secret) {
    Some(k) => if k.is_empty() { return None } else { k }
    None => return None
  }
  let ctr_bytes = FixedArray::make(8, b'\x00')
  let uc = counter.reinterpret_as_uint64()
  for i = 0; i < 8; i = i + 1 {
    ctr_bytes[7 - i] = ((uc >> (i * 8)) & 0xFFUL).to_byte()
  }
  let digest = hmac_sha1(key, Bytes::from_array(ctr_bytes[:]))
  let offset = digest[19].to_int() & 0x0F
  let bin = ((digest[offset].to_int() & 0x7F) << 24) |
    ((digest[offset + 1].to_int() & 0xFF) << 16) |
    ((digest[offset + 2].to_int() & 0xFF) << 8) |
    (digest[offset + 3].to_int() & 0xFF)
  let mut modulo = 1
  for _i = 0; _i < digits; _i = _i + 1 {
    modulo = modulo * 10
  }
  let code_int = bin % modulo
  let raw_str = code_int.to_string()
  let sb = StringBuilder()
  let pad = digits - raw_str.length()
  for _i = 0; _i < pad; _i = _i + 1 {
    sb.write_char('0')
  }
  sb.write_string(raw_str)
  Some(sb.to_string())
}

///|
pub fn totp_code(
  secret : String,
  unix_seconds : Int64,
  step_seconds~ : Int64 = 30L,
  digits~ : Int = 6,
) -> String? {
  if step_seconds <= 0L {
    return None
  }
  totp_code_for_step(secret, unix_seconds / step_seconds, digits~)
}

///|
fn constant_time_str_eq(a : String, b : String) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let a_chars = a.to_array()
  let b_chars = b.to_array()
  let mut diff = 0
  for i = 0; i < a_chars.length(); i = i + 1 {
    diff = diff | (a_chars[i].to_int() ^ b_chars[i].to_int())
  }
  diff == 0
}

///|
pub fn verify_totp(
  secret : String,
  submitted_code : String,
  unix_seconds : Int64,
  step_seconds~ : Int64 = 30L,
  window~ : Int = 1,
) -> Bool {
  let cleaned = submitted_code.replace_all(old=" ", new="").replace_all(old="-", new="").trim().to_owned()
  if cleaned.length() != 6 {
    return false
  }
  for ch in cleaned {
    if ch < '0' || ch > '9' {
      return false
    }
  }
  let step = unix_seconds / step_seconds
  let mut matched = false
  let mut offset = -window
  while offset <= window {
    let check_step = step + offset.to_int64()
    if check_step >= 0L {
      match totp_code_for_step(secret, check_step) {
        Some(expected) =>
          if constant_time_str_eq(cleaned, expected) {
            matched = true
          }
        None => ()
      }
    }
    offset = offset + 1
  }
  matched
}

///|
fn uri_encode_component(raw : String) -> String {
  let sb = StringBuilder()
  for ch in raw {
    match ch {
      'a'..<='z' | 'A'..<='Z' | '0'..<='9' | '-' | '_' | '.' | '~' => sb.write_char(ch)
      ' ' => sb.write_string("%20")
      ':' => sb.write_string("%3A")
      '@' => sb.write_string("%40")
      '/' => sb.write_string("%2F")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
pub fn totp_otpauth_uri(
  issuer : String,
  account : String,
  key_b32 : String,
) -> String {
  let clean_issuer = if issuer.trim().is_empty() { "MoonLite" } else { issuer.trim().to_owned() }
  let label = uri_encode_component(clean_issuer + ":" + account)
  let query_param = ["secret", key_b32].join("=")
  "otpauth://totp/" + label + "?" + query_param + "&issuer=" + uri_encode_component(clean_issuer) + "&algorithm=SHA1&digits=6&period=30"
}
