//! Discourse style trust levels derived from participation.

///|
pub fn trust_level_name(level : Int64) -> String {
  match level {
    0 => "New user"
    1 => "Basic user"
    2 => "Member"
    3 => "Regular"
    4 => "Leader"
    _ => "Member"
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
pub fn trust_progress(user : @model.User, now_micros : Int64) -> TrustProgress {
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
  {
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

///|
/// Recomputes the trust level and grants the matching automatic badge. Staff
/// keep their manual level.
pub async fn refresh_trust_level(
  state : AppState,
  user : @model.User,
) -> Int64 raise @record.DbError {
  if user.admin || user.moderator {
    return user.trust_level
  }
  let progress = trust_progress(user, state.now_micros())
  if progress.level <= user.trust_level {
    return user.trust_level
  }
  ignore(
    state.repo().execute(
      "UPDATE users SET trust_level = ? WHERE id = ?",
      [@record.Int64(progress.level), @record.Int64(user.id)],
    ),
  )
  match progress.level {
    2 => ignore(grant_badge(state, user.id, "regular"))
    3 => ignore(grant_badge(state, user.id, "leader"))
    _ => ()
  }
  progress.level
}

///|
pub fn trust_progress_nodes(progress : TrustProgress) -> Array[@view.VNode] {
  let nodes : Array[@view.VNode] = [
    @view.div([
      @view.span([
        @view.text(trust_level_badge(progress.level) + " · " + trust_level_name(progress.level)),
      ], attrs=[@view.attr_class("trust-level")]),
      @view.span([
        @view.text(
          progress.posts.to_string() + " posts · " +
          progress.likes.to_string() + " likes · " +
          progress.days.to_string() + " days",
        ),
      ], attrs=[@view.attr_class("trust-stats")]),
    ], attrs=[@view.attr_class("trust-head")]),
  ]
  if progress.level < 3L {
    let needs : Array[String] = []
    if progress.posts_needed > 0L {
      needs.push(progress.posts_needed.to_string() + " more posts")
    }
    if progress.likes_needed > 0L {
      needs.push(progress.likes_needed.to_string() + " more likes received")
    }
    if progress.days_needed > 0L {
      needs.push(progress.days_needed.to_string() + " more days")
    }
    let mut suffix = ""
    if !needs.is_empty() {
      let mut text = ""
      let mut first = true
      for need in needs {
        if !first {
          text = text + ", "
        }
        text = text + need
        first = false
      }
      suffix = " (needs " + text + ")"
    }
    nodes.push(
      @view.p([
        @view.text(
          "Next: " + trust_level_name(progress.next_level) + suffix,
        ),
      ], attrs=[@view.attr_class("trust-next")]),
    )
  }
  nodes
}
