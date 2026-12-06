//! Private messages reuse topics with the `private_message` archetype; access
//! is limited to the participants (and administrators).

///|
pub async fn private_participant(
  state : AppState,
  topic_id : Int64,
  user_id : Int64,
) -> Bool raise @record.DbError {
  let rows = state.repo().all(
    @model.topic_user_model(),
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
  viewer : @model.User?,
  topic : @model.Topic,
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
  topic : @model.Topic,
) -> Array[@model.User] raise @record.DbError {
  let repo = state.repo()
  let rows = repo.all(
    @model.topic_user_model(),
    conditions=[@record.where_eq("topic_id", @record.Int64(topic.id))],
  )
  let users : Array[@model.User] = []
  for row in rows {
    match repo.find(@model.user_model(), row.user_id) {
      Some(user) => users.push(user)
      None => ()
    }
  }
  users
}

///|
pub fn messages_page(
  frame : @views.Frame,
  entries : Array[(@model.Topic, Array[@model.User], Bool)],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for entry in entries {
    let (topic, participants, unread) = entry
    let names : Array[@view.VNode] = []
    for user in participants {
      names.push(
        @view.span([@view.text(user.username)], attrs=[
          @view.attr_class("participant-chip"),
        ]),
      )
    }
    rows.push(
      @view.a(@views.safe_url(@views.topic_path(topic)), [
        @view.div([
          @view.div([
            @view.text(topic.title),
            if unread {
              @view.span([@view.text("new")], attrs=[
                @view.attr_class("unread-badge"),
              ])
            } else {
              @view.VNode::Empty
            },
          ], attrs=[@view.attr_class("message-title")]),
          @view.div([
            @view.span([@view.text(@views.pluralize(topic.reply_count, "reply", "replies"))]),
            @view.text(" · "),
            @view.text(@views.time_ago(frame.now(), topic.last_posted_at)),
            @view.text(" · "),
          ], attrs=[@view.attr_class("topic-meta")]),
        ], attrs=[@view.attr_class("message-main")]),
        @view.div(names, attrs=[@view.attr_class("participants")]),
      ], attrs=[@view.attr_class("message-row")]),
    )
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Messages")]),
      @view.a(@views.safe_url("/my/messages/new"), [
        @view.text("New message"),
      ], attrs=[@view.attr_class("button button-primary")]),
    ], attrs=[@view.attr_class("page-header page-header-actions")]),
  ]
  if rows.is_empty() {
    body.push(@view.p([@view.text("No private messages yet.")], attrs=[
      @view.attr_class("empty-state"),
    ]))
  }
  for row in rows {
    body.push(row)
  }
  @views.page(frame, "Messages", body)
}

///|
pub fn messages_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let repo = state.repo()
    let memberships = repo.all(
      @model.topic_user_model(),
      conditions=[@record.where_eq("user_id", @record.Int64(user.id))],
    )
    let ids : Array[@record.SqlValue] = []
    for membership in memberships {
      ids.push(@record.Int64(membership.topic_id))
    }
    let topics : Array[@model.Topic] = []
    if !ids.is_empty() {
      for topic in repo.all(
        @model.topic_model(),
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
    let entries : Array[(@model.Topic, Array[@model.User], Bool)] = []
    for topic in topics {
      let participants = message_participants(state, topic)
      let mut read = 0L
      for membership in memberships {
        if membership.topic_id == topic.id {
          read = membership.last_read_post_number
        }
      }
      entries.push((topic, participants, read < topic.highest_post_number))
    }
    let frame = frame_for(state, ctx, Some(user))
    ctx.html_ok(messages_page(frame, entries))
  }
}

///|
pub fn new_message_page(
  frame : @views.Frame,
  errors : Map[String, Array[String]],
  recipients : String,
  title : String,
  raw : String,
) -> @view.VNode {
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("New message")]),
      @view.a(@views.safe_url("/my/messages"), [
        @view.text("Back to messages"),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.form_with_csrf(@views.safe_url("/my/messages"), frame.csrf_token, [
      @view.text_field(
        "recipients",
        label=Some("Recipients (usernames, space separated)"),
        value=recipients,
        errors~,
      ),
      @view.text_field("title", label=Some("Title"), value=title, errors~),
      @view.textarea_field(
        "raw",
        label=Some("Message"),
        value=raw,
        errors~,
        attrs=[
          @view.attr_class("composer-input tall"),
          @view.attr("data-draft-key", "new_message"),
        ],
      ),
      @view.button([@view.text("Send message")], attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary"),
      ]),
    ], attrs=[@view.attr_class("stacked composer-page")]),
  ]
  @views.page(frame, "New message", body)
}

///|
pub fn new_message_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let frame = frame_for(state, ctx, Some(user))
    ctx.html_ok(new_message_page(frame, Map([]), "", "", ""))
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
    let recipients : Array[@model.User] = []
    for name in parse_recipients(recipients_raw) {
      if name == user.username {
        continue
      }
      match user_by_username(state, name) {
        Some(recipient) => recipients.push(recipient)
        None => errors.push(("recipients", "no user named @" + name))
      }
    }
    if recipients.is_empty() {
      errors.push(("recipients", "add at least one recipient"))
    }
    if title.length() < 3 {
      errors.push(("title", "must be at least 3 characters"))
    }
    if raw.is_empty() {
      errors.push(("raw", "cannot be empty"))
    }
    if !errors.is_empty() {
      let frame = frame_for(state, ctx, Some(user))
      return ctx.html(
        @http.Status::unprocessable_entity(),
        new_message_page(frame, @views.errors_map(errors), recipients_raw, title, raw),
      )
    }
    let now = state.now_micros()
    let message_category = match category_by_slug(state, "messages") {
      Some(value) => value
      None => {
        let row : @model.Category = {
          id: 0L,
          name: "Messages",
          slug: "messages",
          color: "6B7280",
          description: "Private message container (hidden).",
          position: 99L,
          topic_count: 0L,
          post_count: 0L,
          created_at: now,
        }
        let inserted = repo.insert(@model.category_model(), row) catch {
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
        }
      }
    }
    let slug = {
      let value = @core.slugify(title)
      if value.is_empty() { "message" } else { value }
    }
    let cooked = @markdown.render_to_string(raw)
    let words = @markdown.word_count(raw).to_int64()
    let excerpt = @core.truncate(@markdown.plain_text(raw), 180)
    let topic : @model.Topic = {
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
    }
    let inserted_topic = repo.insert(@model.topic_model(), topic) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    let topic_id = match inserted_topic {
      Some(value) => value
      None => raise @controller.Conflict("could not create the message")
    }
    let post : @model.Post = {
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
    }
    let inserted_post = repo.insert(@model.post_model(), post) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    let post_id = match inserted_post {
      Some(value) => value
      None => 0L
    }
    let add_participant = async fn(participant : @model.User, read : Int64) {
      ignore(
        repo.insert(
          @model.topic_user_model(),
          {
            id: 0L,
            topic_id,
            user_id: participant.id,
            last_read_post_number: read,
            notification_level: 3L,
            bookmarked: false,
            created_at: now,
            updated_at: now,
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
    ctx.flash().notice("Message sent.")
    ctx.redirect_to("/t/" + slug + "/" + topic_id.to_string())
  }
}
