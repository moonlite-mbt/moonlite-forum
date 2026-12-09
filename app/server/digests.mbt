//! Daily and weekly digest emails for members who opted into them.

///
pub async fn send_digest(state : AppState, period : String) -> Int64 {
  let level = if period == "weekly" { 4L } else { 3L }
  let window = if period == "weekly" { 7L } else { 1L }
  let cutoff = state.now_micros() - window * 86400000000L
  let repo = state.repo()
  let users = repo.all(@model.user_model(), order=Some("id"))
  let title = if period == "weekly" { "Weekly" } else { "Daily" }
  let subject = "[" + state.site_name() + "] " + title + " digest"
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
    body.write_string("Hi " + user.name + ",\n\n")
    body.write_string("Here is what happened while you were away:\n\n")
    for note in notes {
      let topic = repo.find(@model.topic_model(), note.topic_id) catch { _ => None }
      let title_of_note = match topic {
        Some(value) => value.title
        None => "a topic"
      }
      body.write_string(
        "- " + notification_summary(note) + " in \"" + title_of_note + "\"\n",
      )
    }
    body.write_string(
      "\nOpen " + state.base_url() + "/notifications to catch up.\n" +
      "Change email settings at " + state.base_url() +
      "/preferences/notifications\n",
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
      raise @controller.InvalidParam(field="period", message="unknown digest")
    }
    let sent = send_digest(state, period)
    log_staff(
      state,
      staff,
      "send_digest",
      "site",
      0L,
      period + " · " + sent.to_string() + " emails",
    )
    ctx.flash().notice(title_case(period) + " digest sent to " + sent.to_string() + " members.")
    ctx.redirect_to("/admin/emails")
  }
}

///|
fn title_case(period : String) -> String {
  if period == "weekly" { "Weekly" } else { "Daily" }
}
