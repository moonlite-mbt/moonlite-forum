//! Notification inbox, search and tag pages.

///|
pub fn notification_summary(
  notification : @gen.Notification,
  locale~ : String = "en",
) -> String {
  let dict = i18n_for(locale)
  match notification.notification_type {
    "replied" => dict.t_msg(@gen.I18nKey::ServerNotificationReplied)
    "quoted" => dict.t_msg(@gen.I18nKey::ServerNotificationQuoted)
    "linked" => dict.t_msg(@gen.I18nKey::ServerNotificationLinked)
    "edited" => dict.t_msg(@gen.I18nKey::ServerNotificationEdited)
    "bookmarked" => dict.t_msg(@gen.I18nKey::ServerNotificationBookmarked)
    "mentioned" => dict.t_msg(@gen.I18nKey::ServerNotificationMentioned)
    "group_mentioned" => dict.t_msg(@gen.I18nKey::ServerNotificationGroupMentioned)
    "liked" => dict.t_msg(@gen.I18nKey::ServerNotificationLiked)
    "flagged" => dict.t_msg(@gen.I18nKey::ServerNotificationFlagged)
    "approved" => dict.t_msg(@gen.I18nKey::ServerNotificationApproved)
    "private_message" => dict.t_msg(@gen.I18nKey::ServerNotificationPrivateMessage)
    "solved" => dict.t_msg(@gen.I18nKey::ServerNotificationSolved)
    "reacted" => dict.t_msg(@gen.I18nKey::ServerNotificationReacted)
    "bookmark_reminder" => dict.t_msg(@gen.I18nKey::ServerNotificationBookmarkReminder)
    _ => dict.t_msg(@gen.I18nKey::ServerNotificationDefault)
  }
}

///|
pub fn inbox_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    process_due_timers(state)
    let user = require_user(state, ctx.request())
    let repo = state.repo()
    let notifications = repo.all(
      @gen.notification_model(),
      conditions=[@record.where_eq("user_id", @record.Int64(user.id))],
      order=Some("id"),
      direction=@record.Desc,
      limit=Some(50),
    )
    let actors = repo.preload_belongs_to(notifications, @model.notification_actor())
    let topic_ids : Array[@record.SqlValue] = []
    let post_ids : Array[@record.SqlValue] = []
    for notification in notifications {
      if notification.topic_id > 0L &&
        !topic_ids.contains(@record.Int64(notification.topic_id)) {
        topic_ids.push(@record.Int64(notification.topic_id))
      }
      if notification.post_id > 0L &&
        !post_ids.contains(@record.Int64(notification.post_id)) {
        post_ids.push(@record.Int64(notification.post_id))
      }
    }
    let topics : Map[Int64, @gen.Topic] = Map([])
    if !topic_ids.is_empty() {
      for topic in repo.all(
        @gen.topic_model(),
        conditions=[@record.where_in("id", topic_ids)],
      ) {
        topics[topic.id] = topic
      }
    }
    let post_numbers : Map[Int64, Int64] = Map([])
    if !post_ids.is_empty() {
      for post in repo.all(
        @gen.post_model(),
        conditions=[@record.where_in("id", post_ids)],
      ) {
        post_numbers[post.id] = post.post_number
      }
    }
    let entries : Array[@views.NotificationEntry] = []
    for notification in notifications {
      let actor = match actors.get_one(notification) {
        Some(value) => value
        None => placeholder_user(notification.actor_id, "someone")
      }
      let topic = topics.get(notification.topic_id)
      let title = match topic {
        Some(value) => value.title
        None => "a deleted topic"
      }
      let href = match topic {
        Some(value) => {
          let number = post_numbers.get(notification.post_id).unwrap_or(0L)
          if number > 0L {
            topic_path(value) + "#" + @views.post_anchor(number)
          } else {
            topic_path(value)
          }
        }
        None => "/latest"
      }
      entries.push(@views.NotificationEntry::{
        notification: view_notification(notification),
        actor_name: actor.username,
        topic_title: title,
        href,
        summary: notification_summary(notification, locale=locale_for(ctx.request())),
      })
    }
    let frame = frame_for(state, ctx, Some(user))
    ctx.html_ok(@views.notifications_page(frame, entries))
  }
}

///|
pub fn mark_notification_read_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let raw = ctx.param_required("id")
    let id = match parse_int64(raw) {
      Some(value) => value
      None => raise @controller.InvalidParam(field="id", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNotAnId))
    }
    ignore(
      state.repo().execute(
        "UPDATE notifications SET read = TRUE WHERE id = ? AND user_id = ?",
        [@record.Int64(id), @record.Int64(user.id)],
      ),
    )
    ctx.redirect_to("/notifications")
  }
}

