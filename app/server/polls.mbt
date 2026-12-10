//! Built-in polls (`polls`, `poll_options`, `poll_votes`): synchronization,
//! loading, voting, manual toggle and timer expiration.

///|
fn option_hash_for(label : String, duplicate_index : Int) -> String {
  let clean = label.trim().to_lower().to_owned()
  let mut hash : UInt64 = 14695981039346656037UL
  for ch in clean {
    hash = hash ^ ch.to_int().to_uint64()
    hash = hash * 1099511628211UL
  }
  let suffix = if duplicate_index > 0 { "_" + duplicate_index.to_string() } else { "" }
  "opt_" + hash.to_string() + suffix
}

///|
pub async fn sync_post_polls(
  state : AppState,
  post_id : Int64,
  raw : String,
) -> Unit raise @record.DbError {
  if post_id <= 0L {
    return
  }
  let repo = state.repo()
  let parsed = parse_polls(raw)
  let existing_polls = repo.all(
    @gen.poll_model(),
    conditions=[@record.where_eq("post_id", @record.Int64(post_id))],
    order=Some("id"),
  )
  let keep_names : Array[String] = []
  for item in parsed {
    keep_names.push(item.name)
  }
  for old_poll in existing_polls {
    if !keep_names.contains(old_poll.name) {
      ignore(repo.delete(@gen.poll_model(), old_poll))
    }
  }
  let now = state.now_micros()
  for spec in parsed {
    let mut existing : @gen.Poll? = None
    for row in existing_polls {
      if row.name == spec.name {
        existing = Some(row)
        break
      }
    }
    let poll_id = match existing {
      Some(row) => {
        ignore(
          repo.execute(
            "UPDATE polls SET poll_type = ?, min_choices = ?, max_choices = ?, public_voters = ?, closes_at = ?, updated_at = ? WHERE id = ?",
            [
              @record.Text(spec.poll_type),
              @record.Int64(spec.min_choices),
              @record.Int64(spec.max_choices),
              @record.Bool(spec.public_voters),
              @record.Int64(spec.closes_at),
              @record.TimestampUtc(now),
              @record.Int64(row.id),
            ],
          ),
        )
        row.id
      }
      None => {
        let created : @gen.Poll = {
          id: 0L,
          post_id,
          name: spec.name,
          poll_type: spec.poll_type,
          min_choices: spec.min_choices,
          max_choices: spec.max_choices,
          public_voters: spec.public_voters,
          status: "open",
          closes_at: spec.closes_at,
          created_at: now,
          updated_at: now,
        }
        match repo.insert(@gen.poll_model(), created) {
          Some(id) => id
          None => raise @record.DecodeFailed(message="could not insert poll")
        }
      }
    }
    let existing_options = repo.all(
      @gen.poll_option_model(),
      conditions=[@record.where_eq("poll_id", @record.Int64(poll_id))],
      order=Some("position"),
    )
    let label_counts : Map[String, Int] = Map([])
    let desired : Array[(String, String, Int64)] = []
    let mut pos = 0L
    for opt_label in spec.options {
      let clean = opt_label.trim().to_lower().to_owned()
      let dup = label_counts.get(clean).unwrap_or(0)
      label_counts[clean] = dup + 1
      let hash = option_hash_for(opt_label, dup)
      desired.push((hash, opt_label, pos))
      pos = pos + 1L
    }
    let desired_hashes : Array[String] = []
    for entry in desired {
      let (hash, _, _) = entry
      desired_hashes.push(hash)
    }
    for old_opt in existing_options {
      if !desired_hashes.contains(old_opt.option_hash) {
        ignore(repo.delete(@gen.poll_option_model(), old_opt))
      }
    }
    for entry in desired {
      let (hash, opt_label, position) = entry
      let mut found_opt : @gen.PollOption? = None
      for old_opt in existing_options {
        if old_opt.option_hash == hash {
          found_opt = Some(old_opt)
          break
        }
      }
      match found_opt {
        Some(old_opt) =>
          ignore(
            repo.execute(
              "UPDATE poll_options SET label = ?, position = ? WHERE id = ?",
              [
                @record.Text(opt_label),
                @record.Int64(position),
                @record.Int64(old_opt.id),
              ],
            ),
          )
        None =>
          ignore(
            repo.insert(
              @gen.poll_option_model(),
              {
                id: 0L,
                poll_id,
                option_hash: hash,
                label: opt_label,
                position,
                votes_count: 0L,
              },
            ),
          )
      }
    }
    ignore(
      repo.execute(
        "UPDATE poll_options SET votes_count = (SELECT COUNT(*) FROM poll_votes WHERE poll_option_id = poll_options.id) WHERE poll_id = ?",
        [@record.Int64(poll_id)],
      ),
    )
  }
}

