//! Notification preferences: which events create an inbox entry and how
//! often the account would like an email digest.

///|
pub fn notification_preferences_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let frame = frame_for(state, ctx, Some(user))
    ctx.html_ok(@views.notification_preferences_page(frame, view_author(user), Map([])))
  }
}

///|
pub fn update_notification_preferences_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let pairs = ctx.form_pairs()
    let disabled : Array[String] = []
    for item in @views.preference_types {
      let (name, _) = item
      if !form_checkbox(pairs, "notify_" + name) {
        disabled.push(name)
      }
    }
    let mut prefs = ""
    for name in disabled {
      if !prefs.is_empty() {
        prefs = prefs + ","
      }
      prefs = prefs + name
    }
    let email_level = match form_int(pairs, "email_level") {
      Some(value) => if value >= 0L && value <= 4L { value } else { 1L }
      None => 1L
    }
    ignore(
      state.repo().execute(
        "UPDATE users SET notification_prefs = ?, email_level = ? WHERE id = ?",
        [
          @record.Text(prefs),
          @record.Int64(email_level),
          @record.Int64(user.id),
        ],
      ),
    )
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashNotificationPrefsSaved))
    ctx.redirect_to("/preferences/notifications")
  }
}
