//! Email log views.



///|
fn email_row(frame : Frame, log : EmailLogView, now : Int64) -> @view.VNode {
  @view.tr([
    @view.td([
      @view.a(safe_url("/admin/emails/" + log.id.to_string()), [
        @view.text(log.subject),
      ]),
    ]),
    @view.td([@view.text(log.recipient)],),
    @view.td([@view.text(log.email_type)]),
    @view.td([@view.text(email_status_label(log.status, i18n=Some(frame.i18n)))]),
    @view.td([@view.text(time_ago(now, log.created_at))]),
  ])
}

///|
pub fn admin_emails_page(
  frame : Frame,
  logs : Array[EmailLogView],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for log in logs {
    rows.push(email_row(frame, log, frame.now()))
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(frame.t("admin.emails.title"))]),
      @view.a(safe_url("/admin"), [
        @view.text(frame.t("admin.common.back_dashboard")),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div([
      @view.p([
        @view.text(
          frame.t("admin.emails.description"),
        ),
      ], attrs=[@view.attr_class("hint")]),
      @view.div([
        @view.form_with_csrf(
          safe_url("/admin/digests/daily"),
          frame.csrf_token,
          [
            @view.button([@view.text(frame.t("admin.emails.send_daily"))], attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("button button-small"),
            ]),
          ],
          attrs=[@view.attr_class("inline-form")],
        ),
        @view.form_with_csrf(
          safe_url("/admin/digests/weekly"),
          frame.csrf_token,
          [
            @view.button([@view.text(frame.t("admin.emails.send_weekly"))], attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("action-button"),
            ]),
          ],
          attrs=[@view.attr_class("inline-form")],
        ),
      ], attrs=[@view.attr_class("review-actions")]),
      @view.table([
        @view.thead([
          @view.tr([
            @view.th([@view.text(frame.t("admin.emails.col.subject"))]),
            @view.th([@view.text(frame.t("admin.emails.col.to"))]),
            @view.th([@view.text(frame.t("admin.emails.col.type"))]),
            @view.th([@view.text(frame.t("admin.emails.col.status"))]),
            @view.th([@view.text(frame.t("admin.emails.col.when"))]),
          ]),
        ]),
        @view.tbody(rows),
      ], attrs=[@view.attr_class("table")]),
    ], attrs=[@view.attr_class("panel")]),
  ]
  page(frame, frame.t("admin.emails.title"), body)
}

///|
pub fn admin_email_page(
  frame : Frame,
  log : EmailLogView,
) -> @view.VNode {
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(log.subject)]),
      @view.a(safe_url("/admin/emails"), [
        @view.text(frame.t("admin.emails.back_to_log")),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div([
      @view.p([
        @view.text("To " + log.recipient + " · " + log.email_type + " · " +
          email_status_label(log.status, i18n=Some(frame.i18n))),
      ], attrs=[@view.attr_class("hint")]),
      @view.pre([@view.text(log.body)], attrs=[@view.attr_class("email-body")]),
    ], attrs=[@view.attr_class("panel")]),
  ]
  if !log.detail.is_empty() {
    body.push(
      @view.div([
        @view.h2([@view.text(frame.t("admin.emails.delivery_detail"))]),
        @view.pre([@view.text(log.detail)], attrs=[@view.attr_class("email-body")]),
      ], attrs=[@view.attr_class("panel")]),
    )
  }
  page(frame, log.subject, body)
}

///|
pub fn email_status_label(status : String, i18n~ : @view.I18n? = None) -> String {
  match status {
    "sent" => i18n_or(i18n, "admin.email.status.delivered", "Delivered")
    "failed" => i18n_or(i18n, "admin.email.status.failed", "Failed")
    _ => i18n_or(i18n, "admin.email.status.logged", "Logged (no SMTP configured)")
  }
}
