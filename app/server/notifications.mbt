//! Notification fan out and the inbox actions.

///|
/// Inserts one notification, skipping self notifications.
pub async fn notify(
  state : AppState,
  user_id : Int64,
  notification_type : String,
  topic_id : Int64,
  post_id : Int64,
  actor_id : Int64,
) -> Unit raise @record.DbError {
  if user_id == actor_id || user_id == 0L {
    return
  }
  let recipients = state.repo().all(
    @model.user_model(),
    conditions=[@record.where_eq("id", @record.Int64(user_id))],
    limit=Some(1),
  )
  for recipient in recipients {
    if pref_disabled(recipient.notification_prefs, notification_type) {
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
  ignore(state.repo().insert(@model.notification_model(), row))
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
) -> Unit raise @record.DbError {
  let repo = state.repo()
  let recipients : Array[Int64] = [topic.user_id]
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
    notify(state, user_id, "replied", topic.id, post_id, actor.id)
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
