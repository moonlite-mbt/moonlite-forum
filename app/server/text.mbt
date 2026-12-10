//! Small text, URL and form helpers shared by the actions and the views.

///|
/// Last occurrence wins, which matches how browsers submit a hidden field
/// followed by the actual control (`checkbox_field` relies on it).
pub fn form_value(
  pairs : Array[(String, String)],
  name : String,
) -> String? {
  let mut found : String? = None
  for pair in pairs {
    let (key, value) = pair
    if key == name {
      found = Some(value)
    }
  }
  found
}

///|
pub fn form_text(pairs : Array[(String, String)], name : String) -> String {
  match form_value(pairs, name) {
    Some(value) => value
    None => ""
  }
}

///|
pub fn form_checkbox(
  pairs : Array[(String, String)],
  name : String,
) -> Bool {
  match form_value(pairs, name) {
    Some("1") | Some("on") | Some("true") => true
    _ => false
  }
}

///|
pub fn form_int(pairs : Array[(String, String)], name : String) -> Int64? {
  match form_value(pairs, name) {
    Some(value) => parse_int64(value)
    None => None
  }
}

///|
pub fn parse_int64(value : String) -> Int64? {
  try {
    Some(@string.parse_int64(value))
  } catch {
    _ => None
  }
}

///|
/// Relative time for profile pages, falling back to an absolute date once the
/// value is older than a year.
///|
/// Escapes a search term for a `LIKE` pattern by dropping the wildcard
/// characters; forum search is substring based and never needs them.
pub fn like_term(query : String) -> String {
  let out = StringBuilder()
  for ch in query {
    match ch {
      '%' | '_' => out.write_char(' ')
      '\\' => ()
      _ => out.write_char(ch)
    }
  }
  "%" + out.to_string().trim().to_owned() + "%"
}

///|
/// Tags arrive as a space or comma separated string.
pub fn split_tags(value : String) -> Array[String] {
  let tags : Array[String] = []
  for raw in value.split(",") {
    for part in raw.split(" ") {
      let tag = part.trim().to_lower().to_owned()
      let cleaned = @core.slugify(tag, max_chars=30)
      if !cleaned.is_empty() && !tags.contains(cleaned) {
        tags.push(cleaned)
      }
    }
  }
  if tags.length() > 5 {
    tags[:5].to_owned()
  } else {
    tags
  }
}

///|
pub fn form_values(pairs : Array[(String, String)], name : String) -> Array[String] {
  let values : Array[String] = []
  for pair in pairs {
    let (key, value) = pair
    if key == name {
      values.push(value)
    }
  }
  values
}

