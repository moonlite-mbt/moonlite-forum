//! Flag scoring and the reviewable queue shared by posts, topics and users.

///
pub fn valid_flag_reason(reason : String, target_type : String) -> Bool {
  if reason == "inappropriate" || reason == "spam" {
    return true
  }
  reason == "off_topic" && target_type != "user"
}

///
pub fn flag_reason_weight(reason : String) -> Int64 {
  match reason {
    "spam" => 3L
    "inappropriate" => 2L
    _ => 1L
  }
}

///
fn reporter_weight(user : @model.User) -> Int64 {
  if user.admin || user.moderator {
    3L
  } else if user.trust_level >= 2L {
    2L
  } else {
    1L
  }
}

///
async fn pending_score(
  state : AppState,
  target_type : String,
  target_id : Int64,
) -> (Int64, Int64) raise @record.DbError {
  let params = [@record.Text(target_type), @record.Int64(target_id)]
  let counts = state.repo().raw_query(
    @model.count_row_model(),
    "SELECT COUNT(*) FROM reviewables WHERE target_type = ? AND target_id = ? AND status = 'pending'",
    params,
  )
  let totals = state.repo().raw_query(
    @model.count_row_model(),
    "SELECT CAST(COALESCE(SUM(score), 0) AS BIGINT) FROM reviewables WHERE target_type = ? AND target_id = ? AND status = 'pending'",
    params,
  )
  let count = match counts {
    [row, ..] => row.value
    [] => 0L
  }
  let score = match totals {
    [row, ..] => row.value
    [] => 0L
  }
  (count, score)
}

///
/// Records a flag and its reviewable. Trusted reporters and serious reasons
/// carry more weight; enough weight on a post hides it before staff review.
pub async fn submit_flag(
  state : AppState,
  actor : @model.User,
  target_type : String,
  target_id : Int64,
  post_id : Int64,
  topic_id : Int64,
  reason : String,
  message : String,
) -> Bool raise @record.DbError {
  let weight = flag_reason_weight(reason) * reporter_weight(actor)
  let now = state.now_micros()
  let flag : @model.Flag = {
    id: 0L,
    post_id,
    target_type,
    target_id,
    user_id: actor.id,
    reason,
    message,
    weight,
    status: "pending",
    handled_by: 0L,
    handled_at: 0L,
    created_at: now,
  }
  let inserted = state.repo().insert(@model.flag_model(), flag) catch { _ => None }
  let flag_id = match inserted {
    None => return false
    Some(id) => id
  }
  let reviewable : @model.Reviewable = {
    id: 0L,
    target_type,
    target_id,
    flag_id,
    reason,
    score: weight,
    status: "pending",
    claimed_by: 0L,
    handled_by: 0L,
    handled_at: 0L,
    created_at: now,
  }
  ignore(
    state.repo().insert(@model.reviewable_model(), reviewable) catch {
      _ => None
    },
  )
  let accounts = state.repo().all(@model.user_model()) catch { _ => [] }
  for account in accounts {
    if account.admin || account.moderator {
      notify(state, account.id, "flagged", topic_id, post_id, actor.id) catch {
        _ => ()
      }
    }
  }
  if target_type == "post" {
    let (count, score) = pending_score(state, target_type, target_id)
    if count >= 3L || score >= 4L {
      auto_hide_post(state, actor, target_id, topic_id, count, score)
    }
  }
  true
}

///|
pub fn flag_topic_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let raw = ctx.param_required("id")
    let id = match parse_int64(raw) {
      Some(value) => value
      None => raise @controller.InvalidParam(field="id", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNotAnId))
    }
    let found = state.repo().find(@model.topic_model(), id) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    let topic = match found {
      Some(value) => value
      None => raise @controller.NotFound(resource="topic")
    }
    if topic.user_id == user.id {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorFlagSelfTopic))
    }
    let pairs = ctx.form_pairs()
    let reason = form_text(pairs, "reason")
    if !valid_flag_reason(reason, "topic") {
      raise @controller.InvalidParam(field="reason", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorPickAReason))
    }
    let outcome = submit_flag(
      state,
      user,
      "topic",
      topic.id,
      0L,
      topic.id,
      reason,
      form_text(pairs, "message").trim().to_owned(),
    )
    if outcome {
      ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashFlagTopicThanks))
    } else {
      ctx.flash().alert(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashFlagTopicAlready))
    }
    ctx.redirect_to(topic_path(topic))
  }
}

///|
pub fn flag_user_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let target = target_user_by_username(state, ctx)
    if target.id == user.id {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorFlagSelfUser))
    }
    let pairs = ctx.form_pairs()
    let reason = form_text(pairs, "reason")
    if !valid_flag_reason(reason, "user") {
      raise @controller.InvalidParam(field="reason", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorPickAReason))
    }
    let outcome = submit_flag(
      state,
      user,
      "user",
      target.id,
      0L,
      0L,
      reason,
      form_text(pairs, "message").trim().to_owned(),
    )
    if outcome {
      ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashFlagUserThanks))
    } else {
      ctx.flash().alert(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashFlagUserAlready))
    }
    ctx.redirect_to("/u/" + target.username)
  }
}

///
async fn auto_hide_post(
  state : AppState,
  actor : @model.User,
  post_id : Int64,
  topic_id : Int64,
  count : Int64,
  score : Int64,
) -> Unit raise @record.DbError {
  let repo = state.repo()
  let found = repo.find(@model.post_model(), post_id)
  match found {
    Some(post) =>
      if !post.deleted {
        ignore(
          repo.execute("UPDATE posts SET deleted = TRUE WHERE id = ?", [
            @record.Int64(post.id),
          ]),
        )
        notify(state, post.user_id, "flagged", topic_id, post.id, actor.id) catch {
          _ => ()
        }
        log_staff(
          state,
          actor,
          "auto_hide_post",
          "post",
          post.id,
          "score " + score.to_string() + " from " + count.to_string() + " flags",
        ) catch { _ => () }
        state.forum().recount() catch { _ => () }
      }
    None => ()
  }
}
