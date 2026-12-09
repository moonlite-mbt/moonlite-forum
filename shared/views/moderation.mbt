//! moderation views.

///|
pub fn staff_logs_page(
  frame : Frame,
  logs : Array[StaffLogView],
  actors : Map[Int64, String],
  targets : Map[Int64, String],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for log in logs {
    rows.push(
      staff_log_row(
        frame,
        log,
        actors.get(log.actor_id).unwrap_or(frame.t("admin.moderation.deleted")),
        targets.get(log.target_id).unwrap_or(frame.t("admin.moderation.deleted")),
      ),
    )
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(frame.t("admin.moderation.title"))]),
      @view.a(safe_url("/admin"), [
        @view.text(frame.t("admin.common.back_dashboard")),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div([
      @view.table([
        @view.thead([
          @view.tr([
            @view.th([@view.text(frame.t("admin.moderation.col.when"))]),
            @view.th([@view.text(frame.t("admin.moderation.col.actor"))]),
            @view.th([@view.text(frame.t("admin.moderation.col.action"))]),
            @view.th([@view.text(frame.t("admin.moderation.col.target"))]),
            @view.th([@view.text(frame.t("admin.moderation.col.details"))]),
          ]),
        ]),
        @view.tbody(rows),
      ], attrs=[@view.attr_class("table")]),
    ], attrs=[@view.attr_class("panel")]),
  ]
  page(frame, frame.t("admin.moderation.title"), body)
}

///|
fn staff_log_row(
  frame : Frame,
  log : StaffLogView,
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
