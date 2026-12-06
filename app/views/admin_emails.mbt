//! Email log views.



///|
fn email_row(log : @model.EmailLog, now : Int64) -> @view.VNode {
  @view.tr([
    @view.td([
      @view.a(safe_url("/admin/emails/" + log.id.to_string()), [
        @view.text(log.subject),
      ]),
    ]),
    @view.td([@view.text(log.recipient)],),
    @view.td([@view.text(log.email_type)]),
    @view.td([@view.text(email_status_label(log.status))]),
    @view.td([@view.text(time_ago(now, log.created_at))]),
  ])
}

///|
pub fn admin_emails_page(
  frame : Frame,
  logs : Array[@model.EmailLog],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for log in logs {
    rows.push(email_row(log, frame.now()))
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Email log")]),
      @view.a(safe_url("/admin"), [
        @view.text("Back to dashboard"),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div([
      @view.p([
        @view.text(
          "Notification emails are written here before delivery. Without " +
          "SMTP_HOST they stay in the log so local development never sends " +
          "real mail.",
        ),
      ], attrs=[@view.attr_class("hint")]),
      @view.table([
        @view.thead([
          @view.tr([
            @view.th([@view.text("Subject")]),
            @view.th([@view.text("To")]),
            @view.th([@view.text("Type")]),
            @view.th([@view.text("Status")]),
            @view.th([@view.text("When")]),
          ]),
        ]),
        @view.tbody(rows),
      ], attrs=[@view.attr_class("table")]),
    ], attrs=[@view.attr_class("panel")]),
  ]
  page(frame, "Email log", body)
}

///|
pub fn admin_email_page(
  frame : Frame,
  log : @model.EmailLog,
) -> @view.VNode {
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(log.subject)]),
      @view.a(safe_url("/admin/emails"), [
        @view.text("Back to the log"),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div([
      @view.p([
        @view.text("To " + log.recipient + " · " + log.email_type + " · " +
          email_status_label(log.status)),
      ], attrs=[@view.attr_class("hint")]),
      @view.pre([@view.text(log.body)], attrs=[@view.attr_class("email-body")]),
    ], attrs=[@view.attr_class("panel")]),
  ]
  if !log.detail.is_empty() {
    body.push(
      @view.div([
        @view.h2([@view.text("Delivery detail")]),
        @view.pre([@view.text(log.detail)], attrs=[@view.attr_class("email-body")]),
      ], attrs=[@view.attr_class("panel")]),
    )
  }
  page(frame, log.subject, body)
}

///|
pub fn email_status_label(status : String) -> String {
  match status {
    "sent" => "Delivered"
    "failed" => "Failed"
    _ => "Logged (no SMTP configured)"
  }
}
