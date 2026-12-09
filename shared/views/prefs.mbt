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


/// Translate a preference label, keeping English when no catalog is present.
fn prefs_t(i18n : @view.I18n?, key : String, fallback : String) -> String {
  match i18n {
    Some(dict) => if dict.has(key) { dict.t(key) } else { fallback }
    None => fallback
  }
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
    let key = "users.prefs.type." + name
    checks.push(
      @view.checkbox_field(
        "notify_" + name,
        prefs_t(Some(frame.i18n), key, label),
        checked=!disabled.contains(name),
        errors~,
      ),
    )
  }
  let levels : Array[(String, String)] = [
    ("0", frame.t("users.prefs.level.never")),
    ("1", frame.t("users.prefs.level.away_recommended")),
    ("2", frame.t("users.prefs.level.always")),
    ("3", frame.t("users.prefs.level.daily_digest")),
    ("4", frame.t("users.prefs.level.weekly_digest")),
  ]
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(frame.t("users.prefs.title"))]),
      @view.a(safe_url("/preferences"), [
        @view.text(frame.t("users.prefs.back")),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.form_with_csrf(
      safe_url("/preferences/notifications"),
      frame.csrf_token,
      [
        @view.div([
          @view.h2([@view.text(frame.t("users.prefs.notify_about"))]),
          @view.p([
            @view.text(
              frame.t("users.prefs.hint"),
            ),
          ], attrs=[@view.attr_class("hint")]),
          @view.div(checks, attrs=[@view.attr_class("checkbox-list")]),
        ], attrs=[@view.attr_class("panel")]),
        @view.div([
          @view.h2([@view.text(frame.t("users.prefs.email_digest"))]),
          @view.select_field(
            "email_level",
            levels,
            label=Some(frame.t("users.prefs.send_email")),
            selected=Some(user.email_level.to_string()),
          ),
          @view.p([
            @view.text(
              frame.t("users.prefs.current_setting") + email_level_label(user.email_level, i18n=Some(frame.i18n)) +
              frame.t("users.prefs.smtp_hint"),
            ),
          ], attrs=[@view.attr_class("hint")]),
        ], attrs=[@view.attr_class("panel")]),
        @view.button([@view.text(frame.t("users.prefs.save"))], attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-primary"),
        ]),
      ],
      attrs=[@view.attr_class("stacked")],
    ),
  ]
  page(frame, frame.t("users.prefs.title"), body)
}

///|
fn email_level_label(level : Int64, i18n~ : @view.I18n? = None) -> String {
  match level {
    0 => prefs_t(i18n, "users.prefs.level.never", "Never")
    2 => prefs_t(i18n, "users.prefs.level.always", "Always")
    3 => prefs_t(i18n, "users.prefs.level.daily_digest", "Daily digest")
    4 => prefs_t(i18n, "users.prefs.level.weekly_digest", "Weekly digest")
    _ => prefs_t(i18n, "users.prefs.level.away", "When away")
  }
}
