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
  let listing = if rows.is_empty() {
    @view.p([@view.text(frame.t_key(@gen.I18nKey::AdminCommonEmpty))], attrs=[@view.attr_class("empty-state")])
  } else {
    @view.table([
      @view.thead([
        @view.tr([
          @view.th([@view.text(frame.t_key(@gen.I18nKey::AdminEmailsColSubject))]),
          @view.th([@view.text(frame.t_key(@gen.I18nKey::AdminEmailsColTo))]),
          @view.th([@view.text(frame.t_key(@gen.I18nKey::AdminEmailsColType))]),
          @view.th([@view.text(frame.t_key(@gen.I18nKey::AdminEmailsColStatus))]),
          @view.th([@view.text(frame.t_key(@gen.I18nKey::AdminEmailsColWhen))]),
        ]),
      ]),
      @view.tbody(rows),
    ], attrs=[@view.attr_class("table")])
  }
  admin_page(frame, "emails", frame.t_key(@gen.I18nKey::AdminEmailsTitle), [
    @view.div([
      @view.p([
        @view.text(
          frame.t_key(@gen.I18nKey::AdminEmailsDescription),
        ),
      ], attrs=[@view.attr_class("hint")]),
      @view.div([
        @view.form_with_csrf(
          safe_url("/admin/digests/daily"),
          frame.csrf_token,
          [
            @view.button([@view.text(frame.t_key(@gen.I18nKey::AdminEmailsSendDaily))], attrs=[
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
            @view.button([@view.text(frame.t_key(@gen.I18nKey::AdminEmailsSendWeekly))], attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("action-button"),
            ]),
          ],
          attrs=[@view.attr_class("inline-form")],
        ),
      ], attrs=[@view.attr_class("review-actions")]),
      listing,
    ], attrs=[@view.attr_class("panel")]),
  ])
}

///|
pub fn admin_email_page(
  frame : Frame,
  log : EmailLogView,
) -> @view.VNode {
  let body : Array[@view.VNode] = [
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
        @view.h2([@view.text(frame.t_key(@gen.I18nKey::AdminEmailsDeliveryDetail))]),
        @view.pre([@view.text(log.detail)], attrs=[@view.attr_class("email-body")]),
      ], attrs=[@view.attr_class("panel")]),
    )
  }
  admin_page(frame, "emails", log.subject, body)
}

///|
pub fn email_status_label(status : String, i18n~ : @view.I18n? = None) -> String {
  match status {
    "sent" => i18n_or(i18n, @gen.I18nKey::AdminEmailStatusDelivered, "Delivered")
    "failed" => i18n_or(i18n, @gen.I18nKey::AdminEmailStatusFailed, "Failed")
    _ => i18n_or(i18n, @gen.I18nKey::AdminEmailStatusLogged, "Logged (no SMTP configured)")
  }
}
