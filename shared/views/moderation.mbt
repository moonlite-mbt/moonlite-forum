//! moderation views.

///|
pub fn staff_logs_page(
  frame : Frame,
  logs : Array[StaffLogView],
  actors : Map[Int64, String],
  targets : Map[Int64, String],
) -> @view.VNode {
  let headers = [
    frame.t_key(@gen.I18nKey::AdminModerationColWhen),
    frame.t_key(@gen.I18nKey::AdminModerationColActor),
    frame.t_key(@gen.I18nKey::AdminModerationColAction),
    frame.t_key(@gen.I18nKey::AdminModerationColTarget),
    frame.t_key(@gen.I18nKey::AdminModerationColDetails),
  ]
  let rows : Array[Array[@view.VNode]] = []
  for log in logs {
    rows.push(
      staff_log_row(
        frame,
        log,
        actors.get(log.actor_id).unwrap_or(frame.t_key(@gen.I18nKey::AdminModerationDeleted)),
        targets.get(log.target_id).unwrap_or(frame.t_key(@gen.I18nKey::AdminModerationDeleted)),
      ),
    )
  }
  let listing = if rows.is_empty() {
    @view.p([@view.text(frame.t_key(@gen.I18nKey::AdminCommonEmpty))], attrs=[@view.attr_class("empty-state")])
  } else {
    ui_table(headers, rows, attrs=[@view.attr_class("table")])
  }
  admin_page(frame, "logs", frame.t_key(@gen.I18nKey::AdminModerationTitle), [
    @view.div([listing], attrs=[@view.attr_class("panel")]),
  ])
}

///|
fn staff_log_row(
  frame : Frame,
  log : StaffLogView,
  actor : String,
  target : String,
) -> Array[@view.VNode] {
  [
    @view.text(time_ago(frame.now(), log.created_at)),
    @view.text(actor),
    @view.text(log.action),
    @view.text(target),
    @view.text(log.details),
  ]
}

///|
pub fn sanction_state(user : AuthorView, now : Int64) -> String {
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
