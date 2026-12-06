//! moderation views.

///|
pub fn staff_logs_page(
  frame : Frame,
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
      @view.a(safe_url("/admin"), [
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
  page(frame, "Staff log", body)
}

///|
fn staff_log_row(
  frame : Frame,
  log : @model.StaffLog,
  actor : String,
  target : String,
) -> @view.VNode {
  @view.tr([
    @view.td([@view.text(time_ago(frame.now(), log.created_at))]),
    @view.td([@view.text(actor)]),
    @view.td([@view.text(log.action)]),
    @view.td([@view.text(target)]),
    @view.td([@view.text(log.details)]),
  ])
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
