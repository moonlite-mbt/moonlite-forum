//! Notification preferences: which events create an inbox entry and how
//! often the account would like an email digest.

///|
pub let preference_types : Array[(String, String)] = [
  ("replied", "Replies to topics you follow"),
  ("mentioned", "When someone mentions you"),
  ("liked", "When someone likes your post"),
  ("flagged", "When a post you follow is flagged"),
  ("badge_granted", "When you earn a badge"),
  ("private_message", "Private messages"),
]

///|
pub fn disabled_types(prefs : String) -> Array[String] {
  let names : Array[String] = []
  for part in prefs.split(",") {
    let value = part.trim()
    if !value.is_empty() {
      names.push(value.to_owned())
    }
  }
  names
}

///|
pub fn pref_disabled(prefs : String, notification_type : String) -> Bool {
  disabled_types(prefs).contains(notification_type)
}

///|
fn email_level_label(level : Int64) -> String {
  match level {
    0 => "Never"
    2 => "Always"
    _ => "When away"
  }
}

///|
pub fn notification_preferences_page(
  frame : @views.Frame,
  user : @model.User,
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let disabled = disabled_types(user.notification_prefs)
  let checks : Array[@view.VNode] = []
  for item in preference_types {
    let (name, label) = item
    checks.push(
      @view.checkbox_field(
        "notify_" + name,
        label,
        checked=!disabled.contains(name),
        errors~,
      ),
    )
  }
  let levels : Array[(String, String)] = [
    ("0", "Never"),
    ("1", "When away (recommended)"),
    ("2", "Always"),
  ]
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Notifications")]),
      @view.a(@views.safe_url("/preferences"), [
        @view.text("Back to preferences"),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.form_with_csrf(
      @views.safe_url("/preferences/notifications"),
      frame.csrf_token,
      [
        @view.div([
          @view.h2([@view.text("Notify me about")]),
          @view.p([
            @view.text(
              "Turning an event off only stops the inbox entry; the topic " +
              "still keeps your read state.",
            ),
          ], attrs=[@view.attr_class("hint")]),
          @view.div(checks, attrs=[@view.attr_class("checkbox-list")]),
        ], attrs=[@view.attr_class("panel")]),
        @view.div([
          @view.h2([@view.text("Email digest")]),
          @view.select_field(
            "email_level",
            levels,
            label=Some("Send email notifications"),
            selected=Some(user.email_level.to_string()),
          ),
          @view.p([
            @view.text(
              "Current setting: " + email_level_label(user.email_level) +
              ". Outbound mail requires SMTP configuration on the server.",
            ),
          ], attrs=[@view.attr_class("hint")]),
        ], attrs=[@view.attr_class("panel")]),
        @view.button([@view.text("Save notifications")], attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-primary"),
        ]),
      ],
      attrs=[@view.attr_class("stacked")],
    ),
  ]
  @views.page(frame, "Notifications", body)
}

///|
pub fn notification_preferences_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let frame = frame_for(state, ctx, Some(user))
    ctx.html_ok(notification_preferences_page(frame, user, Map([])))
  }
}

///|
pub fn update_notification_preferences_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let pairs = ctx.form_pairs()
    let disabled : Array[String] = []
    for item in preference_types {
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
      Some(value) => if value >= 0L && value <= 2L { value } else { 1L }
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
    ctx.flash().notice("Notification preferences saved.")
    ctx.redirect_to("/preferences/notifications")
  }
}