///|
pub async fn load_post_polls(
  state : AppState,
  viewer : @gen.User?,
  posts : Array[@gen.Post],
  can_moderate~ : Bool = false,
) -> Map[Int64, Array[@views.PollView]] raise @record.DbError {
  let result : Map[Int64, Array[@views.PollView]] = Map([])
  if posts.is_empty() {
    return result
  }
  let post_ids : Array[@record.SqlValue] = []
  let post_author_by_id : Map[Int64, Int64] = Map([])
  for post in posts {
    post_ids.push(@record.Int64(post.id))
    post_author_by_id[post.id] = post.user_id
    result[post.id] = []
  }
  let repo = state.repo()
  let polls = repo.all(
    @gen.poll_model(),
    conditions=[@record.where_in("post_id", post_ids)],
    order=Some("id"),
  )
  if polls.is_empty() {
    return result
  }
  let poll_ids : Array[@record.SqlValue] = []
  let mut any_public = false
  for poll in polls {
    poll_ids.push(@record.Int64(poll.id))
    if poll.public_voters {
      any_public = true
    }
  }
  let options = repo.all(
    @gen.poll_option_model(),
    conditions=[@record.where_in("poll_id", poll_ids)],
    order_expr=Some("position ASC, id ASC"),
  )
  let votes = repo.all(
    @gen.poll_vote_model(),
    conditions=[@record.where_in("poll_id", poll_ids)],
    order=Some("id"),
  )
  let usernames : Map[Int64, String] = Map([])
  if any_public && !votes.is_empty() {
    let voter_ids : Array[@record.SqlValue] = []
    let seen_voters : Map[Int64, Bool] = Map([])
    for vote in votes {
      if !seen_voters.contains(vote.user_id) {
        seen_voters[vote.user_id] = true
        voter_ids.push(@record.Int64(vote.user_id))
      }
    }
    if !voter_ids.is_empty() {
      for user in repo.all(
        @gen.user_model(),
        conditions=[@record.where_in("id", voter_ids)],
      ) {
        usernames[user.id] = user.username
      }
    }
  }
  let viewer_id = match viewer {
    Some(u) => u.id
    None => 0L
  }
  let viewer_is_staff = match viewer {
    Some(u) => u.admin || u.moderator || can_moderate
    None => false
  }
  for poll in polls {
    let seen_poll_voters : Map[Int64, Bool] = Map([])
    let my_option_ids : Map[Int64, Bool] = Map([])
    let voter_names : Array[String] = []
    for vote in votes {
      if vote.poll_id == poll.id {
        if !seen_poll_voters.contains(vote.user_id) {
          seen_poll_voters[vote.user_id] = true
          if poll.public_voters {
            match usernames.get(vote.user_id) {
              Some(name) => voter_names.push(name)
              None => ()
            }
          }
        }
        if viewer_id > 0L && vote.user_id == viewer_id {
          my_option_ids[vote.poll_option_id] = true
        }
      }
    }
    let total_voters = seen_poll_voters.length().to_int64()
    let option_views : Array[@views.PollOptionView] = []
    for opt in options {
      if opt.poll_id == poll.id {
        let pct = if total_voters > 0L {
          let raw_pct = opt.votes_count * 100L / total_voters
          if raw_pct > 100L { 100L } else { raw_pct }
        } else {
          0L
        }
        option_views.push({
          id: opt.id,
          label: opt.label,
          votes_count: opt.votes_count,
          percentage: pct,
          voted_by_me: my_option_ids.contains(opt.id),
        })
      }
    }
    let author_id = post_author_by_id.get(poll.post_id).unwrap_or(0L)
    let can_manage = viewer_id > 0L && (viewer_id == author_id || viewer_is_staff)
    let view : @views.PollView = {
      id: poll.id,
      name: poll.name,
      poll_type: poll.poll_type,
      min_choices: poll.min_choices,
      max_choices: poll.max_choices,
      public_voters: poll.public_voters,
      status: poll.status,
      closes_at: poll.closes_at,
      total_voters,
      user_voted: !my_option_ids.is_empty(),
      can_manage,
      options: option_views,
      voters: voter_names,
    }
    let list = result.get(poll.post_id).unwrap_or([])
    list.push(view)
    result[poll.post_id] = list
  }
  result
}