///|
pub fn mark_all_read_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    ignore(
      state.repo().execute(
        "UPDATE notifications SET read = TRUE WHERE user_id = ? AND read = FALSE",
        [@record.Int64(user.id)],
      ),
    )
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashAllNotificationsRead))
    ctx.redirect_to("/notifications")
  }
}

///|
pub fn search_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let query = ctx.query_param("q").unwrap_or("").trim().to_owned()
    let repo = state.repo()
    let categories = all_categories(state)
    let topic_ids : Array[Int64] = []
    if !query.is_empty() {
      let pattern = like_term(query)
      let by_title = repo.all(
        @gen.topic_model(),
        conditions=[
          @record.where_eq("deleted", @record.Bool(false)),
          @record.where_like("title", pattern),
        ],
        order_expr=Some("last_posted_at DESC"),
        limit=Some(30),
      )
      for topic in by_title {
        if !topic_ids.contains(topic.id) {
          topic_ids.push(topic.id)
        }
      }
      let by_body = repo.all(
        @gen.post_model(),
        conditions=[
          @record.where_eq("deleted", @record.Bool(false)),
          @record.where_like("raw", pattern),
        ],
        order_expr=Some("created_at DESC"),
        limit=Some(50),
      )
      for post in by_body {
        if !topic_ids.contains(post.topic_id) && topic_ids.length() < 30 {
          topic_ids.push(post.topic_id)
        }
      }
    }
    let topics : Array[@gen.Topic] = []
    if !topic_ids.is_empty() {
      let values : Array[@record.SqlValue] = []
      for id in topic_ids {
        values.push(@record.Int64(id))
      }
      let found = repo.all(
        @gen.topic_model(),
        conditions=[
          @record.where_in("id", values),
          @record.where_eq("deleted", @record.Bool(false)),
          @record.where_ne("archetype", @record.Text("private_message")),
        ],
        order_expr=Some("last_posted_at DESC"),
      )
      for topic in found {
        topics.push(topic)
      }
    }
    let cards = load_topic_cards(state, viewer, topics)
    let frame = frame_for(state, ctx, viewer)
    ctx.html_ok(@views.search_page(frame, query, cards, view_categories(categories)))
  }
}

///|
pub fn tags_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let tags = state.repo().all(
      @gen.tag_model(),
      order=Some("topic_count"),
      direction=@record.Desc,
      limit=Some(60),
    )
    let categories = all_categories(state)
    let frame = frame_for(state, ctx, viewer)
    ctx.html_ok(@views.tags_page(frame, view_tags(tags), view_categories(categories)))
  }
}

///|
pub fn tag_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let name = ctx.param_required("name") catch {
      _ => raise @controller.InvalidParam(field="name", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorIsRequired))
    }
    let rows = state.repo().raw_query(
      @model.count_row_model(),
      "SELECT topic_tags.topic_id AS value FROM topic_tags JOIN tags ON tags.id = topic_tags.tag_id WHERE tags.name = ?",
      [@record.Text(name.to_lower())],
    ) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    let topics : Array[@gen.Topic] = []
    if !rows.is_empty() {
      let values : Array[@record.SqlValue] = []
      for row in rows {
        values.push(@record.Int64(row.value))
      }
      let found = state.repo().all(
        @gen.topic_model(),
        conditions=[
          @record.where_in("id", values),
          @record.where_eq("deleted", @record.Bool(false)),
          @record.where_ne("archetype", @record.Text("private_message")),
        ],
        order_expr=Some("pinned DESC, last_posted_at DESC"),
        limit=Some(state.page_size()),
      )
      for topic in found {
        topics.push(topic)
      }
    }
    let cards = load_topic_cards(state, viewer, topics)
    let categories = all_categories(state)
    let frame = frame_for(state, ctx, viewer)
    let content : Array[@view.VNode] = [
      @view.h1([@view.text("#" + name.to_lower())]),
      @view.p([
        @view.text(@views.pluralize(cards.length().to_int64(), "topic", "topics")),
      ], attrs=[@view.attr_class("page-description")]),
    ]
    for node in @views.topic_list(frame, cards, t_req_key(ctx.request(), @gen.I18nKey::ServerEmptyTagTopics)) {
      content.push(node)
    }
    ctx.html_ok(
      @views.page_with_sidebar(frame, "#" + name, content, @views.category_sidebar(frame, view_categories(categories))),
    )
  }
}
