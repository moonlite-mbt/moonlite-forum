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
pub fn safe_url(path : String) -> @view.SafeUrl {
  @view.SafeUrl::parse(path) catch { _ => @view.SafeUrl::trusted_url(path) }
}

///|
/// A slug that is safe to put in a path: `@core.slugify` output or `fallback`.
pub fn slug_or(value : String, fallback : String) -> String {
  let slug = @core.slugify(value)
  if slug.is_empty() {
    fallback
  } else {
    slug
  }
}

///|
pub fn topic_path(topic : @model.Topic) -> String {
  "/t/" + slug_or(topic.slug, "topic") + "/" + topic.id.to_string()
}

///|
pub fn topic_last_path(topic : @model.Topic) -> String {
  topic_path(topic) + "#post-" + topic.highest_post_number.to_string()
}

///|
pub fn category_path(category : @model.Category) -> String {
  "/c/" + category.slug
}

///|
pub fn user_path(user : @model.User) -> String {
  "/u/" + user.username
}

///|
pub fn post_anchor(post_number : Int64) -> String {
  "post-" + post_number.to_string()
}

///|
/// Compact relative time used in list rows: `just now`, `5m`, `3h`, `2d`.
pub fn time_ago(now_micros : Int64, then_micros : Int64) -> String {
  let delta = now_micros - then_micros
  if delta < 0L {
    return "just now"
  }
  let minutes = delta / 60000000L
  if minutes < 1L {
    return "just now"
  }
  if minutes < 60L {
    return minutes.to_string() + "m"
  }
  let hours = minutes / 60L
  if hours < 24L {
    return hours.to_string() + "h"
  }
  let days = hours / 24L
  if days < 7L {
    return days.to_string() + "d"
  }
  let weeks = days / 7L
  if weeks < 5L {
    return weeks.to_string() + "w"
  }
  let months = days / 30L
  if months < 12L {
    return months.to_string() + "mo"
  }
  (days / 365L).to_string() + "y"
}

///|
/// Relative time for profile pages, falling back to an absolute date once the
/// value is older than a year.
pub fn time_ago_long(now_micros : Int64, then_micros : Int64) -> String {
  match time_ago(now_micros, then_micros) {
    "just now" => "just now"
    value =>
      if value.has_suffix("y") {
        @core.format_utc_timestamp(then_micros)
      } else {
        value + " ago"
      }
  }
}

///|
pub fn pluralize(count : Int64, singular : String, plural : String) -> String {
  count.to_string() + " " + (if count == 1L { singular } else { plural })
}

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
/// Author letter shown when no uploaded avatar exists.
pub fn avatar_letter(user : @model.User) -> String {
  let source = if user.name.is_empty() { user.username } else { user.name }
  match source.get_char(0) {
    Some(ch) => ch.to_ascii_uppercase().to_string()
    None => "?"
  }
}
