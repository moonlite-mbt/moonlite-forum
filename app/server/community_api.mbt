//! Small JSON endpoints used by the progressive front end: composer preview,
//! search suggestions and the notification bell poller.

///|
pub fn preview_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let raw = form_text(ctx.form_pairs(), "raw")
    let cooked = render_preview_html(raw)
    ctx.json_response(
      @http.Status::ok(),
      Json::object(Map([
        ("cooked", Json::string(cooked)),
        (
          "words",
          Json::number(@markdown.word_count(raw).to_double()),
        ),
      ])),
    )
  }
}

///|
fn suggestion(kind : String, label : String, href : String) -> Json {
  Json::object(Map([
    ("kind", Json::string(kind)),
    ("label", Json::string(label)),
    ("href", Json::string(href)),
  ]))
}

///|
pub fn autocomplete_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let hidden = hidden_category_ids(state, viewer) catch { _ => [] }
    let raw_query = ctx.query_param("q").unwrap_or("").trim().to_owned()
    let items : Array[Json] = []
    if raw_query.length() >= 1 {
      let clean_term = if raw_query.has_prefix("@") || raw_query.has_prefix("#") {
        strip_leading_sigil(raw_query, raw_query.to_array()[0])
      } else if raw_query.to_lower().has_prefix("category:") {
        let chars = raw_query.to_array()
        chars_slice(chars, 9, chars.length()).trim().to_owned()
      } else {
        raw_query
      }
      if !clean_term.is_empty() {
        let pattern = "%" + clean_term + "%"
        let repo = state.repo()
        let seen : Array[Int64] = []
        let users : Array[@gen.User] = []
        for user in repo.all(
          @gen.user_model(),
          conditions=[@record.where_like("username", pattern)],
          limit=Some(4),
        ) {
          users.push(user)
          seen.push(user.id)
        }
        for user in repo.all(
          @gen.user_model(),
          conditions=[@record.where_like("name", pattern)],
          limit=Some(4),
        ) {
          if !seen.contains(user.id) {
            users.push(user)
            seen.push(user.id)
          }
        }
        for user in users {
          items.push(
            suggestion(
              "user",
              "@" + user.username,
              "/u/" + user.username,
            ),
          )
        }
        if !raw_query.has_prefix("@") && !raw_query.has_prefix("#") {
          for topic in repo.all(
            @gen.topic_model(),
            conditions=[
              @record.where_like("title", pattern),
              @record.where_eq("archetype", @record.Text("regular")),
              @record.where_eq("deleted", @record.Bool(false)),
            ],
            order=Some("last_posted_at"),
            direction=@record.Desc,
            limit=Some(12),
          ) {
            if !hidden.contains(topic.category_id) {
              items.push(
                suggestion("topic", topic.title, topic_path(topic)),
              )
              if items.length() >= 10 {
                break
              }
            }
          }
          let lower_clean = ascii_lower(clean_term)
          for cat in all_categories(state) {
            if !hidden.contains(cat.id) &&
              (ascii_lower(cat.slug).contains(lower_clean) ||
              ascii_lower(cat.name).contains(lower_clean)) {
              items.push(
                suggestion("category", "category:" + cat.slug, "/c/" + cat.slug),
              )
            }
          }
        }
        if !raw_query.has_prefix("@") {
          for tag in repo.all(
            @gen.tag_model(),
            conditions=[@record.where_like("name", pattern)],
            order=Some("topic_count"),
            direction=@record.Desc,
            limit=Some(3),
          ) {
            items.push(suggestion("tag", "#" + tag.name, "/tag/" + tag.name))
          }
        }
      }
    }
    ctx.json_response(
      @http.Status::ok(),
      Json::object(Map([("items", Json::array(items))])),
    )
  }
}

///|
fn notification_summary_of(
  notification : @gen.Notification,
  locale~ : String = "en",
) -> String {
  let dict = i18n_for(locale)
  match notification.notification_type {
    "replied" => dict.t_msg(@gen.I18nKey::ServerNotificationReplied)
    "mentioned" => dict.t_msg(@gen.I18nKey::ServerNotificationMentioned)
    "group_mentioned" => dict.t_msg(@gen.I18nKey::ServerNotificationGroupMentioned)
    "watching_category" => dict.t_msg(@gen.I18nKey::ServerNotificationWatchingCategory)
    "watching_tag" => dict.t_msg(@gen.I18nKey::ServerNotificationWatchingTag)
    "liked" => dict.t_msg(@gen.I18nKey::ServerNotificationLiked)
    "flagged" => dict.t_msg(@gen.I18nKey::ServerNotificationFlagged)
    "badge_granted" => dict.t_msg(@gen.I18nKey::ServerNotificationBadgeGranted)
    "private_message" => dict.t_msg(@gen.I18nKey::ServerNotificationPrivateMessage)
    "solved" => dict.t_msg(@gen.I18nKey::ServerNotificationSolved)
    "reacted" => dict.t_msg(@gen.I18nKey::ServerNotificationReacted)
    "bookmark_reminder" => dict.t_msg(@gen.I18nKey::ServerNotificationBookmarkReminder)
    _ => dict.t_msg(@gen.I18nKey::ServerNotificationDefault)
  }
}

///|
pub fn notifications_json_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    process_due_timers(state)
    let user = require_user(state, ctx.request())
    let repo = state.repo()
    let unread = repo.raw_query(
      @model.count_row_model(),
      "SELECT COUNT(*) FROM notifications WHERE user_id = ? AND read = FALSE",
      [@record.Int64(user.id)],
    )
    let unread_count = match unread {
      [row, ..] => row.value
      [] => 0L
    }
    let recent = repo.all(
      @gen.notification_model(),
      conditions=[@record.where_eq("user_id", @record.Int64(user.id))],
      order=Some("id"),
      direction=@record.Desc,
      limit=Some(6),
    )
    let actors = repo.preload_belongs_to(recent, @model.notification_actor())
    let topic_ids : Array[@record.SqlValue] = []
    for notification in recent {
      if notification.topic_id > 0L &&
        !topic_ids.contains(@record.Int64(notification.topic_id)) {
        topic_ids.push(@record.Int64(notification.topic_id))
      }
    }
    let topics : Map[Int64, @gen.Topic] = Map([])
    if !topic_ids.is_empty() {
      for topic in repo.all(
        @gen.topic_model(),
        conditions=[@record.where_in("id", topic_ids)],
      ) {
        topics[topic.id] = topic
      }
    }
    let items : Array[Json] = []
    for notification in recent {
      let actor = match actors.get_one(notification) {
        Some(value) => value.username
        None => "someone"
      }
      let href = {
        let found = topics.get(notification.topic_id)
        match found {
          Some(topic) => topic_path(topic)
          None => "/notifications"
        }
      }
      items.push(
        Json::object(Map([
          ("id", Json::number(notification.id.to_double())),
          ("type", Json::string(notification.notification_type)),
          ("summary", Json::string(notification_summary_of(notification, locale=locale_for(ctx.request())))),
          ("actor", Json::string(actor)),
          ("href", Json::string(href)),
          ("read", Json::boolean(notification.read)),
          (
            "created_at",
            Json::string(@core.format_utc_timestamp(notification.created_at)),
          ),
        ])),
      )
    }
    ctx.json_response(
      @http.Status::ok(),
      Json::object(Map([
        ("unread", Json::number(unread_count.to_double())),
        ("items", Json::array(items)),
      ])),
    )
  }
}
