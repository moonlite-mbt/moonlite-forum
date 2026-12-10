//! Full read/write REST JSON API (`/api/v1/*`) with RFC 9457 Problem Details,
//! bearer scope checks (`read`/`write`), category ACL isolation and webhooks.

///|
fn category_json(category : @gen.Category) -> Json {
  Json::object(Map([
    ("id", Json::number(category.id.to_double())),
    ("name", Json::string(category.name)),
    ("slug", Json::string(category.slug)),
    ("color", Json::string(category.color)),
    ("description", Json::string(category.description)),
    ("topic_template", Json::string(category.topic_template)),
    ("position", Json::number(category.position.to_double())),
    ("topic_count", Json::number(category.topic_count.to_double())),
    ("post_count", Json::number(category.post_count.to_double())),
  ]))
}

///|
fn topic_json(topic : @gen.Topic) -> Json {
  Json::object(Map([
    ("id", Json::number(topic.id.to_double())),
    ("title", Json::string(topic.title)),
    ("slug", Json::string(topic.slug)),
    ("category_id", Json::number(topic.category_id.to_double())),
    ("posts_count", Json::number(topic.posts_count.to_double())),
    ("reply_count", Json::number(topic.reply_count.to_double())),
    ("like_count", Json::number(topic.like_count.to_double())),
    ("views", Json::number(topic.views.to_double())),
    ("pinned", Json::boolean(topic.pinned)),
    ("pinned_globally", Json::boolean(topic.pinned_globally)),
    ("closed", Json::boolean(topic.closed)),
    ("archived", Json::boolean(topic.archived)),
    ("accepted_post_id", Json::number(topic.accepted_post_id.to_double())),
    ("excerpt", Json::string(topic.excerpt)),
    ("created_at", Json::string(@core.format_utc_timestamp(topic.created_at))),
    (
      "last_posted_at",
      Json::string(@core.format_utc_timestamp(topic.last_posted_at)),
    ),
    ("url", Json::string(topic_path(topic))),
  ]))
}

///|
fn post_json(post : @gen.Post, username : String) -> Json {
  Json::object(Map([
    ("id", Json::number(post.id.to_double())),
    ("topic_id", Json::number(post.topic_id.to_double())),
    ("post_number", Json::number(post.post_number.to_double())),
    ("username", Json::string(username)),
    ("raw", Json::string(post.raw)),
    ("cooked", Json::string(post.cooked)),
    ("reply_to_post_number", Json::number(post.reply_to_post_number.to_double())),
    ("like_count", Json::number(post.like_count.to_double())),
    ("word_count", Json::number(post.word_count.to_double())),
    ("version", Json::number(post.version.to_double())),
    ("created_at", Json::string(@core.format_utc_timestamp(post.created_at))),
    ("updated_at", Json::string(@core.format_utc_timestamp(post.updated_at))),
  ]))
}

///|
fn user_json(user : @gen.User) -> Json {
  Json::object(Map([
    ("id", Json::number(user.id.to_double())),
    ("username", Json::string(user.username)),
    ("name", Json::string(user.name)),
    ("title", Json::string(user.title)),
    ("avatar_upload_id", Json::number(user.avatar_upload_id.to_double())),
    ("bio", Json::string(user.bio)),
    ("location", Json::string(user.location)),
    ("website", Json::string(user.website)),
    ("admin", Json::boolean(user.admin)),
    ("moderator", Json::boolean(user.moderator)),
    ("trust_level", Json::number(user.trust_level.to_double())),
    ("topic_count", Json::number(user.topic_count.to_double())),
    ("post_count", Json::number(user.post_count.to_double())),
    ("solutions_count", Json::number(user.solutions_count.to_double())),
    ("likes_given", Json::number(user.likes_given.to_double())),
    ("likes_received", Json::number(user.likes_received.to_double())),
    ("created_at", Json::string(@core.format_utc_timestamp(user.created_at))),
    ("last_seen_at", Json::string(@core.format_utc_timestamp(user.last_seen_at))),
  ]))
}

///|
pub fn api_problem(
  ctx : @controller.Context[AppState],
  status : @http.Status,
  code : String,
  detail : String,
  errors~ : Array[(String, String)] = [],
) -> @http.Response {
  let extras : Array[(String, Json)] = []
  let req_id = ctx.request_id()
  if !req_id.is_empty() {
    extras.push(("request_id", Json::string(req_id)))
  }
  if !errors.is_empty() {
    let err_obj : Map[String, Json] = Map([])
    for pair in errors {
      let (field, msg) = pair
      err_obj[field] = Json::string(msg)
    }
    extras.push(("errors", Json::object(err_obj)))
  }
  let body = @http.problem_body(
    status,
    code,
    detail,
    instance=Some(ctx.request().path()),
    extra=extras,
  )
  let response = @http.Response::empty(status)
  ignore(
    response.set_header("content-type", "application/problem+json; charset=utf-8"),
  )
  response.set_body(@http.Body::from_text(body))
}

///|
fn json_map_of(value : Json) -> Map[String, Json]? {
  match value {
    Json::Object(entries) => Some(entries)
    _ => None
  }
}

///|
fn api_json_str(entries : Map[String, Json], key : String) -> String? {
  match entries.get(key) {
    Some(Json::String(s)) => Some(s)
    _ => None
  }
}

///|
fn api_json_int64(entries : Map[String, Json], key : String) -> Int64? {
  match entries.get(key) {
    Some(Json::Number(d, ..)) => Some(d.to_int64())
    _ => None
  }
}

///|
fn api_json_bool(entries : Map[String, Json], key : String) -> Bool? {
  match entries.get(key) {
    Some(Json::True) => Some(true)
    Some(Json::False) => Some(false)
    _ => None
  }
}

///|
fn api_json_tags(entries : Map[String, Json], key : String) -> Array[String] {
  let out : Array[String] = []
  match entries.get(key) {
    Some(Json::Array(items)) =>
      for item in items {
        match item {
          Json::String(raw) => {
            let t = raw.trim().to_lower().to_owned()
            if !t.is_empty() && !out.contains(t) && out.length() < 5 {
              out.push(t)
            }
          }
          _ => ()
        }
      }
    Some(Json::String(csv)) =>
      for part in csv.split(",") {
        let t = part.trim().to_lower().to_owned()
        if !t.is_empty() && !out.contains(t) && out.length() < 5 {
          out.push(t)
        }
      }
    _ => ()
  }
  out
}

