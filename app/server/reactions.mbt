//! Multi-emoji post reactions (heart, thumbs_up, tada, smile, thinking, rocket).

///|
pub fn allowed_reactions() -> Array[(String, String)] {
  [
    ("heart", "❤️"),
    ("thumbs_up", "👍"),
    ("tada", "🎉"),
    ("smile", "😄"),
    ("thinking", "🤔"),
    ("rocket", "🚀"),
  ]
}

///|
pub fn reaction_emoji(key : String) -> String? {
  for entry in allowed_reactions() {
    let (name, emoji) = entry
    if name == key {
      return Some(emoji)
    }
  }
  None
}

///|
pub async fn load_post_reactions(
  state : AppState,
  viewer : @gen.User?,
  posts : Array[@gen.Post],
) -> Map[Int64, Array[@views.ReactionSummary]] raise @record.DbError {
  let result : Map[Int64, Array[@views.ReactionSummary]] = Map([])
  if posts.is_empty() {
    return result
  }
  let post_ids : Array[@record.SqlValue] = []
  for post in posts {
    post_ids.push(@record.Int64(post.id))
    result[post.id] = []
  }
  let rows = state.repo().all(
    @gen.post_reaction_model(),
    conditions=[@record.where_in("post_id", post_ids)],
    order=Some("id"),
  )
  if rows.is_empty() {
    return result
  }
  let user_ids : Array[@record.SqlValue] = []
  let seen_users : Map[Int64, Bool] = Map([])
  for row in rows {
    if !seen_users.contains(row.user_id) {
      seen_users[row.user_id] = true
      user_ids.push(@record.Int64(row.user_id))
    }
  }
  let usernames : Map[Int64, String] = Map([])
  if !user_ids.is_empty() {
    for user in state.repo().all(
      @gen.user_model(),
      conditions=[@record.where_in("id", user_ids)],
    ) {
      usernames[user.id] = user.username
    }
  }
  let viewer_id = match viewer {
    Some(user) => user.id
    None => 0L
  }
  for post in posts {
    let summaries : Array[@views.ReactionSummary] = []
    for entry in allowed_reactions() {
      let (key, emoji) = entry
      let users : Array[String] = []
      let mut count = 0L
      let mut reacted_by_me = false
      for row in rows {
        if row.post_id == post.id && row.reaction == key {
          count = count + 1L
          if row.user_id == viewer_id {
            reacted_by_me = true
          }
          let uname = usernames.get(row.user_id).unwrap_or("member")
          if !users.contains(uname) {
            users.push(uname)
          }
        }
      }
      if count > 0L {
        summaries.push({ key, emoji, count, reacted_by_me, users })
      }
    }
    result[post.id] = summaries
  }
  result
}

///|
pub fn reaction_summaries_json(
  summaries : Array[@views.ReactionSummary],
) -> Json {
  let items : Array[Json] = []
  for item in summaries {
    let users : Array[Json] = []
    for username in item.users {
      users.push(Json::string(username))
    }
    items.push(
      Json::object(
        Map([
          ("key", Json::string(item.key)),
          ("emoji", Json::string(item.emoji)),
          ("count", Json::number(item.count.to_double())),
          ("reacted_by_me", Json::boolean(item.reacted_by_me)),
          ("users", Json::array(users)),
        ]),
      ),
    )
  }
  Json::array(items)
}

///|
pub async fn toggle_post_reaction(
  state : AppState,
  user : @gen.User,
  topic : @gen.Topic,
  post : @gen.Post,
  reaction_key : String,
) -> (String, Array[@views.ReactionSummary]) raise @controller.ControllerError {
  if reaction_emoji(reaction_key) is None {
    raise @controller.InvalidParam(field="reaction", message="unsupported reaction")
  }
  let repo = state.repo()
  let existing = repo.all(
    @gen.post_reaction_model(),
    conditions=[
      @record.where_eq("post_id", @record.Int64(post.id)),
      @record.where_eq("user_id", @record.Int64(user.id)),
    ],
  ) catch {
    err => raise @controller.Conflict(@record.DbError::message(err))
  }
  let mut same_found = false
  for row in existing {
    if row.reaction == reaction_key {
      same_found = true
    }
  }
  ignore(
    repo.execute(
      "DELETE FROM post_reactions WHERE post_id = ? AND user_id = ?",
      [@record.Int64(post.id), @record.Int64(user.id)],
    ) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    },
  )
  let action = if same_found {
    "removed"
  } else {
    let row : @gen.PostReaction = {
      id: 0L,
      post_id: post.id,
      user_id: user.id,
      reaction: reaction_key,
      created_at: state.now_micros(),
    }
    ignore(
      repo.insert(@gen.post_reaction_model(), row) catch {
        err => raise @controller.Conflict(@record.DbError::message(err))
      },
    )
    if post.user_id != user.id {
      notify(state, post.user_id, "reacted", topic.id, post.id, user.id) catch {
        _ => ()
      }
    }
    if existing.is_empty() { "added" } else { "switched" }
  }
  let map = load_post_reactions(state, Some(user), [post]) catch {
    _ => Map([])
  }
  (action, map.get(post.id).unwrap_or([]))
}

///|
pub fn react_post_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let topic = require_topic(state, ctx)
    ensure_can_view_topic(state, Some(user), topic)
    let post = require_post(state, ctx)
    if post.topic_id != topic.id ||
      (post.post_type == 4L && !user.admin && !user.moderator) {
      raise @controller.NotFound(resource="post")
    }
    let pairs = ctx.form_pairs()
    let reaction_key = form_text(pairs, "reaction").trim().to_lower().to_owned()
    if reaction_emoji(reaction_key) is None {
      raise @controller.InvalidParam(
        field="reaction",
        message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorReactionInvalid),
      )
    }
    let (action, summaries) = toggle_post_reaction(
      state,
      user,
      topic,
      post,
      reaction_key,
    )
    let accept = ctx.request().header("accept").unwrap_or("")
    if accept.contains("application/json") {
      return ctx.json_response(
        @http.Status::ok(),
        Json::object(
          Map([
            ("ok", Json::boolean(true)),
            ("action", Json::string(action)),
            ("reaction", Json::string(reaction_key)),
            ("reactions", reaction_summaries_json(summaries)),
          ]),
        ),
      )
    }
    ctx.flash().notice(
      if action == "removed" {
        t_req_key(ctx.request(), @gen.I18nKey::ServerFlashReactionRemoved)
      } else {
        t_req_key(ctx.request(), @gen.I18nKey::ServerFlashReactionAdded)
      },
    )
    ctx.redirect_to(topic_path(topic) + "#" + @views.post_anchor(post.post_number))
  }
}
