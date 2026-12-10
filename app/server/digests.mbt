//! Daily and weekly digest emails for members who opted into them.

///
pub async fn send_digest(state : AppState, period : String, locale~ : String = "en") -> Int64 {
  let dict = i18n_for(locale)
  let level = if period == "weekly" { 4L } else { 3L }
  let window = if period == "weekly" { 7L } else { 1L }
  let cutoff = state.now_micros() - window * 86400000000L
  let repo = state.repo()
  let users = repo.all(@model.user_model(), order=Some("id"))
  let title = if period == "weekly" { dict.t_msg(@gen.I18nKey::ServerEmailDigestWeekly) } else { dict.t_msg(@gen.I18nKey::ServerEmailDigestDaily) }
  let subject = dict.t_args(@gen.I18nKey::ServerEmailDigestSubject.key(), Map([("site", state.site_name()), ("period", title)]))
  let mut sent = 0L
  for user in users {
    if user.email_level != level || user.email.is_empty() {
      continue
    }
    let notes = repo.all(
      @model.notification_model(),
      conditions=[
        @record.where_eq("user_id", @record.Int64(user.id)),
        @record.where_eq("read", @record.Bool(false)),
        @record.where_gte("created_at", @record.TimestampUtc(cutoff)),
      ],
      order=Some("id"),
      limit=Some(50),
    )
    if notes.is_empty() {
      continue
    }
    let body = StringBuilder()
    body.write_string(dict.t_args(@gen.I18nKey::ServerEmailGreeting.key(), Map([("name", user.name)])))
    body.write_string(dict.t_msg(@gen.I18nKey::ServerEmailDigestIntro))
    for note in notes {
      let topic = repo.find(@model.topic_model(), note.topic_id) catch { _ => None }
      let title_of_note = match topic {
        Some(value) => value.title
        None => dict.t_msg(@gen.I18nKey::ServerEmailUnknownTopic)
      }
      body.write_string(
        dict.t_args(@gen.I18nKey::ServerEmailDigestItem.key(), Map([("summary", notification_summary(note, locale=locale)), ("topic", title_of_note)])),
      )
    }
    body.write_string(
      dict.t_args(@gen.I18nKey::ServerEmailDigestFooterOpen.key(), Map([("base", state.base_url())])) +
      dict.t_args(@gen.I18nKey::ServerEmailDigestFooterSettings.key(), Map([("base", state.base_url())])),
    )
    let id = send_email(
      state,
      user.id,
      user.email,
      "digest_" + period,
      subject,
      body.to_string(),
    )
    if id > 0L {
      sent = sent + 1L
      for note in notes {
        ignore(
          repo.execute("UPDATE notifications SET read = TRUE WHERE id = ?", [
            @record.Int64(note.id),
          ]),
        )
      }
    }
  }
  sent
}

///|
pub fn send_digest_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let period = ctx.param_required("period")
    if period != "daily" && period != "weekly" {
      raise @controller.InvalidParam(field="period", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorUnknownDigest))
    }
    let sent = send_digest(state, period, locale=locale_for(ctx.request()))
    log_staff(
      state,
      staff,
      "send_digest",
      "site",
      0L,
      period + " · " + sent.to_string() + " emails",
    )
    ctx.flash().notice(t_args_req_key(ctx.request(), @gen.I18nKey::ServerFlashDigestSent, Map([("period", t_req_key(ctx.request(), if period == "weekly" { @gen.I18nKey::ServerEmailDigestWeekly } else { @gen.I18nKey::ServerEmailDigestDaily })), ("count", sent.to_string())])))
    ctx.redirect_to("/admin/emails")
  }
}

///|

