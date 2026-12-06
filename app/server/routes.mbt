//! The HTTP surface of the forum.

///|
fn health_handler() -> async (@http.Request) -> @http.Response {
  fn(_request) {
    @http.Response::json(
      @http.Status::ok(),
      Json::object(Map([("status", Json::string("ok"))])),
    )
  }
}

///|
/// Wraps a controller action for a route.
fn handle(
  state : AppState,
  action : @controller.Action[AppState],
) -> async (@http.Request) -> @http.Response {
  @controller.controller_handler(state, action)
}

///|
pub fn router(state : AppState) -> @router.Router raise Error {
  let router = @router.Router::new()
  router.use_middleware(@http.Recovery::new(state.logger(), expose_details=true))
  router.use_middleware(@http.RequestIdMiddleware::new(state.rng()))
  router.use_middleware(@http.RequestLogger::new(state.logger(), state.clock()))
  router.use_middleware(@http.compression())
  router.use_middleware(@http.MethodOverride::new())
  router.use_middleware(@security.SecurityHeaders::new(state.rng()))
  router.use_middleware(@security.SessionMiddleware::new(state.sessions()))
  router.use_middleware(
    @security.CsrfMiddleware::new(state.csrf(), exempt_prefixes=["/api"]),
  )
  router.get("/", handle(state, listing_action("latest", None)), name="root")
  router.get(
    "/latest",
    handle(state, listing_action("latest", None)),
    name="latest",
  )
  router.get("/top", handle(state, listing_action("top", None)), name="top")
  router.get(
    "/c/:slug",
    async fn(request) {
      match request.path_param("slug") {
        Some(slug) => handle(state, listing_action("latest", Some(slug)))(request)
        None => @http.Response::html(@http.Status::not_found(), "category not found")
      }
    },
    name="category",
  )
  router.get("/health", health_handler(), name="health")
  let api : (@router.Router) -> Unit raise Error = api => {
    api.get(
      "/categories",
      handle(state, api_categories_action()),
      name="api_categories",
    )
    api.get("/topics", handle(state, api_topics_action()), name="api_topics")
    api.get(
      "/topics/:id<int>",
      handle(state, api_topic_action()),
      name="api_topic",
    )
    api.get("/users/:username", handle(state, api_user_action()), name="api_user")
  }
  router.scope("/api/v1", api)
  router.get(
    "/assets/*path",
    fn(request) { state.assets().serve(request) },
    name="assets",
  )
  // Authentication.
  router.get("/signup", handle(state, signup_form_action()), name="signup")
  router.post(
    "/users",
    handle(state, signup_action()),
    name="create_user",
    middlewares=[@security.RateLimiter::new(state.clock(), 5, window_seconds=300L)],
  )
  router.get("/login", handle(state, login_form_action()), name="login")
  router.post(
    "/login",
    handle(state, login_action()),
    name="login_create",
    middlewares=[@security.RateLimiter::new(state.clock(), 10, window_seconds=60L)],
  )
  router.delete("/logout", handle(state, logout_action()), name="logout")
  // Topics.
  router.get("/t/new", handle(state, new_topic_action()), name="new_topic")
  router.post("/t", handle(state, create_topic_action()), name="create_topic")
  router.get(
    "/t/:slug/:id<int>",
    handle(state, show_action()),
    name="topic",
  )
  router.post(
    "/t/:slug/:id<int>/posts",
    handle(state, reply_action()),
    name="topic_reply",
    middlewares=[@security.RateLimiter::new(state.clock(), 20, window_seconds=60L)],
  )
  router.post(
    "/t/:slug/:id<int>/posts/:post_id<int>/like",
    handle(state, like_action()),
    name="topic_post_like",
  )
  router.post(
    "/t/:slug/:id<int>/bookmark",
    handle(state, bookmark_action()),
    name="topic_bookmark",
  )
  router.post(
    "/t/:slug/:id<int>/watch",
    handle(state, watch_action()),
    name="topic_watch",
  )
  router.post(
    "/t/:slug/:id<int>/moderate",
    handle(state, moderate_action()),
    name="topic_moderate",
  )
  // Posts.
  router.get(
    "/posts/:post_id<int>/edit",
    handle(state, edit_post_action()),
    name="edit_post",
  )
  router.patch(
    "/posts/:post_id<int>",
    handle(state, update_post_action()),
    name="update_post",
  )
  router.delete(
    "/posts/:post_id<int>",
    handle(state, delete_post_action()),
    name="delete_post",
  )
  router.post(
    "/posts/:post_id<int>/flag",
    handle(state, flag_action()),
    name="flag_post",
    middlewares=[@security.RateLimiter::new(state.clock(), 10, window_seconds=300L)],
  )
  // People.
  router.get("/u/:username", handle(state, profile_action()), name="profile")
  router.get("/preferences", handle(state, preferences_action()), name="preferences")
  router.patch(
    "/preferences",
    handle(state, update_preferences_action()),
    name="update_preferences",
  )
  // Inbox and discovery.
  router.get(
    "/notifications",
    handle(state, inbox_action()),
    name="notifications",
  )
  router.post(
    "/notifications/read_all",
    handle(state, mark_all_read_action()),
    name="notifications_read_all",
  )
  router.post(
    "/notifications/:id<int>/read",
    handle(state, mark_notification_read_action()),
    name="notification_read",
  )
  router.get("/search", handle(state, search_action()), name="search")
  router.get("/tags", handle(state, tags_action()), name="tags")
  router.get("/tag/:name", handle(state, tag_action()), name="tag")
  // Staff.
  router.get("/admin", handle(state, dashboard_action()), name="admin")
  router.get(
    "/admin/categories",
    handle(state, admin_categories_action()),
    name="admin_categories",
  )
  router.post(
    "/admin/categories",
    handle(state, create_category_action()),
    name="admin_create_category",
  )
  router.get(
    "/admin/categories/:id<int>/edit",
    handle(state, edit_category_action()),
    name="admin_edit_category",
  )
  router.patch(
    "/admin/categories/:id<int>",
    handle(state, update_category_action()),
    name="admin_update_category",
  )
  router.delete(
    "/admin/categories/:id<int>",
    handle(state, delete_category_action()),
    name="admin_delete_category",
  )
  router.get("/admin/flags", handle(state, flags_action()), name="admin_flags")
  router.post(
    "/admin/flags/:id<int>",
    handle(state, review_flag_action()),
    name="admin_review_flag",
  )
  router.get(
    "/admin/users",
    handle(state, admin_users_action()),
    name="admin_users",
  )
  router.post(
    "/admin/users/:id<int>/role",
    handle(state, update_user_role_action()),
    name="admin_user_role",
  )
  router
}
