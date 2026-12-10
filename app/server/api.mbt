//! Read only JSON API. CSRF is exempt for `/api` and every endpoint reuses the
//! same models as the HTML pages, so the two surfaces cannot drift.

///|
fn category_json(category : @gen.Category) -> Json {
  Json::object(Map([
    ("id", Json::number(category.id.to_double())),
    ("name", Json::string(category.name)),
    ("slug", Json::string(category.slug)),
    ("color", Json::string(category.color)),
    ("description", Json::string(category.description)),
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
    ("closed", Json::boolean(topic.closed)),
    ("archived", Json::boolean(topic.archived)),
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
    ("bio", Json::string(user.bio)),
    ("location", Json::string(user.location)),
    ("website", Json::string(user.website)),
    ("admin", Json::boolean(user.admin)),
    ("moderator", Json::boolean(user.moderator)),
    ("topic_count", Json::number(user.topic_count.to_double())),
    ("post_count", Json::number(user.post_count.to_double())),
    ("likes_given", Json::number(user.likes_given.to_double())),
    ("likes_received", Json::number(user.likes_received.to_double())),
    ("created_at", Json::string(@core.format_utc_timestamp(user.created_at))),
    ("last_seen_at", Json::string(@core.format_utc_timestamp(user.last_seen_at))),
  ]))
}

///|
async fn ensure_api_read_allowed(
  state : AppState,
  req : @http.Request,
) -> Unit raise @controller.ControllerError {
  let settings = load_site_settings(state)
  if settings.login_required {
    let key = authenticate_api_key(state, req) catch { _ => None }
    if key is None {
      let user = current_user(state, req) catch { _ => None }
      if user is None {
        raise @controller.Unauthorized("sign in or provide a bearer token")
      }
    }
  }
}

///|
pub fn api_categories_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    ensure_api_read_allowed(state, ctx.request())
    let categories = all_categories(state)
    let items : Array[Json] = []
    for category in categories {
      items.push(category_json(category))
    }
    ctx.json_response(
      @http.Status::ok(),
      Json::object(Map([
        ("categories", Json::array(items)),
      ])),
    )
  }
}

///|
pub fn api_topics_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    ensure_api_read_allowed(state, ctx.request())
    let page = page_param(ctx)
    let page_size = state.page_size()
    let sort = ctx.query_param("sort").unwrap_or("latest")
    let conditions : Array[@record.Condition] = [
      @record.where_eq("deleted", @record.Bool(false)),
      @record.where_ne("archetype", @record.Text("private_message")),
    ]
    match ctx.query_param("category") {
      Some(slug) =>
        match category_by_slug(state, slug) {
          Some(category) => conditions.push(
            @record.where_eq("category_id", @record.Int64(category.id)),
          )
          None => raise @controller.NotFound(resource="category")
        }
      None => ()
    }
    let order_expr = if sort == "top" {
      "pinned DESC, like_count DESC, last_posted_at DESC"
    } else {
      "pinned DESC, last_posted_at DESC"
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
pub fn api_topic_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    ensure_api_read_allowed(state, ctx.request())
    let topic = require_topic(state, ctx)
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
    let posts = state.repo().all(
      @gen.post_model(),
      conditions=[
        @record.where_eq("topic_id", @record.Int64(topic.id)),
        @record.where_eq("deleted", @record.Bool(false)),
      ],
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
    let mut topic_value = topic_json(topic)
    topic_value = Json::object(Map([
      ("topic", topic_value),
      ("category", match category {
        Some(value) => value
        None => Json::null()
      }),
      ("author", Json::string(author_name)),
      ("tags", Json::array(tag_names)),
      ("posts", Json::array(post_items)),
    ]))
    ctx.json_response(@http.Status::ok(), topic_value)
  }
}

///|
pub fn api_user_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    ensure_api_read_allowed(state, ctx.request())
    let username = ctx.param_required("username")
    let user = user_by_username(state, username)
    match user {
      Some(value) =>
        ctx.json_response(
          @http.Status::ok(),
          Json::object(Map([("user", user_json(value))])),
        )
      None => raise @controller.NotFound(resource="user")
    }
  }
}