///|
async fn parse_api_body(
  ctx : @controller.Context[AppState],
) -> Result[Map[String, Json], @http.Response] {
  let parsed = ctx.request().json() catch {
    _ =>
      return Err(
        api_problem(
          ctx,
          @http.Status::bad_request(),
          "invalid_json",
          "request body must be valid JSON",
        ),
      )
  }
  match json_map_of(parsed) {
    Some(entries) => Ok(entries)
    None =>
      Err(
        api_problem(
          ctx,
          @http.Status::bad_request(),
          "invalid_json",
          "request body must be a JSON object",
        ),
      )
  }
}

///|
async fn resolve_api_actor(
  state : AppState,
  ctx : @controller.Context[AppState],
) -> Result[(@gen.User?, @gen.ApiKey?), @http.Response] {
  let req = ctx.request()
  match bearer_token(req) {
    Some(_) => {
      let key_opt = authenticate_api_key(state, req) catch { _ => None }
      match key_opt {
        Some(key) => {
          try {
            ignore(
              state.repo().execute(
                "UPDATE api_keys SET last_used_at = ? WHERE id = ?",
                [@record.TimestampUtc(state.now_micros()), @record.Int64(key.id)],
              ),
            )
          } catch {
            _ => ()
          }
          let owner = state.repo().find(@gen.user_model(), key.user_id) catch {
            _ => None
          }
          match owner {
            Some(user) => Ok((Some(user), Some(key)))
            None =>
              Err(
                api_problem(
                  ctx,
                  @http.Status::unauthorized(),
                  "invalid_api_key",
                  "api key owner no longer exists",
                ),
              )
          }
        }
        None =>
          Err(
            api_problem(
              ctx,
              @http.Status::unauthorized(),
              "invalid_api_key",
              "invalid or revoked bearer api key",
            ),
          )
      }
    }
    None => {
      let user = current_user(state, req) catch { _ => None }
      Ok((user, None))
    }
  }
}

///|
async fn require_api_read(
  state : AppState,
  ctx : @controller.Context[AppState],
) -> Result[@gen.User?, @http.Response] {
  let (user_opt, _) = match resolve_api_actor(state, ctx) {
    Ok(pair) => pair
    Err(res) => return Err(res)
  }
  let settings = load_site_settings(state)
  if settings.login_required && user_opt is None {
    return Err(
      api_problem(
        ctx,
        @http.Status::unauthorized(),
        "unauthorized",
        "authentication required",
      ),
    )
  }
  Ok(user_opt)
}

///|
async fn require_api_write(
  state : AppState,
  ctx : @controller.Context[AppState],
) -> Result[(@gen.User, @gen.ApiKey?), @http.Response] {
  let (user_opt, key_opt) = match resolve_api_actor(state, ctx) {
    Ok(pair) => pair
    Err(res) => return Err(res)
  }
  let user = match user_opt {
    Some(u) => u
    None =>
      return Err(
        api_problem(
          ctx,
          @http.Status::unauthorized(),
          "unauthorized",
          "sign in or provide a bearer api key",
        ),
      )
  }
  match key_opt {
    Some(key) =>
      if key.scopes != "write" {
        return Err(
          api_problem(
            ctx,
            @http.Status::forbidden(),
            "insufficient_scope",
            t_req_key(ctx.request(), @gen.I18nKey::ServerErrorWriteScopeRequired),
          ),
        )
      }
    None => ()
  }
  let now = state.now_micros()
  if user.suspended_until > now || user.silenced_until > now {
    return Err(
      api_problem(
        ctx,
        @http.Status::forbidden(),
        "account_restricted",
        "account is suspended or silenced",
      ),
    )
  }
  Ok((user, key_opt))
}

///|
async fn load_visible_api_topic(
  state : AppState,
  ctx : @controller.Context[AppState],
  actor : @gen.User?,
  id : Int64,
) -> Result[@gen.Topic, @http.Response] {
  let topic_opt = state.repo().find(@gen.topic_model(), id) catch { _ => None }
  let topic = match topic_opt {
    Some(t) => t
    None =>
      return Err(
        api_problem(ctx, @http.Status::not_found(), "not_found", "topic not found"),
      )
  }
  if topic.deleted || topic.archetype == "private_message" {
    return Err(
      api_problem(ctx, @http.Status::not_found(), "not_found", "topic not found"),
    )
  }
  let hidden = hidden_category_ids(state, actor)
  if hidden.contains(topic.category_id) {
    return Err(
      api_problem(ctx, @http.Status::not_found(), "not_found", "topic not found"),
    )
  }
  Ok(topic)
}

///|
pub fn api_categories_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let actor = match require_api_read(state, ctx) {
      Ok(u) => u
      Err(res) => return res
    }
    let hidden = hidden_category_ids(state, actor)
    let categories = all_categories(state)
    let items : Array[Json] = []
    for category in categories {
      if !hidden.contains(category.id) {
        items.push(category_json(category))
      }
    }
    ctx.json_response(
      @http.Status::ok(),
      Json::object(Map([("categories", Json::array(items))])),
    )
  }
}

///|
pub fn api_create_category_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let (user, _) = match require_api_write(state, ctx) {
      Ok(pair) => pair
      Err(res) => return res
    }
    if !user.admin {
      return api_problem(
        ctx,
        @http.Status::forbidden(),
        "forbidden",
        "administrator privileges required",
      )
    }
    let entries = match parse_api_body(ctx) {
      Ok(m) => m
      Err(res) => return res
    }
    let name = api_json_str(entries, "name").unwrap_or("").trim().to_owned()
    let raw_slug = api_json_str(entries, "slug").unwrap_or("").trim().to_owned()
    let color = api_json_str(entries, "color").unwrap_or("0088cc").trim().to_owned()
    let description = api_json_str(entries, "description").unwrap_or("").trim().to_owned()
    let topic_template = api_json_str(entries, "topic_template").unwrap_or("").trim().to_owned()
    let position = api_json_int64(entries, "position").unwrap_or(0L)
    let parent_id = api_json_int64(entries, "parent_id").unwrap_or(0L)
    let slug = @views.slug_or(if raw_slug.is_empty() { name } else { raw_slug }, "category")
    let errors : Array[(String, String)] = []
    if name.length() < 2 {
      errors.push(("name", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNameTooShort)))
    }
    if !valid_color(color) {
      errors.push(("color", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorColorInvalid)))
    }
    if parent_id != 0L && !valid_parent(state, parent_id) {
      errors.push(("parent_id", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorParentNotTopLevel)))
    }
    if !errors.is_empty() {
      return api_problem(
        ctx,
        @http.Status::unprocessable_entity(),
        "validation_failed",
        "category validation failed",
        errors~,
      )
    }
    let existing = state.repo().all(
      @gen.category_model(),
      conditions=[@record.where_eq("slug", @record.Text(slug))],
      limit=Some(1),
    ) catch {
      _ => []
    }
    if !existing.is_empty() {
      return api_problem(
        ctx,
        @http.Status::unprocessable_entity(),
        "validation_failed",
        "category slug is already taken",
        errors=[("slug", "already taken")],
      )
    }
    let now = state.now_micros()
    let row : @gen.Category = {
      id: 0L,
      name,
      slug,
      color,
      description,
      position,
      topic_count: 0L,
      post_count: 0L,
      created_at: now,
      parent_id,
      topic_template,
    }
    let created_id = state.repo().insert(@gen.category_model(), row) catch {
      err =>
        return api_problem(
          ctx,
          @http.Status::unprocessable_entity(),
          "validation_failed",
          @record.DbError::message(err),
        )
    }
    let id = match created_id {
      Some(v) => v
      None =>
        return api_problem(
          ctx,
          @http.Status::internal_server_error(),
          "internal_error",
          "could not store category",
        )
    }
    let saved = { ..row, id }
    log_staff(state, user, "api_create_category", "category", id, slug)
    ctx.json_response(
      @http.Status::created(),
      Json::object(Map([("category", category_json(saved))])),
    )
  }
}

