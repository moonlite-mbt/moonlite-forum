//! Notification preference labels and parsing.

///|
pub let preference_types : Array[(String, String)] = [
  ("replied", "Replies to topics you follow"),
  ("mentioned", "When someone mentions you"),
  ("group_mentioned", "When someone mentions your group"),
  ("watching_category", "When someone creates a topic in a category I watch"),
  ("watching_tag", "When someone creates a topic with a tag I watch"),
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
fn prefs_t(i18n : @view.I18n?, key : @gen.I18nKey, fallback : String) -> String {
  match i18n {
    Some(dict) => {
      let value = dict.t_msg(key)
      if value == key.key() { fallback } else { value }
    }
    None => fallback
  }
}

///|
pub fn prefs_nav(frame : Frame, active : String) -> @view.VNode {
  ui_tabs(
    [
      (frame.t_key(@gen.I18nKey::UsersPrefsTabProfile), "/preferences", active == "profile"),
      (frame.t_key(@gen.I18nKey::UsersPrefsTabNotifications), "/preferences/notifications", active == "notifications"),
      (frame.t_key(@gen.I18nKey::UsersPrefsTabSecurity), "/preferences/security", active == "security"),
    ],
    class="tabs prefs-tabs",
    tab_class="tab",
    active_class="tab-active",
  )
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
    let key = match name {
      "replied" => @gen.I18nKey::UsersPrefsTypeReplied
      "mentioned" => @gen.I18nKey::UsersPrefsTypeMentioned
      "group_mentioned" => @gen.I18nKey::UsersPrefsTypeGroupMentioned
      "watching_category" => @gen.I18nKey::UsersPrefsTypeWatchingCategory
      "watching_tag" => @gen.I18nKey::UsersPrefsTypeWatchingTag
      "liked" => @gen.I18nKey::UsersPrefsTypeLiked
      "flagged" => @gen.I18nKey::UsersPrefsTypeFlagged
      "quoted" => @gen.I18nKey::UsersPrefsTypeQuoted
      "linked" => @gen.I18nKey::UsersPrefsTypeLinked
      "edited" => @gen.I18nKey::UsersPrefsTypeEdited
      "bookmarked" => @gen.I18nKey::UsersPrefsTypeBookmarked
      "approved" => @gen.I18nKey::UsersPrefsTypeApproved
      "badge_granted" => @gen.I18nKey::UsersPrefsTypeBadgeGranted
      "private_message" => @gen.I18nKey::UsersPrefsTypePrivateMessage
      _ => @gen.I18nKey::UsersPrefsTypeReplied
    }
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
    ("0", frame.t_key(@gen.I18nKey::UsersPrefsLevelNever)),
    ("1", frame.t_key(@gen.I18nKey::UsersPrefsLevelAwayRecommended)),
    ("2", frame.t_key(@gen.I18nKey::UsersPrefsLevelAlways)),
    ("3", frame.t_key(@gen.I18nKey::UsersPrefsLevelDailyDigest)),
    ("4", frame.t_key(@gen.I18nKey::UsersPrefsLevelWeeklyDigest)),
  ]
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(frame.t_key(@gen.I18nKey::UsersPrefsTitle))]),
      ui_link_button(
        frame.t_key(@gen.I18nKey::UsersPrefsBack),
        "/preferences",
        attrs=[@view.attr_class("muted-link")],
      ),
    ], attrs=[@view.attr_class("page-header")]),
    prefs_nav(frame, "notifications"),
    @view.form_with_csrf(
      safe_url("/preferences/notifications"),
      frame.csrf_token,
      [
        @view.div([
          @view.h2([@view.text(frame.t_key(@gen.I18nKey::UsersPrefsNotifyAbout))]),
          @view.p([
            @view.text(
              frame.t_key(@gen.I18nKey::UsersPrefsHint),
            ),
          ], attrs=[@view.attr_class("hint")]),
          @view.div(checks, attrs=[@view.attr_class("checkbox-list")]),
        ], attrs=[@view.attr_class("panel")]),
        @view.div([
          @view.h2([@view.text(frame.t_key(@gen.I18nKey::UsersPrefsEmailDigest))]),
          select_field(
            "email_level",
            levels,
            label=Some(frame.t_key(@gen.I18nKey::UsersPrefsSendEmail)),
            selected=Some(user.email_level.to_string()),
          ),
          @view.p([
            @view.text(
              frame.t_key(@gen.I18nKey::UsersPrefsCurrentSetting) + email_level_label(user.email_level, i18n=Some(frame.i18n)) +
              frame.t_key(@gen.I18nKey::UsersPrefsSmtpHint),
            ),
          ], attrs=[@view.attr_class("hint")]),
        ], attrs=[@view.attr_class("panel")]),
        ui_button(frame.t_key(@gen.I18nKey::UsersPrefsSave), attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-primary"),
        ]),
      ],
      attrs=[@view.attr_class("stacked")],
    ),
  ]
  page(frame, frame.t_key(@gen.I18nKey::UsersPrefsTitle), body)
}

///|
fn email_level_label(level : Int64, i18n~ : @view.I18n? = None) -> String {
  match level {
    0 => prefs_t(i18n, @gen.I18nKey::UsersPrefsLevelNever, "Never")
    2 => prefs_t(i18n, @gen.I18nKey::UsersPrefsLevelAlways, "Always")
    3 => prefs_t(i18n, @gen.I18nKey::UsersPrefsLevelDailyDigest, "Daily digest")
    4 => prefs_t(i18n, @gen.I18nKey::UsersPrefsLevelWeeklyDigest, "Weekly digest")
    _ => prefs_t(i18n, @gen.I18nKey::UsersPrefsLevelAway, "When away")
  }
}
