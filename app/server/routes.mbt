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
fn favicon_handler() -> async (@http.Request) -> @http.Response {
  fn(_request) {
    let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 32 32\"><rect width=\"32\" height=\"32\" rx=\"8\" fill=\"#18181b\"/><circle cx=\"16\" cy=\"16\" r=\"8\" fill=\"none\" stroke=\"#ffffff\" stroke-width=\"2.2\"/><circle cx=\"16\" cy=\"16\" r=\"3.5\" fill=\"#ffffff\"/></svg>"
    let response = @http.Response::new(@http.Status::ok())
    ignore(response.set_body(@http.Body::from_text(svg)))
    ignore(response.set_header("content-type", "image/svg+xml; charset=utf-8"))
    ignore(response.set_header("cache-control", "public, max-age=86400"))
    response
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
  router.use_middleware(LoginRequiredMiddleware::new(state))
  router.get("/", handle(state, listing_action("latest", None)), name="root")
  router.get(
    "/latest",
    handle(state, listing_action("latest", None)),
    name="latest",
  )
  router.get("/top", handle(state, listing_action("top", None)), name="top")
  router.get("/unread", handle(state, my_list_action("unread")), name="unread")
  router.get("/new", handle(state, my_list_action("new")), name="new")
  router.get(
    "/my/bookmarks",
    handle(state, my_list_action("bookmarked")),
    name="my_bookmarks",
  )
  router.get("/my/likes", handle(state, my_list_action("likes")), name="my_likes")
  router.get("/locale/:lang", handle(state, locale_action()), name="set_locale")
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
  router.post(
    "/c/:slug/watch",
    handle(state, watch_category_action()),
    name="category_watch",
  )
  router.get("/health", health_handler(), name="health")
  router.get("/latest.rss", handle(state, rss_action()), name="latest_rss")
  router.get("/top.rss", handle(state, rss_action()), name="top_rss")
  router.get("/sitemap.xml", handle(state, sitemap_action()), name="sitemap")
  router.get("/robots.txt", handle(state, robots_action()), name="robots")
  router.get("/favicon.ico", favicon_handler(), name="favicon")
  let api_write_rl = @security.RateLimiter::new(state.clock(), 60, window_seconds=60L)
  let api : (@router.Router) -> Unit raise Error = api => {
    api.get(
      "/categories",
      handle(state, api_categories_action()),
      name="api_categories",
    )
    api.post(
      "/categories",
      handle(state, api_create_category_action()),
      name="api_create_category",
      middlewares=[api_write_rl],
    )
    api.get("/topics", handle(state, api_topics_action()), name="api_topics")
    api.post(
      "/topics",
      handle(state, api_create_topic_action()),
      name="api_create_topic",
      middlewares=[api_write_rl],
    )
    api.get(
      "/topics/:id<int>",
      handle(state, api_topic_action()),
      name="api_topic",
    )
    api.patch(
      "/topics/:id<int>",
      handle(state, api_update_topic_action()),
      name="api_update_topic",
      middlewares=[api_write_rl],
    )
    api.delete(
      "/topics/:id<int>",
      handle(state, api_delete_topic_action()),
      name="api_delete_topic",
      middlewares=[api_write_rl],
    )
    api.post(
      "/topics/:id<int>/posts",
      handle(state, api_create_post_action()),
      name="api_create_post",
      middlewares=[api_write_rl],
    )
    api.patch(
      "/posts/:id<int>",
      handle(state, api_update_post_action()),
      name="api_update_post",
      middlewares=[api_write_rl],
    )
    api.delete(
      "/posts/:id<int>",
      handle(state, api_delete_post_action()),
      name="api_delete_post",
      middlewares=[api_write_rl],
    )
    api.post(
      "/posts/:id<int>/like",
      handle(state, api_like_post_action()),
      name="api_like_post",
      middlewares=[api_write_rl],
    )
    api.post(
      "/posts/:id<int>/react",
      handle(state, api_react_post_action()),
      name="api_react_post",
      middlewares=[api_write_rl],
    )
    api.get("/users", handle(state, api_users_action()), name="api_users")
    api.get("/users/:username", handle(state, api_user_action()), name="api_user")
    api.patch(
      "/users/:id<int>",
      handle(state, api_update_user_action()),
      name="api_update_user",
      middlewares=[api_write_rl],
    )
    api.get("/me", handle(state, api_me_action()), name="api_me")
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
  router.get(
    "/forgot-password",
    handle(state, forgot_password_form_action()),
    name="forgot_password",
  )
  router.post(
    "/forgot-password",
    handle(state, forgot_password_action()),
    name="send_password_reset",
  )
  router.get(
    "/reset-password/:token",
    handle(state, reset_password_form_action()),
    name="reset_password",
  )
  router.post(
    "/reset-password/:token",
    handle(state, reset_password_action()),
    name="update_password",
  )
  router.get("/invites/:code", handle(state, invite_accept_action()), name="invite")
  router.get("/login", handle(state, login_form_action()), name="login")
  router.post(
    "/login",
    handle(state, login_action()),
    name="login_create",
    middlewares=[@security.RateLimiter::new(state.clock(), 10, window_seconds=60L)],
  )
  router.get("/login/2fa", handle(state, login_2fa_form_action()), name="login_2fa")
  router.post(
    "/login/2fa",
    handle(state, login_2fa_action()),
    name="login_2fa_verify",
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
    "/t/:slug/:id<int>/posts/:post_id<int>/react",
    handle(state, react_post_action()),
    name="topic_post_react",
    middlewares=[@security.RateLimiter::new(state.clock(), 60, window_seconds=60L)],
  )
  router.post(
    "/t/:slug/:id<int>/posts/:post_id<int>/accept",
    handle(state, accept_solution_action()),
    name="topic_post_accept",
  )
  router.delete(
    "/t/:slug/:id<int>/posts/:post_id<int>/accept",
    handle(state, unaccept_solution_action()),
    name="topic_post_unaccept",
  )
  router.post(
    "/polls/:poll_id<int>/vote",
    handle(state, vote_poll_action()),
    name="poll_vote",
    middlewares=[@security.RateLimiter::new(state.clock(), 60, window_seconds=60L)],
  )
  router.post(
    "/polls/:poll_id<int>/toggle",
    handle(state, toggle_poll_action()),
    name="poll_toggle",
  )
  router.get(
    "/t/:slug/:id<int>/posts/:post_number<int>/replies.json",
    handle(state, post_replies_json_action()),
    name="topic_post_replies_json",
  )
  router.get(
    "/t/:slug/:id<int>/posts/:post_number<int>/summary.json",
    handle(state, post_summary_json_action()),
    name="topic_post_summary_json",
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
  router.post(
    "/t/:slug/:id<int>/timer",
    handle(state, timer_action()),
    name="topic_timer",
  )
  router.post(
    "/t/:slug/:id<int>/flag",
    handle(state, flag_topic_action()),
    name="flag_topic",
  )
  // Posts.
  router.get(
    "/posts/:post_id<int>/edit",
    handle(state, edit_post_action()),
    name="edit_post",
  )
  router.get(
    "/posts/:post_id<int>/revisions",
    handle(state, post_revisions_action()),
    name="post_revisions",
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
  router.post(
    "/posts/:post_id<int>/move",
    handle(state, move_post_action()),
    name="move_post",
  )
  router.post(
    "/posts/:post_id<int>/wiki",
    handle(state, toggle_wiki_action()),
    name="toggle_post_wiki",
  )
  router.post(
    "/t/:slug/:id<int>/merge",
    handle(state, merge_topic_action()),
    name="merge_topic",
  )
  router.post(
    "/t/:slug/:id<int>/split",
    handle(state, split_topic_action()),
    name="split_topic",
  )
  // People.
  router.get("/u", handle(state, directory_action()), name="directory")
  router.get(
    "/u/:username/card.json",
    handle(state, user_card_action()),
    name="user_card",
  )
  router.get(
    "/u/:username/summary",
    handle(state, user_summary_action()),
    name="user_summary",
  )
  router.get("/u/:username", handle(state, profile_action()), name="profile")
  router.post(
    "/u/:username/flag",
    handle(state, flag_user_action()),
    name="flag_user",
  )
  router.post(
    "/u/:username/mute",
    handle(state, mute_action()),
    name="mute_user",
  )
  router.delete(
    "/u/:username/mute",
    handle(state, unmute_action()),
    name="unmute_user",
  )
  router.get("/g", handle(state, groups_page_action()), name="groups")
  router.get("/g/:slug", handle(state, group_page_action()), name="group")
  router.post(
    "/g/:slug/join",
    handle(state, join_group_action()),
    name="group_join",
  )
  router.delete(
    "/g/:slug/leave",
    handle(state, leave_group_action()),
    name="group_leave",
  )
  router.get("/about", handle(state, about_action()), name="about")
  router.get("/badges", handle(state, badges_action()), name="badges")
  router.post("/uploads", handle(state, upload_action()), name="upload")
  router.get(
    "/uploads/:id<int>",
    handle(state, serve_upload_action()),
    name="upload_serve",
  )
  router.get(
    "/my/messages",
    handle(state, messages_action()),
    name="messages",
  )
  router.get(
    "/my/messages/new",
    handle(state, new_message_action()),
    name="new_message",
  )
  router.post(
    "/my/messages",
    handle(state, create_message_action()),
    name="create_message",
  )
  router.get("/drafts", handle(state, drafts_action()), name="drafts")
  router.post(
    "/drafts",
    handle(state, save_draft_action()),
    name="draft_save",
  )
  router.delete(
    "/drafts/:key",
    handle(state, delete_draft_action()),
    name="draft_delete",
  )
  router.get(
    "/preferences/notifications",
    handle(state, notification_preferences_action()),
    name="notification_preferences",
  )
  router.patch(
    "/preferences/notifications",
    handle(state, update_notification_preferences_action()),
    name="update_notification_preferences",
  )
  router.post(
    "/preferences/avatar",
    handle(state, upload_avatar_action()),
    name="upload_avatar",
  )
  router.delete(
    "/preferences/avatar",
    handle(state, delete_avatar_action()),
    name="delete_avatar",
  )
  router.get(
    "/preferences/security",
    handle(state, security_preferences_action()),
    name="security_preferences",
  )
  router.post(
    "/preferences/2fa/setup",
    handle(state, setup_2fa_action()),
    name="setup_2fa",
  )
  router.post(
    "/preferences/2fa/enable",
    handle(state, enable_2fa_action()),
    name="enable_2fa",
  )
  router.post(
    "/preferences/2fa/disable",
    handle(state, disable_2fa_action()),
    name="disable_2fa",
  )
  router.post(
    "/preferences/logout-all",
    handle(state, logout_all_action()),
    name="logout_all",
  )
  router.post("/preview", handle(state, preview_action()), name="preview")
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
  router.get(
    "/search/autocomplete",
    handle(state, autocomplete_action()),
    name="search_autocomplete",
  )
  router.get(
    "/notifications.json",
    handle(state, notifications_json_action()),
    name="notifications_json",
  )
  router.get(
    "/notifications/stream",
    handle(state, notifications_stream_action()),
    name="notifications_stream",
  )
  router.get("/tags", handle(state, tags_action()), name="tags")
  router.get("/categories", handle(state, categories_page_action()), name="categories")
  router.get("/tag/:name", handle(state, tag_action()), name="tag")
  router.post("/tag/:name/watch", handle(state, watch_tag_action()), name="tag_watch")
  // Staff.
  router.get("/admin", handle(state, dashboard_action()), name="admin")
  router.get(
    "/admin/settings",
    handle(state, admin_settings_action()),
    name="admin_settings",
  )
  router.post(
    "/admin/settings",
    handle(state, update_admin_settings_action()),
    name="admin_update_settings",
  )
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
  router.get(
    "/admin/watched-words",
    handle(state, watched_words_action()),
    name="admin_watched_words",
  )
  router.post(
    "/admin/watched-words",
    handle(state, create_watched_word_action()),
    name="admin_create_watched_word",
  )
  router.post(
    "/admin/watched-words/:id<int>/delete",
    handle(state, delete_watched_word_action()),
    name="admin_delete_watched_word",
  )
  router.post(
    "/admin/flags/:id<int>",
    handle(state, review_flag_action()),
    name="admin_review_flag",
  )
  router.post(
    "/admin/flags/:id<int>/claim",
    handle(state, claim_reviewable_action()),
    name="admin_claim_reviewable",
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
  router.post(
    "/admin/users/:id<int>/approve",
    handle(state, approve_user_action()),
    name="admin_approve_user",
  )
  router.get(
    "/admin/messages",
    handle(state, admin_messages_action()),
    name="admin_messages",
  )
  router.get(
    "/admin/emails",
    handle(state, admin_emails_action()),
    name="admin_emails",
  )
  router.get(
    "/admin/emails/:id<int>",
    handle(state, admin_email_action()),
    name="admin_email",
  )
  router.post(
    "/admin/digests/:period",
    handle(state, send_digest_action()),
    name="admin_send_digest",
  )
  router.post(
    "/admin/users/:id<int>/sanction",
    handle(state, sanction_action()),
    name="admin_sanction_user",
  )
  router.get(
    "/admin/logs",
    handle(state, staff_logs_action()),
    name="admin_logs",
  )
  router.get(
    "/admin/api-keys",
    handle(state, api_keys_page_action()),
    name="admin_api_keys",
  )
  router.post(
    "/admin/api-keys",
    handle(state, create_api_key_action()),
    name="admin_create_api_key",
  )
  router.post(
    "/admin/api-keys/:id<int>/revoke",
    handle(state, revoke_api_key_action()),
    name="admin_revoke_api_key",
  )
  router.get(
    "/admin/webhooks",
    handle(state, admin_webhooks_action()),
    name="admin_webhooks",
  )
  router.post(
    "/admin/webhooks",
    handle(state, create_webhook_action()),
    name="admin_create_webhook",
  )
  router.post(
    "/admin/webhooks/:id<int>",
    handle(state, update_webhook_action()),
    name="admin_update_webhook",
  )
  router.post(
    "/admin/webhooks/:id<int>/delete",
    handle(state, delete_webhook_action()),
    name="admin_delete_webhook",
  )
  router.post(
    "/admin/webhooks/:id<int>/ping",
    handle(state, ping_webhook_action()),
    name="admin_ping_webhook",
  )
  router.post(
    "/admin/webhooks/deliveries/:id<int>/retry",
    handle(state, retry_webhook_delivery_action()),
    name="admin_retry_webhook_delivery",
  )
  router.get(
    "/admin/invites",
    handle(state, invites_page_action()),
    name="admin_invites",
  )
  router.post(
    "/admin/invites",
    handle(state, create_invite_action()),
    name="admin_create_invite",
  )
  router.get(
    "/admin/groups",
    handle(state, admin_groups_action()),
    name="admin_groups",
  )
  router.post(
    "/admin/groups",
    handle(state, create_group_action()),
    name="admin_create_group",
  )
  router.get(
    "/admin/groups/:id<int>",
    handle(state, admin_group_page_action()),
    name="admin_group",
  )
  router.patch(
    "/admin/groups/:id<int>",
    handle(state, update_group_action()),
    name="admin_update_group",
  )
  router.delete(
    "/admin/groups/:id<int>",
    handle(state, delete_group_action()),
    name="admin_delete_group",
  )
  router.post(
    "/admin/groups/:id<int>/members",
    handle(state, add_group_member_action()),
    name="admin_group_add_member",
  )
  router.delete(
    "/admin/groups/:id<int>/members/:user_id<int>",
    handle(state, remove_group_member_action()),
    name="admin_group_remove_member",
  )
  router.get(
    "/admin/badges",
    handle(state, admin_badges_action()),
    name="admin_badges",
  )
  router.post(
    "/admin/badges",
    handle(state, create_badge_action()),
    name="admin_create_badge",
  )
  router.post(
    "/admin/badges/grant",
    handle(state, grant_badge_action()),
    name="admin_grant_badge",
  )
  router.delete(
    "/admin/badges/:id<int>/users/:user_id<int>",
    handle(state, revoke_badge_action()),
    name="admin_revoke_badge",
  )
  router
}
