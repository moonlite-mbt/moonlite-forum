//! Notification fan out and the inbox actions.

///|
/// True when `user_id` muted `muted_user_id`, which stops their notifications.
pub async fn muted_between(
  state : AppState,
  user_id : Int64,
  muted_user_id : Int64,
) -> Bool {
  let rows = state.repo().all(
    @model.muted_user_model(),
    conditions=[
      @record.where_eq("user_id", @record.Int64(user_id)),
      @record.where_eq("muted_user_id", @record.Int64(muted_user_id)),
    ],
    limit=Some(1),
  ) catch {
    _ => []
  }
  !rows.is_empty()
}

///|
/// Inserts one notification, skipping self notifications.
pub async fn notify(
  state : AppState,
  user_id : Int64,
  notification_type : String,
  topic_id : Int64,
  post_id : Int64,
  actor_id : Int64,
  locale~ : String = "en",
) -> Unit {
  if user_id == actor_id || user_id == 0L {
    return
  }
  if muted_between(state, user_id, actor_id) {
    return
  }
  let recipients = state.repo().all(
    @model.user_model(),
    conditions=[@record.where_eq("id", @record.Int64(user_id))],
    limit=Some(1),
  )
  for recipient in recipients {
    if @views.pref_disabled(recipient.notification_prefs, notification_type) {
      return
    }
  }
  let row : @model.Notification = {
    id: 0L,
    user_id,
    notification_type,
    topic_id,
    post_id,
    actor_id,
    read: false,
    created_at: state.now_micros(),
  }
  let inserted = state.repo().insert(@model.notification_model(), row) catch {
    _ => None
  }
  let notification_id = match inserted {
    Some(value) => value
    None => 0L
  }
  // Real time fan out. Failures are never fatal for the write path.
  let repo = state.repo()
  let found_actor = repo.find(@model.user_model(), actor_id) catch { _ => None }
  let actor_name = match found_actor {
    Some(value) => value.username
    None => i18n_for(locale).t_msg(@gen.I18nKey::ServerCommonSomeone)
  }
  let found_topic = repo.find(@model.topic_model(), topic_id) catch { _ => None }
  let topic_title = match found_topic {
    Some(value) => value.title
    None => i18n_for(locale).t_msg(@gen.I18nKey::ServerCommonTopicFallback)
  }
  let href = if topic_id > 0L {
    "/t/" + @core.slugify(topic_title) + "/" + topic_id.to_string()
  } else {
    "/notifications"
  }
  let unread = repo.raw_query(
    @model.count_row_model(),
    "SELECT COUNT(*) FROM notifications WHERE user_id = ? AND read = FALSE",
    [@record.Int64(user_id)],
  ) catch {
    _ => []
  }
  let unread_count = match unread {
    [count, ..] => count.value
    [] => 0L
  }
  let payload : Array[(String, Json)] = [
    ("id", Json::number(notification_id.to_double())),
    ("type", Json::string(notification_type)),
    ("summary", Json::string(notification_summary_of(row, locale=locale))),
    ("actor", Json::string(actor_name)),
    ("href", Json::string(href)),
    ("unread", Json::number(unread_count.to_double())),
    ("read", Json::boolean(false)),
    (
      "created_at",
      Json::string(@core.format_utc_timestamp(row.created_at)),
    ),
  ]
  @cable.publish_json(
    state.broadcaster(),
    notification_topic(user_id),
    Json::object(Map(payload)),
  ) catch {
    _ => ()
  }
  match recipients {
    [recipient, ..] =>
      notification_email(
        state,
        recipient,
        notification_type,
        actor_name,
        topic_title,
        href,
        locale=locale,
      )
    [] => ()
  }
}