///|
pub fn api_topics_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let actor = match require_api_read(state, ctx) {
      Ok(u) => u
      Err(res) => return res
    }
    let hidden = hidden_category_ids(state, actor)
    let page = page_param(ctx)
    let page_size = state.page_size()
    let sort = ctx.query_param("sort").unwrap_or("latest")
    let status_filter = ctx.query_param("status").unwrap_or("")
    let conditions : Array[@record.Condition] = [
      @record.where_eq("deleted", @record.Bool(false)),
      @record.where_ne("archetype", @record.Text("private_message")),
    ]
    for hid in hidden {
      conditions.push(@record.where_ne("category_id", @record.Int64(hid)))
    }
    match ctx.query_param("category") {
      Some(slug) =>
        match category_by_slug(state, slug) {
          Some(category) => {
            if hidden.contains(category.id) {
              return api_problem(
                ctx,
                @http.Status::not_found(),
                "not_found",
                "category not found",
              )
            }
            conditions.push(
              @record.where_eq("category_id", @record.Int64(category.id)),
            )
          }
          None =>
            return api_problem(
              ctx,
              @http.Status::not_found(),
              "not_found",
              "category not found",
            )
        }
      None => ()
    }
    match status_filter {
      "solved" => conditions.push(@record.where_gt("accepted_post_id", @record.Int64(0L)))
      "unsolved" => conditions.push(@record.where_eq("accepted_post_id", @record.Int64(0L)))
      "closed" => conditions.push(@record.where_eq("closed", @record.Bool(true)))
      "open" => conditions.push(@record.where_eq("closed", @record.Bool(false)))
      _ => ()
    }
    let order_expr = if sort == "top" {
      "pinned_globally DESC, pinned DESC, like_count DESC, last_posted_at DESC"
    } else {
      "pinned_globally DESC, pinned DESC, last_posted_at DESC"
    }
    let rows = state.repo().all(
      @gen.topic_model(),
      conditions~,
      order_expr=Some(order_expr),
      limit=Some(page_size + 1),
      offset=Some((page - 1) * page_size),
    )
    let has_more = rows.length() > page_size
    let topics = if has_more {
      rows[:page_size].to_owned()
    } else {
      rows
    }
    let items : Array[Json] = []
    for topic in topics {
      items.push(topic_json(topic))
    }
    ctx.json_response(
      @http.Status::ok(),
      Json::object(Map([
        ("topics", Json::array(items)),
        ("page", Json::number(page.to_double())),
        ("has_more", Json::boolean(has_more)),
      ])),
    )
  }
}

