//! Discourse style trust levels derived from participation.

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
  let progress = @views.trust_progress(view_author(user), state.now_micros())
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

