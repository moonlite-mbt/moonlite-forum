//! Trust level display helpers.

/// Translate a display value with an English fallback for bare frames.
fn trust_t(i18n : @view.I18n?, key : @gen.I18nKey, fallback : String) -> String {
  match i18n {
    Some(dict) => {
      let value = dict.t_msg(key)
      if value == key.key() { fallback } else { value }
    }
    None => fallback
  }
}

///|
pub fn trust_level_name(level : Int64, i18n~ : @view.I18n? = None) -> String {
  match level {
    0 => trust_t(i18n, @gen.I18nKey::UsersTrustLevelNewUser, "New user")
    1 => trust_t(i18n, @gen.I18nKey::UsersTrustLevelBasicUser, "Basic user")
    2 => trust_t(i18n, @gen.I18nKey::UsersTrustLevelMember, "Member")
    3 => trust_t(i18n, @gen.I18nKey::UsersTrustLevelRegular, "Regular")
    4 => trust_t(i18n, @gen.I18nKey::UsersTrustLevelLeader, "Leader")
    _ => trust_t(i18n, @gen.I18nKey::UsersTrustLevelMember, "Member")
  }
}

///|
pub fn trust_level_badge(level : Int64) -> String {
  "TL" + level.to_string()
}

///|
pub(all) struct TrustProgress {
  level : Int64
  posts : Int64
  likes : Int64
  days : Int64
  next_level : Int64
  posts_needed : Int64
  likes_needed : Int64
  days_needed : Int64
}

///|
pub fn trust_progress_nodes(
  progress : TrustProgress,
  i18n~ : @view.I18n? = None,
) -> Array[@view.VNode] {
  let nodes : Array[@view.VNode] = [
    @view.div([
      @view.span([
        @view.text(trust_level_badge(progress.level) + " · " + trust_level_name(progress.level, i18n=i18n)),
      ], attrs=[@view.attr_class("trust-level")]),
      @view.span([
        @view.text(
          progress.posts.to_string() + trust_t(i18n, @gen.I18nKey::UsersTrustStatPosts, " posts · ") +
          progress.likes.to_string() + trust_t(i18n, @gen.I18nKey::UsersTrustStatLikes, " likes · ") +
          progress.days.to_string() + trust_t(i18n, @gen.I18nKey::UsersTrustStatDays, " days"),
        ),
      ], attrs=[@view.attr_class("trust-stats")]),
    ], attrs=[@view.attr_class("trust-head")]),
  ]
  if progress.level < 3L {
    let needs : Array[String] = []
    if progress.posts_needed > 0L {
      needs.push(progress.posts_needed.to_string() + trust_t(i18n, @gen.I18nKey::UsersTrustNeedPosts, " more posts"))
    }
    if progress.likes_needed > 0L {
      needs.push(progress.likes_needed.to_string() + trust_t(i18n, @gen.I18nKey::UsersTrustNeedLikes, " more likes received"))
    }
    if progress.days_needed > 0L {
      needs.push(progress.days_needed.to_string() + trust_t(i18n, @gen.I18nKey::UsersTrustNeedDays, " more days"))
    }
    let mut suffix = ""
    if !needs.is_empty() {
      let mut text = ""
      let mut first = true
      for need in needs {
        if !first {
          text = text + trust_t(i18n, @gen.I18nKey::UsersTrustListSeparator, ", ")
        }
        text = text + need
        first = false
      }
      suffix = trust_t(i18n, @gen.I18nKey::UsersTrustNeedsOpen, " (needs ") + text + ")"
    }
    nodes.push(
      @view.p([
        @view.text(
          trust_t(i18n, @gen.I18nKey::UsersTrustNext, "Next: ") + trust_level_name(progress.next_level, i18n=i18n) + suffix,
        ),
      ], attrs=[@view.attr_class("trust-next")]),
    )
  }
  nodes
}

///|
pub fn trust_progress(user : AuthorView, now_micros : Int64) -> TrustProgress {
  let days = if now_micros > user.created_at {
    (now_micros - user.created_at) / 86400000000L
  } else {
    0L
  }
  let mut level = 0L
  if user.post_count >= 1L {
    level = 1L
  }
  if level == 1L && user.post_count >= 15L && days >= 1L &&
    user.likes_received >= 5L {
    level = 2L
  }
  if level == 2L && user.post_count >= 100L && days >= 30L &&
    user.likes_received >= 20L {
    level = 3L
  }
  let next_level = if level >= 3L { 3L } else { level + 1L }
  let (posts_needed, likes_needed, days_needed) = match next_level {
    1 => (1L - user.post_count, 0L, 0L)
    2 => (
      15L - user.post_count,
      5L - user.likes_received,
      1L - days,
    )
    _ => (
      100L - user.post_count,
      20L - user.likes_received,
      30L - days,
    )
  }
  TrustProgress::{
    level,
    posts: user.post_count,
    likes: user.likes_received,
    days,
    next_level,
    posts_needed: if posts_needed > 0L { posts_needed } else { 0L },
    likes_needed: if likes_needed > 0L { likes_needed } else { 0L },
    days_needed: if days_needed > 0L { days_needed } else { 0L },
  }
}