///|
pub fn api_create_topic_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let (user, _) = match require_api_write(state, ctx) {
      Ok(pair) => pair
      Err(res) => return res
    }
    let settings = load_site_settings(state)
    if !user.admin && !user.moderator &&
      user.trust_level < settings.min_trust_to_create_topic {
      return api_problem(
        ctx,
        @http.Status::forbidden(),
        "forbidden",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorTopicTrustRequired),
      )
    }
    let entries = match parse_api_body(ctx) {
      Ok(m) => m
      Err(res) => return res
    }
    let title = api_json_str(entries, "title").unwrap_or("").trim().to_owned()
    let raw_input = api_json_str(entries, "raw").unwrap_or("").trim().to_owned()
    let filtered = apply_words(state, raw_input) catch {
      err =>
        return api_problem(
          ctx,
          @http.Status::unprocessable_entity(),
          "validation_failed",
          @controller.ControllerError::message(err),
          errors=[("raw", @controller.ControllerError::message(err))],
        )
    }
    let raw = filtered.text
    let mut category_id = api_json_int64(entries, "category_id").unwrap_or(0L)
    if category_id <= 0L {
      match api_json_str(entries, "category_slug") {
        Some(slug) =>
          match category_by_slug(state, slug.trim().to_owned()) {
            Some(c) => category_id = c.id
            None => ()
          }
        None => ()
      }
    }
    let categories = all_categories(state)
    let mut found_category = None
    for c in categories {
      if c.id == category_id {
        found_category = Some(c)
      }
    }
    let errors : Array[(String, String)] = []
    if title.length() < 8 {
      errors.push(("title", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorTitleTooShort)))
    }
    if title.length() > 200 {
      errors.push(("title", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorTitleTooLong)))
    }
    if raw.length() < 15 {
      errors.push(("raw", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorBodyTooShort15)))
    }
    if found_category is None {
      errors.push(("category_id", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorChooseACategory)))
    }
    if !errors.is_empty() {
      return api_problem(
        ctx,
        @http.Status::unprocessable_entity(),
        "validation_failed",
        "topic validation failed",
        errors~,
      )
    }
    if !can_create_in(state, Some(user), category_id) {
      return api_problem(
        ctx,
        @http.Status::forbidden(),
        "forbidden",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCategoryNoNewTopics),
      )
    }
    let now = state.now_micros()
    let slug = @views.slug_or(title, "topic")
    let excerpt = @core.truncate(@markdown.plain_text(raw), 180)
    let cooked = render_post_html(raw)
    let words = @markdown.word_count(raw).to_int64()
    let (topic_id, post_id) = state.repo().transaction(
      async fn(tx) -> (Int64, Int64) raise @record.DbError {
        let id = insert_row_id(
          tx.connection(),
          state.repo().dialect(),
          "INSERT INTO topics (title, slug, category_id, user_id, posts_count, reply_count, like_count, views, highest_post_number, last_posted_at, created_at, updated_at, pinned, closed, archived, deleted, excerpt, pinned_globally) VALUES (?, ?, ?, ?, 1, 0, 0, 0, 1, ?, ?, ?, FALSE, FALSE, FALSE, FALSE, ?, FALSE)",
          [
            @record.Text(title),
            @record.Text(slug),
            @record.Int64(category_id),
            @record.Int64(user.id),
            @record.TimestampUtc(now),
            @record.TimestampUtc(now),
            @record.TimestampUtc(now),
            @record.Text(excerpt),
          ],
        )
        let first_post_id = insert_row_id(
          tx.connection(),
          state.repo().dialect(),
          "INSERT INTO posts (topic_id, user_id, post_number, raw, cooked, reply_to_post_number, like_count, reads, word_count, version, deleted, created_at, updated_at, wiki, post_type) VALUES (?, ?, 1, ?, ?, 0, 0, 0, ?, 1, FALSE, ?, ?, FALSE, 1)",
          [
            @record.Int64(id),
            @record.Int64(user.id),
            @record.Text(raw),
            @record.Text(cooked),
            @record.Int64(words),
            @record.TimestampUtc(now),
            @record.TimestampUtc(now),
          ],
        )
        ignore(
          tx.connection().execute(
            "UPDATE categories SET topic_count = topic_count + 1, post_count = post_count + 1 WHERE id = ?",
            [@record.Int64(category_id)],
          ),
        )
        ignore(
          tx.connection().execute(
            "UPDATE users SET topic_count = topic_count + 1, post_count = post_count + 1 WHERE id = ?",
            [@record.Int64(user.id)],
          ),
        )
        (id, first_post_id)
      },
    )
    let tags = api_json_tags(entries, "tags")
    let topic_row = match (state.repo().find(@gen.topic_model(), topic_id) catch { _ => None }) {
      Some(t) => t
      None =>
        {
          id: topic_id,
          title,
          slug,
          category_id,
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
          archetype: "regular",
          slow_mode_seconds: 0L,
          split_from_topic_id: 0L,
          accepted_post_id: 0L,
          pinned_globally: false,
        }
    }
    let post_row = match (state.repo().find(@gen.post_model(), post_id) catch { _ => None }) {
      Some(p) => p
      None =>
        {
          id: post_id,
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
    }
    for name in tags {
      attach_tag(state, topic_row, name) catch { _ => () }
    }
    sync_post_polls(state, post_id, raw) catch { _ => () }
    if filtered.flag {
      queue_post_review(state, topic_id, 1L, user, "watched_word", 2L) catch { _ => () }
    }
    notify_topic_mentions(state, topic_row, post_id, user, raw) catch { _ => () }
    notify_linked(state, topic_row, post_id, user, raw) catch { _ => () }
    notify_category_and_tag_watchers(state, topic_row, post_id, user, tags) catch { _ => () }
    dispatch_webhook_event(
      state,
      "topic_created",
      Json::object(
        Map([
          ("topic_id", Json::number(topic_id.to_double())),
          ("post_id", Json::number(post_id.to_double())),
          ("title", Json::string(title)),
          ("slug", Json::string(slug)),
          ("category_id", Json::number(category_id.to_double())),
          ("user_id", Json::number(user.id.to_double())),
          ("username", Json::string(user.username)),
        ]),
      ),
    )
    ctx.json_response(
      @http.Status::created(),
      Json::object(
        Map([
          ("topic", topic_json(topic_row)),
          ("post", post_json(post_row, user.username)),
        ]),
      ),
    )
  }
}

///|
pub fn api_topic_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let actor = match require_api_read(state, ctx) {
      Ok(u) => u
      Err(res) => return res
    }
    let id = ctx.param_int("id").to_int64()
    let topic = match load_visible_api_topic(state, ctx, actor, id) {
      Ok(t) => t
      Err(res) => return res
    }
    let actor_is_staff = match actor {
      Some(u) => u.admin || u.moderator
      None => false
    }
    let authors = state.repo().preload_belongs_to([topic], @model.topic_author())
    let categories = state.repo().preload_belongs_to(
      [topic],
      @model.topic_category_of(),
    )
    let tags = state.repo().preload_many_to_many([topic], @model.topic_tags())
    let tag_names : Array[Json] = []
    for tag in tags.get(topic) {
      tag_names.push(Json::string(tag.name))
    }
    let category = match categories.get_one(topic) {
      Some(value) => Some(category_json(value))
      None => None
    }
    let post_conds : Array[@record.Condition] = [
      @record.where_eq("topic_id", @record.Int64(topic.id)),
      @record.where_eq("deleted", @record.Bool(false)),
    ]
    if !actor_is_staff {
      post_conds.push(@record.where_ne("post_type", @record.Int64(4L)))
    }
    let posts = state.repo().all(
      @gen.post_model(),
      conditions=post_conds,
      order=Some("post_number"),
      limit=Some(100),
    )
    let post_authors = state.repo().preload_belongs_to(posts, @model.post_author())
    let post_items : Array[Json] = []
    for post in posts {
      let username = match post_authors.get_one(post) {
        Some(author) => author.username
        None => "deleted"
      }
      post_items.push(post_json(post, username))
    }
    let author_name = match authors.get_one(topic) {
      Some(author) => author.username
      None => "deleted"
    }
    ctx.json_response(
      @http.Status::ok(),
      Json::object(Map([
        ("topic", topic_json(topic)),
        (
          "category",
          match category {
            Some(value) => value
            None => Json::null()
          },
        ),
        ("author", Json::string(author_name)),
        ("tags", Json::array(tag_names)),
        ("posts", Json::array(post_items)),
      ])),
    )
  }
}

