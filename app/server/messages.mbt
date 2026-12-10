//! Private messages reuse topics with the `private_message` archetype; access
//! is limited to the participants (and administrators).

///|
pub async fn private_participant(
  state : AppState,
  topic_id : Int64,
  user_id : Int64,
) -> Bool raise @record.DbError {
  let rows = state.repo().all(
    @gen.topic_user_model(),
    conditions=[
      @record.where_eq("topic_id", @record.Int64(topic_id)),
      @record.where_eq("user_id", @record.Int64(user_id)),
    ],
    limit=Some(1),
  )
  !rows.is_empty()
}

///|
pub async fn can_view_private_topic(
  state : AppState,
  viewer : @gen.User?,
  topic : @gen.Topic,
) -> Bool raise @record.DbError {
  match viewer {
    Some(user) =>
      if user.admin || topic.user_id == user.id {
        true
      } else {
        private_participant(state, topic.id, user.id)
      }
    None => false
  }
}

///|
async fn message_participants(
  state : AppState,
  topic : @gen.Topic,
) -> Array[@gen.User] raise @record.DbError {
  let repo = state.repo()
  let rows = repo.all(
    @gen.topic_user_model(),
    conditions=[@record.where_eq("topic_id", @record.Int64(topic.id))],
  )
  let users : Array[@gen.User] = []
  for row in rows {
    match repo.find(@gen.user_model(), row.user_id) {
      Some(user) => users.push(user)
      None => ()
    }
  }
  users
}

///|
pub fn messages_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let repo = state.repo()
    let memberships = repo.all(
      @gen.topic_user_model(),
      conditions=[@record.where_eq("user_id", @record.Int64(user.id))],
    )
    let ids : Array[@record.SqlValue] = []
    for membership in memberships {
      ids.push(@record.Int64(membership.topic_id))
    }
    let topics : Array[@gen.Topic] = []
    if !ids.is_empty() {
      for topic in repo.all(
        @gen.topic_model(),
        conditions=[
          @record.where_in("id", ids),
          @record.where_eq("archetype", @record.Text("private_message")),
          @record.where_eq("deleted", @record.Bool(false)),
        ],
        order=Some("last_posted_at"),
        direction=@record.Desc,
      ) {
        topics.push(topic)
      }
    }
    let entries : Array[(@views.TopicView, Array[@views.AuthorView], Bool)] = []
    for topic in topics {
      let participants = message_participants(state, topic)
      let mut read = 0L
      for membership in memberships {
        if membership.topic_id == topic.id {
          read = membership.last_read_post_number
        }
      }
      entries.push((view_topic(topic), view_authors(participants), read < topic.highest_post_number))
    }
    let frame = frame_for(state, ctx, Some(user))
    ctx.html_ok(@views.messages_page(frame, entries))
  }
}

///|
pub fn new_message_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let frame = frame_for(state, ctx, Some(user))
    ctx.html_ok(@views.new_message_page(frame, Map([]), "", "", ""))
  }
}

///|
fn parse_recipients(value : String) -> Array[String] {
  let names : Array[String] = []
  for part in value.replace_all(old=",", new=" ").split(" ") {
    let name = part.trim().to_owned()
    if !name.is_empty() && !names.contains(name) {
      names.push(name)
    }
  }
  names
}

