//! Notification preference labels and parsing.

///|
pub let preference_types : Array[(String, String)] = [
  ("replied", "Replies to topics you follow"),
  ("mentioned", "When someone mentions you"),
  ("liked", "When someone likes your post"),
  ("flagged", "When a post you follow is flagged"),
  ("quoted", "When someone quotes your post"),
  ("linked", "When someone links to your topic"),
  ("edited", "When a post you follow is edited"),
  ("bookmarked", "When someone bookmarks your topic"),
  ("approved", "When a moderator approves your post or account"),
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
pub fn notification_preferences_page(
  frame : Frame,
  user : AuthorView,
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
    ("3", "Daily digest"),
    ("4", "Weekly digest"),
  ]
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Notifications")]),
      @view.a(safe_url("/preferences"), [
        @view.text("Back to preferences"),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.form_with_csrf(
      safe_url("/preferences/notifications"),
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
  page(frame, "Notifications", body)
}

///|
fn email_level_label(level : Int64) -> String {
  match level {
    0 => "Never"
    2 => "Always"
    3 => "Daily digest"
    4 => "Weekly digest"
    _ => "When away"
  }
}