///|
pub fn api_update_topic_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let (user, _) = match require_api_write(state, ctx) {
      Ok(pair) => pair
      Err(res) => return res
    }
    let id = ctx.param_int("id").to_int64()
    let topic = match load_visible_api_topic(state, ctx, Some(user), id) {
      Ok(t) => t
      Err(res) => return res
    }
    let is_staff = user.admin || user.moderator || can_moderate_category(state, Some(user), topic.category_id)
    if topic.user_id != user.id && !is_staff {
      return api_problem(
        ctx,
        @http.Status::forbidden(),
        "forbidden",
        "you do not have permission to edit this topic",
      )
    }
    let entries = match parse_api_body(ctx) {
      Ok(m) => m
      Err(res) => return res
    }
    let next_title = match api_json_str(entries, "title") {
      Some(t) => t.trim().to_owned()
      None => topic.title
    }
    let next_cat_id = match api_json_int64(entries, "category_id") {
      Some(cid) => cid
      None => topic.category_id
    }
    let mod_closed = api_json_bool(entries, "closed")
    let mod_archived = api_json_bool(entries, "archived")
    let mod_pinned = api_json_bool(entries, "pinned")
    let mod_pinned_globally = api_json_bool(entries, "pinned_globally")
    if (mod_closed is Some(_) || mod_archived is Some(_) || mod_pinned is Some(_) || mod_pinned_globally is Some(_)) &&
      !is_staff {
      return api_problem(
        ctx,
        @http.Status::forbidden(),
        "forbidden",
        "staff privileges required to change topic status flags",
      )
    }
    let errors : Array[(String, String)] = []
    if next_title.length() < 8 {
      errors.push(("title", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorTitleTooShort)))
    }
    if next_title.length() > 200 {
      errors.push(("title", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorTitleTooLong)))
    }
    if next_cat_id != topic.category_id {
      let target_cat = state.repo().find(@gen.category_model(), next_cat_id) catch { _ => None }
      if target_cat is None {
        errors.push(("category_id", "category does not exist"))
      } else if !can_create_in(state, Some(user), next_cat_id) {
        return api_problem(
          ctx,
          @http.Status::forbidden(),
          "forbidden",
          t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCategoryNoNewTopics),
        )
      }
    }
    if !errors.is_empty() {
      return api_problem(
        ctx,
        @http.Status::unprocessable_entity(),
        "validation_failed",
        "topic validation failed",
        errors~,
      )
    }
    let next_closed = mod_closed.unwrap_or(topic.closed)
    let next_archived = mod_archived.unwrap_or(topic.archived)
    let mut next_pinned = mod_pinned.unwrap_or(topic.pinned)
    let mut next_pinned_globally = mod_pinned_globally.unwrap_or(topic.pinned_globally)
    if next_pinned_globally {
      next_pinned = true
    } else if mod_pinned == Some(false) {
      next_pinned_globally = false
    }
    let next_slug = if next_title != topic.title {
      @views.slug_or(next_title, "topic")
    } else {
      topic.slug
    }
    let now = state.now_micros()
    ignore(
      state.repo().execute(
        "UPDATE topics SET title = ?, slug = ?, category_id = ?, closed = ?, archived = ?, pinned = ?, pinned_globally = ?, updated_at = ? WHERE id = ?",
        [
          @record.Text(next_title),
          @record.Text(next_slug),
          @record.Int64(next_cat_id),
          @record.Bool(next_closed),
          @record.Bool(next_archived),
          @record.Bool(next_pinned),
          @record.Bool(next_pinned_globally),
          @record.TimestampUtc(now),
          @record.Int64(topic.id),
        ],
      ),
    )
    if next_cat_id != topic.category_id {
      state.forum().recount() catch { _ => () }
    }
    if is_staff {
      log_staff(state, user, "api_update_topic", "topic", topic.id, next_title)
    }
    let updated = match (state.repo().find(@gen.topic_model(), topic.id) catch { _ => None }) {
      Some(t) => t
      None =>
        {
          ..topic,
          title: next_title,
          slug: next_slug,
          category_id: next_cat_id,
          closed: next_closed,
          archived: next_archived,
          pinned: next_pinned,
          pinned_globally: next_pinned_globally,
          updated_at: now,
        }
    }
    dispatch_webhook_event(
      state,
      "topic_updated",
      Json::object(
        Map([
          ("topic_id", Json::number(updated.id.to_double())),
          ("title", Json::string(updated.title)),
          ("slug", Json::string(updated.slug)),
          ("closed", Json::boolean(updated.closed)),
          ("pinned", Json::boolean(updated.pinned)),
          ("updated_by", Json::string(user.username)),
        ]),
      ),
    )
    ctx.json_response(
      @http.Status::ok(),
      Json::object(Map([("topic", topic_json(updated))])),
    )
  }
}

///|
pub fn api_delete_topic_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let (user, _) = match require_api_write(state, ctx) {
      Ok(pair) => pair
      Err(res) => return res
    }
    let id = ctx.param_int("id").to_int64()
    let topic = match load_visible_api_topic(state, ctx, Some(user), id) {
      Ok(t) => t
      Err(res) => return res
    }
    let is_staff = user.admin || user.moderator || can_moderate_category(state, Some(user), topic.category_id)
    if topic.user_id != user.id && !is_staff {
      return api_problem(
        ctx,
        @http.Status::forbidden(),
        "forbidden",
        "you do not have permission to delete this topic",
      )
    }
    ignore(
      state.repo().execute("UPDATE topics SET deleted = TRUE WHERE id = ?", [
        @record.Int64(topic.id),
      ]),
    )
    ignore(
      state.repo().execute("UPDATE posts SET deleted = TRUE WHERE topic_id = ?", [
        @record.Int64(topic.id),
      ]),
    )
    state.forum().recount() catch { _ => () }
    if is_staff {
      log_staff(state, user, "api_delete_topic", "topic", topic.id, topic.slug)
    }
    dispatch_webhook_event(
      state,
      "topic_deleted",
      Json::object(
        Map([
          ("topic_id", Json::number(topic.id.to_double())),
          ("slug", Json::string(topic.slug)),
          ("deleted_by", Json::string(user.username)),
        ]),
      ),
    )
    ctx.json_response(
      @http.Status::ok(),
      Json::object(
        Map([
          ("deleted", Json::boolean(true)),
          ("id", Json::number(topic.id.to_double())),
        ]),
      ),
    )
  }
}

