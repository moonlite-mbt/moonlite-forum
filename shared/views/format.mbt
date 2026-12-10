//! Path, time and avatar helpers shared by every view.

///
pub fn safe_url(path : String) -> @view.SafeUrl {
  @view.SafeUrl::parse(path) catch { _ => @view.SafeUrl::trusted_url(path) }
}

///
/// A slug that is safe to put in a path: `@core.slugify` output or `fallback`.
pub fn slug_or(value : String, fallback : String) -> String {
  let slug = @core.slugify(value)
  if slug.is_empty() {
    fallback
  } else {
    slug
  }
}

///
pub fn category_path(category : CategoryView) -> String {
  "/c/" + category.slug
}

///
pub fn topic_path_view(topic : TopicView) -> String {
  "/t/" + (if topic.slug.is_empty() { "topic" } else { topic.slug }) + "/" +
  topic.id.to_string()
}

///
pub fn topic_last_path_view(topic : TopicView) -> String {
  topic_path_view(topic) + "#post-" + topic.highest_post_number.to_string()
}

///
pub fn post_anchor(post_number : Int64) -> String {
  "post-" + post_number.to_string()
}

///
/// Looks up a translation, falling back to `fallback` when no dictionary is
/// supplied or the key is missing. Keeps display helpers usable in tests that
/// construct a bare `Frame`.
pub fn i18n_or(
  i18n : @view.I18n?,
  key : @gen.I18nKey,
  fallback : String,
) -> String {
  match i18n {
    Some(dict) => {
      let value = dict.t_msg(key)
      if value == key.key() { fallback } else { value }
    }
    None => fallback
  }
}

///
/// Compact relative time used in list rows: `just now`, `5m`, `3h`, `2d`.
pub fn time_ago(
  now_micros : Int64,
  then_micros : Int64,
  i18n~ : @view.I18n? = None,
) -> String {
  let just_now = i18n_or(i18n, @gen.I18nKey::LayoutTimeJustNow, "just now")
  let minute_suffix = i18n_or(i18n, @gen.I18nKey::LayoutTimeMinutes, "m")
  let hour_suffix = i18n_or(i18n, @gen.I18nKey::LayoutTimeHours, "h")
  let day_suffix = i18n_or(i18n, @gen.I18nKey::LayoutTimeDays, "d")
  let week_suffix = i18n_or(i18n, @gen.I18nKey::LayoutTimeWeeks, "w")
  let month_suffix = i18n_or(i18n, @gen.I18nKey::LayoutTimeMonths, "mo")
  let year_suffix = i18n_or(i18n, @gen.I18nKey::LayoutTimeYears, "y")
  let delta = now_micros - then_micros
  if delta < 0L {
    return just_now
  }
  let minutes = delta / 60000000L
  if minutes < 1L {
    return just_now
  }
  if minutes < 60L {
    return minutes.to_string() + minute_suffix
  }
  let hours = minutes / 60L
  if hours < 24L {
    return hours.to_string() + hour_suffix
  }
  let days = hours / 24L
  if days < 7L {
    return days.to_string() + day_suffix
  }
  let weeks = days / 7L
  if weeks < 5L {
    return weeks.to_string() + week_suffix
  }
  let months = days / 30L
  if months < 12L {
    return months.to_string() + month_suffix
  }
  (days / 365L).to_string() + year_suffix
}

///
pub fn time_ago_long(
  now_micros : Int64,
  then_micros : Int64,
  i18n~ : @view.I18n? = None,
) -> String {
  let just_now = i18n_or(i18n, @gen.I18nKey::LayoutTimeJustNow, "just now")
  let year_suffix = i18n_or(i18n, @gen.I18nKey::LayoutTimeYears, "y")
  let ago_suffix = i18n_or(i18n, @gen.I18nKey::LayoutTimeAgo, " ago")
  let value = time_ago(now_micros, then_micros, i18n~)
  if value == just_now {
    just_now
  } else if value.has_suffix(year_suffix) {
    @core.format_utc_timestamp(then_micros)
  } else {
    value + ago_suffix
  }
}

///
pub fn pluralize(count : Int64, singular : String, plural : String) -> String {
  count.to_string() + " " + (if count == 1L { singular } else { plural })
}

///
/// Author letter shown when no uploaded avatar exists.
pub fn avatar_letter(user : AuthorView) -> String {
  avatar_letter_of(user.name, user.username)
}

///
pub fn avatar_letter_of(display : String, username : String) -> String {
  let source = if display.is_empty() { username } else { display }
  match source.get_char(0) {
    Some(ch) => ch.to_ascii_uppercase().to_string()
    None => "?"
  }
}

///
pub fn user_path_name(username : String) -> String {
  "/u/" + username
}

///
pub fn author_path(user : AuthorView) -> String {
  "/u/" + user.username
}