///|
fn poll_view_json(poll : @views.PollView) -> Json {
  let opts : Array[Json] = []
  for opt in poll.options {
    opts.push(
      Json::object(
        Map([
          ("id", Json::number(opt.id.to_double())),
          ("label", Json::string(opt.label)),
          ("votes_count", Json::number(opt.votes_count.to_double())),
          ("percentage", Json::number(opt.percentage.to_double())),
          ("voted_by_me", Json::boolean(opt.voted_by_me)),
        ]),
      ),
    )
  }
  let voters : Array[Json] = []
  for name in poll.voters {
    voters.push(Json::string(name))
  }
  Json::object(
    Map([
      ("id", Json::number(poll.id.to_double())),
      ("name", Json::string(poll.name)),
      ("poll_type", Json::string(poll.poll_type)),
      ("status", Json::string(poll.status)),
      ("public_voters", Json::boolean(poll.public_voters)),
      ("total_voters", Json::number(poll.total_voters.to_double())),
      ("options", Json::array(opts)),
      ("voters", Json::array(voters)),
    ]),
  )
}

///|
pub fn vote_poll_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    process_due_timers(state)
    let user = require_user(state, ctx.request())
    let poll_id = ctx.param_int("poll_id").to_int64()
    let repo = state.repo()
    let poll = match (repo.find(@gen.poll_model(), poll_id) catch { _ => None }) {
      Some(value) => value
      None =>
        raise @controller.NotFound(
          resource="poll",
        )
    }
    let post = match (repo.find(@gen.post_model(), poll.post_id) catch { _ => None }) {
      Some(value) =>
        if value.deleted {
          raise @controller.NotFound(resource="post")
        } else {
          value
        }
      None => raise @controller.NotFound(resource="post")
    }
    let topic = topic_of(state, post)
    if topic.deleted {
      raise @controller.NotFound(resource="topic")
    }
    ensure_can_view_topic(state, Some(user), topic)
    if post.post_type == 4L && !user.admin && !user.moderator {
      raise @controller.NotFound(resource="post")
    }
    if poll.status != "open" || topic.closed || topic.archived {
      raise @controller.Forbidden(
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorPollClosed),
      )
    }
    let valid_options = repo.all(
      @gen.poll_option_model(),
      conditions=[@record.where_eq("poll_id", @record.Int64(poll.id))],
    )
    let valid_ids : Map[Int64, Bool] = Map([])
    for opt in valid_options {
      valid_ids[opt.id] = true
    }
    let pairs = ctx.form_pairs()
    let raw_ids = form_values(pairs, "option_id")
    let selected : Array[Int64] = []
    for raw in raw_ids {
      match parse_int64(raw.trim().to_owned()) {
        Some(id) =>
          if valid_ids.contains(id) && !selected.contains(id) {
            selected.push(id)
          } else if !valid_ids.contains(id) {
            raise @controller.InvalidParam(
              field="option_id",
              message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorPollInvalidChoices),
            )
          }
        None =>
          raise @controller.InvalidParam(
            field="option_id",
            message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorPollInvalidChoices),
          )
      }
    }
    let count = selected.length().to_int64()
    if poll.poll_type == "regular" {
      if count != 1L {
        raise @controller.InvalidParam(
          field="option_id",
          message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorPollInvalidChoices),
        )
      }
    } else if count < poll.min_choices || count > poll.max_choices {
      raise @controller.InvalidParam(
        field="option_id",
        message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorPollInvalidChoices),
      )
    }
    let now = state.now_micros()
    ignore(
      repo.transaction(
        async fn(tx) -> Unit raise @record.DbError {
          ignore(
            tx.execute(
              "DELETE FROM poll_votes WHERE poll_id = ? AND user_id = ?",
              [@record.Int64(poll.id), @record.Int64(user.id)],
            ),
          )
          for opt_id in selected {
            ignore(
              tx.execute(
                "INSERT INTO poll_votes (poll_id, poll_option_id, user_id, created_at) VALUES (?, ?, ?, ?)",
                [
                  @record.Int64(poll.id),
                  @record.Int64(opt_id),
                  @record.Int64(user.id),
                  @record.TimestampUtc(now),
                ],
              ),
            )
          }
          ignore(
            tx.execute(
              "UPDATE poll_options SET votes_count = (SELECT COUNT(*) FROM poll_votes WHERE poll_option_id = poll_options.id) WHERE poll_id = ?",
              [@record.Int64(poll.id)],
            ),
          )
        },
      ),
    )
    let accept = ctx.request().header("accept").unwrap_or("")
    if accept.contains("application/json") {
      let map = load_post_polls(state, Some(user), [post]) catch { _ => Map([]) }
      let poll_views = map.get(post.id).unwrap_or([])
      let mut found_json = Json::null()
      for item in poll_views {
        if item.id == poll.id {
          found_json = poll_view_json(item)
          break
        }
      }
      return ctx.json_response(
        @http.Status::ok(),
        Json::object(
          Map([
            ("ok", Json::boolean(true)),
            ("poll", found_json),
          ]),
        ),
      )
    }
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashPollVoted))
    ctx.redirect_to(topic_path(topic) + "#" + @views.post_anchor(post.post_number))
  }
}