///|
pub fn api_create_post_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let (user, _) = match require_api_write(state, ctx) {
      Ok(pair) => pair
      Err(res) => return res
    }
    let topic_id = ctx.param_int("id").to_int64()
    let topic = match load_visible_api_topic(state, ctx, Some(user), topic_id) {
      Ok(t) => t
      Err(res) => return res
    }
    let is_staff = user.admin || user.moderator
    if (topic.closed || topic.archived) && !is_staff {
      return api_problem(
        ctx,
        @http.Status::forbidden(),
        "forbidden",
        "topic is closed or archived",
      )
    }
    if !can_reply_in(state, Some(user), topic.category_id) {
      return api_problem(
        ctx,
        @http.Status::forbidden(),
        "forbidden",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCategoryNoReplies),
      )
    }
    let entries = match parse_api_body(ctx) {
      Ok(m) => m
      Err(res) => return res
    }
    let raw_input = api_json_str(entries, "raw").unwrap_or("").trim().to_owned()
    let filtered = apply_words(state, raw_input) catch {
      err =>
        return api_problem(
          ctx,
          @http.Status::unprocessable_entity(),
          "validation_failed",
          @controller.ControllerError::message(err),
          errors=[("raw", @controller.ControllerError::message(err))],
        )
    }
    let raw = filtered.text
    if raw.length() < 2 {
      return api_problem(
        ctx,
        @http.Status::unprocessable_entity(),
        "validation_failed",
        "post body cannot be blank",
        errors=[("raw", "must be at least 2 characters")],
      )
    }
    let reply_to = match api_json_int64(entries, "reply_to_post_number") {
      Some(n) => if n > 0L { n } else { 0L }
      None => 0L
    }
    let is_whisper = is_staff && api_json_bool(entries, "whisper").unwrap_or(false)
    let post_type = if is_whisper { 4L } else { 1L }
    let now = state.now_micros()
    let number = topic.highest_post_number + 1L
    let cooked = render_post_html(raw)
    let words = @markdown.word_count(raw).to_int64()
    let post_id = state.repo().transaction(
      async fn(tx) -> Int64 raise @record.DbError {
        let id = insert_row_id(
          tx.connection(),
          state.repo().dialect(),
          "INSERT INTO posts (topic_id, user_id, post_number, raw, cooked, reply_to_post_number, like_count, reads, word_count, version, deleted, created_at, updated_at, wiki, post_type) VALUES (?, ?, ?, ?, ?, ?, 0, 0, ?, 1, FALSE, ?, ?, FALSE, ?)",
          [
            @record.Int64(topic.id),
            @record.Int64(user.id),
            @record.Int64(number),
            @record.Text(raw),
            @record.Text(cooked),
            @record.Int64(reply_to),
            @record.Int64(words),
            @record.TimestampUtc(now),
            @record.TimestampUtc(now),
            @record.Int64(post_type),
          ],
        )
        ignore(
          tx.connection().execute(
            "UPDATE topics SET posts_count = posts_count + 1, reply_count = reply_count + 1, highest_post_number = ?, last_posted_at = ?, updated_at = ? WHERE id = ?",
            [
              @record.Int64(number),
              @record.TimestampUtc(now),
              @record.TimestampUtc(now),
              @record.Int64(topic.id),
            ],
          ),
        )
        ignore(
          tx.connection().execute(
            "UPDATE categories SET post_count = post_count + 1 WHERE id = ?",
            [@record.Int64(topic.category_id)],
          ),
        )
        ignore(
          tx.connection().execute(
            "UPDATE users SET post_count = post_count + 1 WHERE id = ?",
            [@record.Int64(user.id)],
          ),
        )
        id
      },
    )
    sync_post_polls(state, post_id, raw) catch { _ => () }
    if !is_whisper {
      notify_reply(state, topic, post_id, user, raw, reply_to) catch { _ => () }
      notify_linked(state, topic, post_id, user, raw) catch { _ => () }
    }
    if filtered.flag {
      queue_post_review(state, topic.id, number, user, "watched_word", 2L) catch { _ => () }
    }
    ignore(grant_badge(state, user.id, "first_post") catch { _ => false })
    ignore(refresh_trust_level(state, user) catch { _ => user.trust_level })
    if !is_whisper {
      dispatch_webhook_event(
        state,
        "post_created",
        Json::object(
          Map([
            ("post_id", Json::number(post_id.to_double())),
            ("topic_id", Json::number(topic.id.to_double())),
            ("post_number", Json::number(number.to_double())),
            ("user_id", Json::number(user.id.to_double())),
            ("username", Json::string(user.username)),
          ]),
        ),
      )
    }
    let post_row = match (state.repo().find(@gen.post_model(), post_id) catch { _ => None }) {
      Some(p) => p
      None =>
        {
          id: post_id,
          topic_id: topic.id,
          user_id: user.id,
          post_number: number,
          raw,
          cooked,
          reply_to_post_number: reply_to,
          like_count: 0L,
          reads: 0L,
          word_count: words,
          version: 1L,
          deleted: false,
          created_at: now,
          updated_at: now,
          wiki: false,
          post_type,
        }
    }
    ctx.json_response(
      @http.Status::created(),
      Json::object(Map([("post", post_json(post_row, user.username))])),
    )
  }
}

///|
pub fn api_update_post_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let (user, _) = match require_api_write(state, ctx) {
      Ok(pair) => pair
      Err(res) => return res
    }
    let post_id = ctx.param_int("id").to_int64()
    let post = match (state.repo().find(@gen.post_model(), post_id) catch { _ => None }) {
      Some(p) => p
      None =>
        return api_problem(ctx, @http.Status::not_found(), "not_found", "post not found")
    }
    if post.deleted {
      return api_problem(ctx, @http.Status::not_found(), "not_found", "post not found")
    }
    let topic = match load_visible_api_topic(state, ctx, Some(user), post.topic_id) {
      Ok(t) => t
      Err(res) => return res
    }
    let settings = load_site_settings(state)
    if !can_edit_post(Some(user), post, min_wiki_trust=settings.min_trust_to_edit_wiki) ||
      topic.archived {
      return api_problem(
        ctx,
        @http.Status::forbidden(),
        "forbidden",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorEditPost),
      )
    }
    let entries = match parse_api_body(ctx) {
      Ok(m) => m
      Err(res) => return res
    }
    let raw_input = api_json_str(entries, "raw").unwrap_or("").trim().to_owned()
    let filtered = apply_words(state, raw_input) catch {
      err =>
        return api_problem(
          ctx,
          @http.Status::unprocessable_entity(),
          "validation_failed",
          @controller.ControllerError::message(err),
          errors=[("raw", @controller.ControllerError::message(err))],
        )
    }
    let raw = filtered.text
    if raw.length() < 2 {
      return api_problem(
        ctx,
        @http.Status::unprocessable_entity(),
        "validation_failed",
        "post body cannot be blank",
        errors=[("raw", "must be at least 2 characters")],
      )
    }
    let now = state.now_micros()
    let cooked = render_post_html(raw)
    let words = @markdown.word_count(raw).to_int64()
    ignore(
      state.repo().insert(
        @gen.post_revision_model(),
        {
          id: 0L,
          post_id: post.id,
          user_id: user.id,
          raw: post.raw,
          cooked: post.cooked,
          version: post.version,
          created_at: now,
        },
      ) catch {
        _ => None
      },
    )
    ignore(
      state.repo().execute(
        "UPDATE posts SET raw = ?, cooked = ?, word_count = ?, version = version + 1, updated_at = ? WHERE id = ?",
        [
          @record.Text(raw),
          @record.Text(cooked),
          @record.Int64(words),
          @record.TimestampUtc(now),
          @record.Int64(post.id),
        ],
      ),
    )
    if post.post_number == 1L {
      let excerpt = @core.truncate(@markdown.plain_text(raw), 180)
      ignore(
        state.repo().execute(
          "UPDATE topics SET excerpt = ?, updated_at = ? WHERE id = ?",
          [
            @record.Text(excerpt),
            @record.TimestampUtc(now),
            @record.Int64(topic.id),
          ],
        ),
      )
    }
    sync_post_polls(state, post.id, raw) catch { _ => () }
    if post.post_type != 4L {
      dispatch_webhook_event(
        state,
        "post_updated",
        Json::object(
          Map([
            ("post_id", Json::number(post.id.to_double())),
            ("topic_id", Json::number(topic.id.to_double())),
            ("post_number", Json::number(post.post_number.to_double())),
            ("editor_id", Json::number(user.id.to_double())),
          ]),
        ),
      )
    }
    let updated = match (state.repo().find(@gen.post_model(), post.id) catch { _ => None }) {
      Some(p) => p
      None =>
        {
          ..post,
          raw,
          cooked,
          word_count: words,
          version: post.version + 1L,
          updated_at: now,
        }
    }
    let author_name = match (state.repo().find(@gen.user_model(), updated.user_id) catch { _ => None }) {
      Some(a) => a.username
      None => user.username
    }
    ctx.json_response(
      @http.Status::ok(),
      Json::object(Map([("post", post_json(updated, author_name))])),
    )
  }
}

