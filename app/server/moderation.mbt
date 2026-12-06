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
pub fn sanction_state(user : @model.User, now : Int64) -> String {
  let silenced = user.silenced_until > now
  let suspended = user.suspended_until > now
  if suspended && silenced {
    "suspended + silenced"
  } else if suspended {
    "suspended"
  } else if silenced {
    "silenced"
  } else {
    "active"
  }
}

///|
pub fn ensure_can_post(
  state : AppState,
  user : @model.User,
) -> Unit raise @controller.ControllerError {
  if user.admin || user.moderator {
    return
  }
  let now = state.now_micros()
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
    let (column, log_action, detail) = match action {
      "silence" => ("silenced_until", "silence_user", "for " + hours.to_string() + "h: " + reason)
      "suspend" => ("suspended_until", "suspend_user", "for " + hours.to_string() + "h: " + reason)
      "unsilence" => ("silenced_until", "unsilence_user", reason)
      "unsuspend" => ("suspended_until", "unsuspend_user", reason)
      _ => raise @controller.InvalidParam(field="action", message="unknown sanction")
    }
    let value = if action == "unsilence" || action == "unsuspend" {
      0L
    } else {
      until
    }
    ignore(
      state.repo().execute(
        "UPDATE users SET " + column + " = ? WHERE id = ?",
        [@record.Int64(value), @record.Int64(target.id)],
      ),
    )
    log_staff(state, staff, log_action, "user", target.id, detail)
    ctx.flash().notice("Applied " + action + " to @" + target.username + ".")
    ctx.redirect_to("/admin/users#user-" + target.id.to_string())
  }
}

///|
fn staff_log_row(
  frame : @views.Frame,
  log : @model.StaffLog,
  actor : String,
  target : String,
) -> @view.VNode {
  @view.tr([
    @view.td([@view.text(@views.time_ago(frame.now(), log.created_at))]),
    @view.td([@view.text(actor)]),
    @view.td([@view.text(log.action)]),
    @view.td([@view.text(target)]),
    @view.td([@view.text(log.details)]),
  ])
}

///|
pub fn staff_logs_page(
  frame : @views.Frame,
  logs : Array[@model.StaffLog],
  actors : Map[Int64, String],
  targets : Map[Int64, String],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for log in logs {
    rows.push(
      staff_log_row(
        frame,
        log,
        actors.get(log.actor_id).unwrap_or("deleted"),
        targets.get(log.target_id).unwrap_or("deleted"),
      ),
    )
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Staff log")]),
      @view.a(@views.safe_url("/admin"), [
        @view.text("Back to dashboard"),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div([
      @view.table([
        @view.thead([
          @view.tr([
            @view.th([@view.text("When")]),
            @view.th([@view.text("Actor")]),
            @view.th([@view.text("Action")]),
            @view.th([@view.text("Target")]),
            @view.th([@view.text("Details")]),
          ]),
        ]),
        @view.tbody(rows),
      ], attrs=[@view.attr_class("table")]),
    ], attrs=[@view.attr_class("panel")]),
  ]
  @views.page(frame, "Staff log", body)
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
    ctx.html_ok(staff_logs_page(frame, logs, actors, targets))
  }
}