///|
pub fn create_message_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    ensure_can_post(state, user)
    let pairs = ctx.form_pairs()
    let recipients_raw = form_text(pairs, "recipients").trim().to_owned()
    let title = form_text(pairs, "title").trim().to_owned()
    let raw = form_text(pairs, "raw").trim().to_owned()
    let repo = state.repo()
    let errors : Array[(String, String)] = []
    let recipients : Array[@gen.User] = []
    for name in parse_recipients(recipients_raw) {
      if name == user.username {
        continue
      }
      match user_by_username(state, name) {
        Some(recipient) => recipients.push(recipient)
        None => errors.push(("recipients", t_args_req_key(ctx.request(), @gen.I18nKey::ServerErrorNoUserNamed, Map([("username", name)]))))
      }
    }
    if recipients.is_empty() {
      errors.push(("recipients", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNoRecipients)))
    }
    if title.length() < 3 {
      errors.push(("title", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorTitleTooShort)))
    }
    if raw.is_empty() {
      errors.push(("raw", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCannotBeEmpty)))
    }
    if !errors.is_empty() {
      let frame = frame_for(state, ctx, Some(user))
      return ctx.html(
        @http.Status::unprocessable_entity(),
        @views.new_message_page(frame, @views.errors_map(errors), recipients_raw, title, raw),
      )
    }
    let now = state.now_micros()
    let message_category = match category_by_slug(state, "messages") {
      Some(value) => value
      None => {
        let row : @gen.Category = {
          id: 0L,
          name: "Messages",
          slug: "messages",
          color: "6B7280",
          description: "Private message container (hidden).",
          position: 99L,
          topic_count: 0L,
          post_count: 0L,
          created_at: now,
          parent_id: 0L,
          topic_template: "",
        }
        let inserted = repo.insert(@gen.category_model(), row) catch {
          err => raise @controller.Conflict(@record.DbError::message(err))
        }
        let category_id = match inserted {
          Some(value) => value
          None => raise @controller.Conflict("could not create the message category")
        }
        {
          id: category_id,
          name: "Messages",
          slug: "messages",
          color: "6B7280",
          description: "Private message container (hidden).",
          position: 99L,
          topic_count: 0L,
          post_count: 0L,
          created_at: now,
          parent_id: 0L,
          topic_template: "",
        }
      }
    }
    let slug = {
      let value = @core.slugify(title)
      if value.is_empty() { "message" } else { value }
    }
    let cooked = render_post_html(raw)
    let words = @markdown.word_count(raw).to_int64()
    let excerpt = @core.truncate(@markdown.plain_text(raw), 180)
    let topic : @gen.Topic = {
      id: 0L,
      title,
      slug,
      category_id: message_category.id,
      user_id: user.id,
      posts_count: 1L,
      reply_count: 0L,
      like_count: 0L,
      views: 0L,
      highest_post_number: 1L,
      last_posted_at: now,
      created_at: now,
      updated_at: now,
      pinned: false,
      closed: false,
      archived: false,
      deleted: false,
      excerpt,
      archetype: "private_message",
      slow_mode_seconds: 0L,
      split_from_topic_id: 0L,
      accepted_post_id: 0L,
      pinned_globally: false,
    }
    let inserted_topic = repo.insert(@gen.topic_model(), topic) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    let topic_id = match inserted_topic {
      Some(value) => value
      None => raise @controller.Conflict("could not create the message")
    }
    let post : @gen.Post = {
      id: 0L,
      topic_id,
      user_id: user.id,
      post_number: 1L,
      raw,
      cooked,
      reply_to_post_number: 0L,
      like_count: 0L,
      reads: 0L,
      word_count: words,
      version: 1L,
      deleted: false,
      created_at: now,
      updated_at: now,
      wiki: false,
      post_type: 1L,
    }
    let inserted_post = repo.insert(@gen.post_model(), post) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    let post_id = match inserted_post {
      Some(value) => value
      None => 0L
    }
    sync_post_polls(state, post_id, raw) catch { _ => () }
    let add_participant = async fn(participant : @gen.User, read : Int64) {
      ignore(
        repo.insert(
          @gen.topic_user_model(),
          {
            id: 0L,
            topic_id,
            user_id: participant.id,
            last_read_post_number: read,
            notification_level: 3L,
            bookmarked: false,
            created_at: now,
            updated_at: now,
            bookmark_name: "",
            bookmark_reminder_at: 0L,
            bookmark_reminder_sent: false,
          },
        ),
      )
    }
    add_participant(user, 1L)
    for recipient in recipients {
      add_participant(recipient, 0L)
    }
    ignore(
      repo.execute("UPDATE users SET topic_count = topic_count + 1 WHERE id = ?", [
        @record.Int64(user.id),
      ]),
    )
    ignore(
      repo.execute("UPDATE users SET post_count = post_count + 1 WHERE id = ?", [
        @record.Int64(user.id),
      ]),
    )
    for recipient in recipients {
      notify(
        state,
        recipient.id,
        "private_message",
        topic_id,
        post_id,
        user.id,
      ) catch {
        _ => ()
      }
    }
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashMessageSent))
    ctx.redirect_to("/t/" + slug + "/" + topic_id.to_string())
  }
}