///|
pub fn api_delete_post_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let (user, _) = match require_api_write(state, ctx) {
      Ok(pair) => pair
      Err(res) => return res
    }
    let post_id = ctx.param_int("id").to_int64()
    let post = match (state.repo().find(@gen.post_model(), post_id) catch { _ => None }) {
      Some(p) => p
      None =>
        return api_problem(ctx, @http.Status::not_found(), "not_found", "post not found")
    }
    if post.deleted {
      return api_problem(ctx, @http.Status::not_found(), "not_found", "post not found")
    }
    let topic = match load_visible_api_topic(state, ctx, Some(user), post.topic_id) {
      Ok(t) => t
      Err(res) => return res
    }
    if !can_edit_post(Some(user), post) {
      return api_problem(
        ctx,
        @http.Status::forbidden(),
        "forbidden",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorDeletePost),
      )
    }
    if post.post_number == 1L {
      return api_problem(
        ctx,
        @http.Status::unprocessable_entity(),
        "cannot_delete_opening_post",
        "use DELETE /api/v1/topics/:id to delete the opening post",
        errors=[("post_id", "opening post cannot be deleted independently")],
      )
    }
    let repo = state.repo()
    ignore(
      repo.execute("UPDATE posts SET deleted = TRUE WHERE id = ?", [
        @record.Int64(post.id),
      ]),
    )
    ignore(
      repo.execute(
        "UPDATE topics SET posts_count = CASE WHEN posts_count > 1 THEN posts_count - 1 ELSE 1 END, reply_count = CASE WHEN reply_count > 0 THEN reply_count - 1 ELSE 0 END, updated_at = ? WHERE id = ?",
        [@record.TimestampUtc(state.now_micros()), @record.Int64(topic.id)],
      ),
    )
    ignore(
      repo.execute(
        "UPDATE users SET post_count = CASE WHEN post_count > 0 THEN post_count - 1 ELSE 0 END WHERE id = ?",
        [@record.Int64(post.user_id)],
      ),
    )
    if topic.accepted_post_id == post.id {
      ignore(
        repo.execute("UPDATE topics SET accepted_post_id = 0 WHERE id = ?", [
          @record.Int64(topic.id),
        ]),
      )
      recount_user_solutions(state, post.user_id)
    }
    if post.post_type != 4L {
      dispatch_webhook_event(
        state,
        "post_deleted",
        Json::object(
          Map([
            ("post_id", Json::number(post.id.to_double())),
            ("topic_id", Json::number(topic.id.to_double())),
            ("post_number", Json::number(post.post_number.to_double())),
          ]),
        ),
      )
    }
    ctx.json_response(
      @http.Status::ok(),
      Json::object(
        Map([
          ("deleted", Json::boolean(true)),
          ("id", Json::number(post.id.to_double())),
        ]),
      ),
    )
  }
}

///|
pub fn api_like_post_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let (user, _) = match require_api_write(state, ctx) {
      Ok(pair) => pair
      Err(res) => return res
    }
    let post_id = ctx.param_int("id").to_int64()
    let post = match (state.repo().find(@gen.post_model(), post_id) catch { _ => None }) {
      Some(p) => p
      None =>
        return api_problem(ctx, @http.Status::not_found(), "not_found", "post not found")
    }
    if post.deleted || (post.post_type == 4L && !user.admin && !user.moderator) {
      return api_problem(ctx, @http.Status::not_found(), "not_found", "post not found")
    }
    let topic = match load_visible_api_topic(state, ctx, Some(user), post.topic_id) {
      Ok(t) => t
      Err(res) => return res
    }
    if post.user_id == user.id {
      return api_problem(
        ctx,
        @http.Status::unprocessable_entity(),
        "cannot_like_own_post",
        "you cannot like your own post",
        errors=[("post_id", "cannot like own post")],
      )
    }
    let repo = state.repo()
    let now = state.now_micros()
    let existing = repo.all(
      @gen.post_action_model(),
      conditions=[
        @record.where_eq("post_id", @record.Int64(post.id)),
        @record.where_eq("user_id", @record.Int64(user.id)),
        @record.where_eq("action_type", @record.Text("like")),
      ],
      limit=Some(1),
    )
    let liked_now = match existing {
      [action, ..] => {
        ignore(repo.delete(@gen.post_action_model(), action))
        ignore(
          repo.execute(
            "UPDATE posts SET like_count = CASE WHEN like_count > 0 THEN like_count - 1 ELSE 0 END WHERE id = ?",
            [@record.Int64(post.id)],
          ),
        )
        ignore(
          repo.execute(
            "UPDATE users SET likes_given = CASE WHEN likes_given > 0 THEN likes_given - 1 ELSE 0 END WHERE id = ?",
            [@record.Int64(user.id)],
          ),
        )
        ignore(
          repo.execute(
            "UPDATE users SET likes_received = CASE WHEN likes_received > 0 THEN likes_received - 1 ELSE 0 END WHERE id = ?",
            [@record.Int64(post.user_id)],
          ),
        )
        false
      }
      [] => {
        let action : @gen.PostAction = {
          id: 0L,
          post_id: post.id,
          user_id: user.id,
          action_type: "like",
          created_at: now,
        }
        ignore(repo.insert(@gen.post_action_model(), action) catch { _ => None })
        ignore(
          repo.execute("UPDATE posts SET like_count = like_count + 1 WHERE id = ?", [
            @record.Int64(post.id),
          ]),
        )
        ignore(
          repo.execute("UPDATE users SET likes_given = likes_given + 1 WHERE id = ?", [
            @record.Int64(user.id),
          ]),
        )
        ignore(
          repo.execute(
            "UPDATE users SET likes_received = likes_received + 1 WHERE id = ?",
            [@record.Int64(post.user_id)],
          ),
        )
        notify(state, post.user_id, "liked", topic.id, post.id, user.id) catch { _ => () }
        true
      }
    }
    ignore(
      repo.execute(
        "UPDATE topics SET like_count = (SELECT COUNT(*) FROM post_actions JOIN posts ON posts.id = post_actions.post_id WHERE posts.topic_id = topics.id AND post_actions.action_type = 'like') WHERE id = ?",
        [@record.Int64(topic.id)],
      ),
    )
    let updated_likes = match (repo.find(@gen.post_model(), post.id) catch { _ => None }) {
      Some(p) => p.like_count
      None => if liked_now { post.like_count + 1L } else { post.like_count }
    }
    ctx.json_response(
      @http.Status::ok(),
      Json::object(
        Map([
          ("liked", Json::boolean(liked_now)),
          ("like_count", Json::number(updated_likes.to_double())),
        ]),
      ),
    )
  }
}

