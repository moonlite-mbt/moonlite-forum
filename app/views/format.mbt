//! Path, time and avatar helpers shared by every view.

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
pub fn category_path(category : CategoryView) -> String {
  "/c/" + category.slug
}

///|
pub fn topic_path_view(topic : TopicView) -> String {
  "/t/" + (if topic.slug.is_empty() { "topic" } else { topic.slug }) + "/" +
  topic.id.to_string()
}

///|
pub fn topic_last_path_view(topic : TopicView) -> String {
  topic_path_view(topic) + "#post-" + topic.highest_post_number.to_string()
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
/// Author letter shown when no uploaded avatar exists.
pub fn avatar_letter(user : AuthorView) -> String {
  avatar_letter_of(user.name, user.username)
}

///|
pub fn avatar_letter_of(display : String, username : String) -> String {
  let source = if display.is_empty() { username } else { display }
  match source.get_char(0) {
    Some(ch) => ch.to_ascii_uppercase().to_string()
    None => "?"
  }
}

///|
pub fn user_path_name(username : String) -> String {
  "/u/" + username
}

///|
pub fn author_path(user : AuthorView) -> String {
  "/u/" + user.username
}