///|
/// Usernames mentioned as `@name` in a post body.
pub fn mentioned_usernames(raw : String) -> Array[String] {
  let names : Array[String] = []
  let chars = raw.to_array()
  let total = chars.length()
  let mut i = 0
  while i < total {
    if chars[i] == '@' && (i == 0 || !is_word_char(chars[i - 1])) {
      let start = i + 1
      let mut end = start
      while end < total && is_word_char(chars[end]) {
        end = end + 1
      }
      if end > start {
        let name = StringBuilder()
        let mut j = start
        while j < end {
          name.write_char(chars[j].to_ascii_lowercase())
          j = j + 1
        }
        let value = name.to_string()
        if !names.contains(value) && names.length() < 10 {
          names.push(value)
        }
      }
      i = end
      continue
    }
    i = i + 1
  }
  names
}

///|
fn is_word_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9') || ch == '_'
}

///|
/// Fans a reply out to the topic author, the quoted author and watchers, then
/// mentions separately.
pub async fn notify_reply(
  state : AppState,
  topic : @model.Topic,
  post_id : Int64,
  actor : @model.User,
  raw : String,
  reply_to_post_number : Int64,
) -> Unit {
  let repo = state.repo()
  let recipients : Array[Int64] = [topic.user_id]
  let mut quoted_user = 0L
  if reply_to_post_number > 0L {
    let parents = repo.all(
      @model.post_model(),
      conditions=[
        @record.where_eq("topic_id", @record.Int64(topic.id)),
        @record.where_eq("post_number", @record.Int64(reply_to_post_number)),
      ],
      limit=Some(1),
    )
    for parent in parents {
      quoted_user = parent.user_id
      if !recipients.contains(parent.user_id) {
        recipients.push(parent.user_id)
      }
    }
  }
  let watchers = repo.all(
    @model.topic_user_model(),
    conditions=[
      @record.where_eq("topic_id", @record.Int64(topic.id)),
      @record.where_gte("notification_level", @record.Int64(2L)),
    ],
  )
  for watcher in watchers {
    if !recipients.contains(watcher.user_id) {
      recipients.push(watcher.user_id)
    }
  }
  for user_id in recipients {
    let kind = if user_id == quoted_user { "quoted" } else { "replied" }
    notify(state, user_id, kind, topic.id, post_id, actor.id)
  }
  let names = mentioned_usernames(raw)
  if !names.is_empty() {
    let values : Array[@record.SqlValue] = []
    for name in names {
      values.push(@record.Text(name))
    }
    let mentioned = repo.all(
      @model.user_model(),
      conditions=[@record.where_in("username", values)],
    )
    for user in mentioned {
      if !recipients.contains(user.id) {
        notify(state, user.id, "mentioned", topic.id, post_id, actor.id)
      }
    }
  }
}

///|
/// Notifies authors of topics linked as `/t/slug/:id` in a post body.
pub async fn notify_linked(
  state : AppState,
  source_topic : @model.Topic,
  post_id : Int64,
  actor : @model.User,
  raw : String,
) -> Unit {
  let repo = state.repo()
  let ids : Array[Int64] = []
  let mut rest = raw
  while true {
    match rest.find("/t/") {
      Some(at) => {
        let tail = rest[at.to_int() + 3:].to_owned()
        match tail.find("/") {
          Some(slug_end) => {
            let after_slug = tail[slug_end.to_int() + 1:].to_owned()
            let chars = after_slug.to_array()
            let mut id_end = 0
            while id_end < chars.length() && chars[id_end] >= '0' && chars[id_end] <= '9' {
              id_end = id_end + 1
            }
            let digits = after_slug[:id_end].to_owned()
            let id = @string.parse_int64(digits) catch { _ => 0L }
            if id > 0L && id != source_topic.id && !ids.contains(id) {
              ids.push(id)
            }
            rest = after_slug[id_end:].to_owned()
          }
          None => break
        }
      }
      None => break
    }
  }
  for id in ids {
    let found = repo.find(@model.topic_model(), id) catch { _ => None }
    match found {
      Some(target) =>
        notify(state, target.user_id, "linked", target.id, post_id, actor.id)
      None => ()
    }
  }
}
