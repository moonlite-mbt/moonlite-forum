//! Staff moderation: silences, suspensions and the staff action log.

///|
pub async fn log_staff(
  state : AppState,
  actor : @model.User,
  action : String,
  target_type : String,
  target_id : Int64,
  details : String,
) -> Unit {
  ignore(
    state.repo().insert(
      @model.staff_log_model(),
      {
        id: 0L,
        actor_id: actor.id,
        action,
        target_type,
        target_id,
        details,
        created_at: state.now_micros(),
      },
    ) catch {
      _ => None
    },
  )
}

///|
pub async fn ensure_can_post(
  state : AppState,
  user : @model.User,
) -> Unit raise @controller.ControllerError {
  if user.admin || user.moderator {
    return
  }
  let now = state.now_micros()
  let approval = state.repo().raw_query(
    @model.count_row_model(),
    "SELECT approved FROM users WHERE id = ?",
    [@record.Int64(user.id)],
  ) catch { _ => [] }
  match approval {
    [row, ..] =>
      if row.value == 0L {
        raise @controller.Forbidden(
          "your account is awaiting moderator approval",
        )
      }
    [] => ()
  }
  if user.suspended_until > now {
    raise @controller.Forbidden("your account is suspended")
  }
  if user.silenced_until > now {
    raise @controller.Forbidden("your account is silenced: you can read but not post")
  }
}

///|
pub fn sanction_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let id = ctx.param_int("id") catch {
      _ => raise @controller.NotFound(resource="user")
    }
    let target = match state.repo().find(@model.user_model(), id.to_int64()) {
      Some(value) => value
      None => raise @controller.NotFound(resource="user")
    }
    let pairs = ctx.form_pairs()
    let action = form_text(pairs, "action").trim().to_owned()
    let hours = match form_int(pairs, "hours") {
      Some(value) => if value < 1L { 24L } else if value > 8760L { 8760L } else { value }
      None => 24L
    }
    let reason = form_text(pairs, "reason").trim().to_owned()
    let now = state.now_micros()
    let until = now + hours * 3600000000L
    let (sql, log_action) = match action {
      "silence" => ("UPDATE users SET silenced_until = ? WHERE id = ?", "silence_user")
      "suspend" => ("UPDATE users SET suspended_until = ? WHERE id = ?", "suspend_user")
      "unsilence" => ("UPDATE users SET silenced_until = ? WHERE id = ?", "unsilence_user")
      "unsuspend" => ("UPDATE users SET suspended_until = ? WHERE id = ?", "unsuspend_user")
      _ => raise @controller.InvalidParam(field="action", message="unknown sanction")
    }
    let detail = if action == "unsilence" || action == "unsuspend" {
      reason
    } else {
      "for " + hours.to_string() + "h: " + reason
    }
    let value = if action == "unsilence" || action == "unsuspend" {
      0L
    } else {
      until
    }
    ignore(
      state.repo().execute(
        sql,
        [@record.Int64(value), @record.Int64(target.id)],
      ),
    )
    log_staff(state, staff, log_action, "user", target.id, detail)
    ctx.flash().notice(t_args_req_key(ctx.request(), @gen.I18nKey::ServerFlashSanctionApplied, Map([("action", action), ("username", target.username)])))
    ctx.redirect_to("/admin/users#user-" + target.id.to_string())
  }
}

///|
pub fn staff_logs_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let repo = state.repo()
    let logs = repo.all(
      @model.staff_log_model(),
      order=Some("id"),
      direction=@record.Desc,
      limit=Some(100),
    )
    let actor_ids : Array[@record.SqlValue] = []
    for log in logs {
      if !actor_ids.contains(@record.Int64(log.actor_id)) {
        actor_ids.push(@record.Int64(log.actor_id))
      }
    }
    let actors : Map[Int64, String] = Map([])
    if !actor_ids.is_empty() {
      for user in repo.all(
        @model.user_model(),
        conditions=[@record.where_in("id", actor_ids)],
      ) {
        actors[user.id] = user.username
      }
    }
    let targets : Map[Int64, String] = Map([])
    for log in logs {
      if log.target_type == "user" {
        match repo.find(@model.user_model(), log.target_id) {
          Some(user) => targets[user.id] = user.username
          None => ()
        }
      } else if log.target_type == "topic" {
        match repo.find(@model.topic_model(), log.target_id) {
          Some(topic) => targets[topic.id] = topic.title
          None => ()
        }
      }
    }
    let frame = frame_for(state, ctx, Some(staff))
    ctx.html_ok(@views.staff_logs_page(frame, view_staff_logs(logs), actors, targets))
  }
}