///|
pub fn api_react_post_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let (user, _) = match require_api_write(state, ctx) {
      Ok(pair) => pair
      Err(res) => return res
    }
    let post_id = ctx.param_int("id").to_int64()
    let post = match (state.repo().find(@gen.post_model(), post_id) catch { _ => None }) {
      Some(p) => p
      None =>
        return api_problem(ctx, @http.Status::not_found(), "not_found", "post not found")
    }
    if post.deleted || (post.post_type == 4L && !user.admin && !user.moderator) {
      return api_problem(ctx, @http.Status::not_found(), "not_found", "post not found")
    }
    let topic = match load_visible_api_topic(state, ctx, Some(user), post.topic_id) {
      Ok(t) => t
      Err(res) => return res
    }
    let entries = match parse_api_body(ctx) {
      Ok(m) => m
      Err(res) => return res
    }
    let reaction_key = api_json_str(entries, "reaction").unwrap_or("").trim().to_lower().to_owned()
    if reaction_emoji(reaction_key) is None {
      return api_problem(
        ctx,
        @http.Status::unprocessable_entity(),
        "validation_failed",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorReactionInvalid),
        errors=[("reaction", "unsupported reaction key")],
      )
    }
    let (action, summaries) = toggle_post_reaction(
      state,
      user,
      topic,
      post,
      reaction_key,
    )
    ctx.json_response(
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
}

///|
pub fn api_users_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let _actor = match require_api_read(state, ctx) {
      Ok(u) => u
      Err(res) => return res
    }
    let page = page_param(ctx)
    let page_size = state.page_size()
    let q = ctx.query_param("q").unwrap_or("").trim().to_lower().to_owned()
    let rows = state.repo().all(
      @gen.user_model(),
      order=Some("id"),
      limit=Some(500),
    )
    let filtered : Array[@gen.User] = []
    for u in rows {
      if q.is_empty() ||
        u.username.to_lower().contains(q) ||
        u.name.to_lower().contains(q) {
        filtered.push(u)
      }
    }
    let start = ((page - 1) * page_size).to_int()
    let items : Array[Json] = []
    let mut idx = start
    while idx < filtered.length() && items.length() < page_size {
      items.push(user_json(filtered[idx]))
      idx = idx + 1
    }
    let has_more = filtered.length() > start + items.length()
    ctx.json_response(
      @http.Status::ok(),
      Json::object(
        Map([
          ("users", Json::array(items)),
          ("page", Json::number(page.to_double())),
          ("has_more", Json::boolean(has_more)),
        ]),
      ),
    )
  }
}

///|
pub fn api_user_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let _actor = match require_api_read(state, ctx) {
      Ok(u) => u
      Err(res) => return res
    }
    let username = ctx.param_required("username")
    let user = user_by_username(state, username)
    match user {
      Some(value) =>
        ctx.json_response(
          @http.Status::ok(),
          Json::object(Map([("user", user_json(value))])),
        )
      None =>
        api_problem(
          ctx,
          @http.Status::not_found(),
          "not_found",
          "user not found",
        )
    }
  }
}

///|
pub fn api_update_user_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let (admin, _) = match require_api_write(state, ctx) {
      Ok(pair) => pair
      Err(res) => return res
    }
    if !admin.admin {
      return api_problem(
        ctx,
        @http.Status::forbidden(),
        "forbidden",
        "administrator privileges required",
      )
    }
    let target_id = ctx.param_int("id").to_int64()
    let target = match (state.repo().find(@gen.user_model(), target_id) catch { _ => None }) {
      Some(u) => u
      None =>
        return api_problem(ctx, @http.Status::not_found(), "not_found", "user not found")
    }
    let entries = match parse_api_body(ctx) {
      Ok(m) => m
      Err(res) => return res
    }
    let next_trust = api_json_int64(entries, "trust_level").unwrap_or(target.trust_level)
    let next_mod = api_json_bool(entries, "moderator").unwrap_or(target.moderator)
    let next_admin = api_json_bool(entries, "admin").unwrap_or(target.admin)
    let next_title = match api_json_str(entries, "title") {
      Some(s) => s.trim().to_owned()
      None => target.title
    }
    let errors : Array[(String, String)] = []
    if next_trust < 0L || next_trust > 4L {
      errors.push(("trust_level", "must be between 0 and 4"))
    }
    if next_title.length() > 60 {
      errors.push(("title", "must be at most 60 characters"))
    }
    if !errors.is_empty() {
      return api_problem(
        ctx,
        @http.Status::unprocessable_entity(),
        "validation_failed",
        "user update validation failed",
        errors~,
      )
    }
    let now = state.now_micros()
    let (next_suspended, next_silenced) = match api_json_bool(entries, "active") {
      Some(true) => (0L, 0L)
      Some(false) => (now + 3650L * 86400L * 1000000L, target.silenced_until)
      None => (target.suspended_until, target.silenced_until)
    }
    ignore(
      state.repo().execute(
        "UPDATE users SET trust_level = ?, moderator = ?, admin = ?, title = ?, suspended_until = ?, silenced_until = ? WHERE id = ?",
        [
          @record.Int64(next_trust),
          @record.Bool(next_mod),
          @record.Bool(next_admin),
          @record.Text(next_title),
          @record.Int64(next_suspended),
          @record.Int64(next_silenced),
          @record.Int64(target.id),
        ],
      ),
    )
    log_staff(
      state,
      admin,
      "api_update_user",
      "user",
      target.id,
      "trust=" + next_trust.to_string() + ",mod=" + next_mod.to_string() + ",admin=" + next_admin.to_string(),
    )
    let updated = match (state.repo().find(@gen.user_model(), target.id) catch { _ => None }) {
      Some(u) => u
      None =>
        {
          ..target,
          trust_level: next_trust,
          moderator: next_mod,
          admin: next_admin,
          title: next_title,
          suspended_until: next_suspended,
          silenced_until: next_silenced,
        }
    }
    ctx.json_response(
      @http.Status::ok(),
      Json::object(Map([("user", user_json(updated))])),
    )
  }
}