///|
pub fn toggle_poll_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let poll_id = ctx.param_int("poll_id").to_int64()
    let repo = state.repo()
    let poll = match (repo.find(@gen.poll_model(), poll_id) catch { _ => None }) {
      Some(value) => value
      None => raise @controller.NotFound(resource="poll")
    }
    let post = match (repo.find(@gen.post_model(), poll.post_id) catch { _ => None }) {
      Some(value) =>
        if value.deleted {
          raise @controller.NotFound(resource="post")
        } else {
          value
        }
      None => raise @controller.NotFound(resource="post")
    }
    let topic = topic_of(state, post)
    if topic.deleted {
      raise @controller.NotFound(resource="topic")
    }
    ensure_can_view_topic(state, Some(user), topic)
    let can_manage = user.id == post.user_id ||
      user.admin ||
      user.moderator ||
      can_moderate_category(state, Some(user), topic.category_id)
    if !can_manage {
      raise @controller.Forbidden(
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorPollPermission),
      )
    }
    let next_status = if poll.status == "open" { "closed" } else { "open" }
    let next_close = if next_status == "open" { 0L } else { poll.closes_at }
    ignore(
      repo.execute(
        "UPDATE polls SET status = ?, closes_at = ?, updated_at = ? WHERE id = ?",
        [
          @record.Text(next_status),
          @record.Int64(next_close),
          @record.TimestampUtc(state.now_micros()),
          @record.Int64(poll.id),
        ],
      ),
    )
    if user.id != post.user_id {
      log_staff(
        state,
        user,
        if next_status == "closed" { "close_poll" } else { "reopen_poll" },
        "poll",
        poll.id,
        "topic " + topic.id.to_string(),
      )
    }
    ctx.flash().notice(
      if next_status == "closed" {
        t_req_key(ctx.request(), @gen.I18nKey::ServerFlashPollClosed)
      } else {
        t_req_key(ctx.request(), @gen.I18nKey::ServerFlashPollReopened)
      },
    )
    ctx.redirect_to(topic_path(topic) + "#" + @views.post_anchor(post.post_number))
  }
}
