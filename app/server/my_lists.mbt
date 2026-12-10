//! Personal topic lists: unread, new, bookmarked and liked.
//!
//! The read state lives in `topic_users` (`last_read_post_number`,
//! `bookmarked`) and likes in `post_actions`, so these pages are projections
//! over data that already exists; nothing is duplicated.

///|
fn my_list_title(kind : String, locale~ : String = "en") -> (String, String) {
  let dict = i18n_for(locale)
  match kind {
    "unread" => (dict.t_msg(@gen.I18nKey::ServerPageUnreadTitle), dict.t_msg(@gen.I18nKey::ServerPageUnreadDescription))
    "new" => (dict.t_msg(@gen.I18nKey::ServerPageNewTitle), dict.t_msg(@gen.I18nKey::ServerPageNewDescription))
    "bookmarked" => (dict.t_msg(@gen.I18nKey::ServerPageBookmarksTitle), dict.t_msg(@gen.I18nKey::ServerPageBookmarksDescription))
    "likes" => (dict.t_msg(@gen.I18nKey::ServerPageMyLikesTitle), dict.t_msg(@gen.I18nKey::ServerPageMyLikesDescription))
    _ => (dict.t_msg(@gen.I18nKey::ServerPageMyTopicsTitle), dict.t_msg(@gen.I18nKey::ServerPageMyTopicsDescription))
  }
}

///|
async fn viewed_topic_user_rows(
  state : AppState,
  viewer : @gen.User,
) -> Array[@gen.TopicUser] {
  state.repo().all(
    @gen.topic_user_model(),
    conditions=[@record.where_eq("user_id", @record.Int64(viewer.id))],
    limit=Some(1000),
  ) catch {
    _ => []
  }
}

///|
async fn liked_topic_ids(
  state : AppState,
  viewer : @gen.User,
) -> Array[Int64] {
  let ids : Array[Int64] = []
  let actions = state.repo().all(
    @gen.post_action_model(),
    conditions=[
      @record.where_eq("user_id", @record.Int64(viewer.id)),
      @record.where_eq("action_type", @record.Text("like")),
    ],
    limit=Some(1000),
  ) catch {
    _ => []
  }
  if actions.is_empty() {
    return ids
  }
  let post_ids : Array[@record.SqlValue] = []
  for action in actions {
    post_ids.push(@record.Int64(action.post_id))
  }
  let posts = state.repo().all(
    @gen.post_model(),
    conditions=[@record.where_in("id", post_ids)],
    limit=Some(1000),
  ) catch {
    _ => []
  }
  for post in posts {
    if !ids.contains(post.topic_id) {
      ids.push(post.topic_id)
    }
  }
  ids
}

///|
pub fn my_list_action(kind : String) -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    process_due_timers(state)
    let current = current_viewer(state, ctx.request()) catch { _ => None }
    match current {
      None => ctx.redirect_to("/login")
      Some(viewer) => {
        let page = page_param(ctx)
        let page_size = state.page_size()
        let rows = viewed_topic_user_rows(state, viewer)
        let read : Map[Int64, Int64] = Map([])
        let bookmarked : Map[Int64, Bool] = Map([])
        for row in rows {
          read[row.topic_id] = row.last_read_post_number
          if row.bookmarked {
            bookmarked[row.topic_id] = true
          }
        }
        let liked = if kind == "likes" {
          liked_topic_ids(state, viewer)
        } else {
          []
        }
        let hidden = hidden_category_ids(state, Some(viewer))
        let all_topics = state.repo().all(
          @gen.topic_model(),
          conditions=[
            @record.where_eq("deleted", @record.Bool(false)),
            @record.where_ne("archetype", @record.Text("private_message")),
          ],
          order_expr=Some("pinned DESC, last_posted_at DESC"),
          limit=Some(1000),
        ) catch {
          _ => []
        }
        let filtered : Array[@gen.Topic] = []
        for topic in all_topics {
          if hidden.contains(topic.category_id) {
            continue
          }
          let matches = match kind {
            "unread" =>
              match read.get(topic.id) {
                Some(last) => last < topic.posts_count
                None => false
              }
            "new" => read.get(topic.id) is None
            "bookmarked" => bookmarked.get(topic.id) is Some(_)
            "likes" => liked.contains(topic.id)
            _ => true
          }
          if matches {
            filtered.push(topic)
          }
        }
        let offset = (page - 1).to_int() * page_size.to_int()
        let candidates = filtered.length()
        let start = if offset > candidates { candidates } else { offset }
        let end = if start + page_size.to_int() > candidates {
          candidates
        } else {
          start + page_size.to_int()
        }
        let slice = if start < candidates {
          filtered[start:end].to_owned()
        } else {
          []
        }
        let has_more = end < candidates
        let cards = load_topic_cards(state, Some(viewer), slice) catch { _ => [] }
        let categories : Array[@gen.Category] = []
        for value in all_categories(state) {
          if !hidden.contains(value.id) {
            categories.push(value)
          }
        }
        let base_path = match kind {
          "unread" => "/unread"
          "new" => "/new"
          "bookmarked" => "/my/bookmarks"
          "likes" => "/my/likes"
          _ => "/latest"
        }
        let (title, description) = my_list_title(kind, locale=locale_for(ctx.request()))
        let next_url = if has_more {
          base_path + "?page=" + (page + 1).to_string() + "&partial=1"
        } else {
          ""
        }
        let frame = frame_for(state, ctx, Some(viewer))
        if ctx.query_param("partial") == Some("1") {
          return ctx.fragment([
            @view.div(@views.topic_list(frame, cards, frame.t_key(@gen.I18nKey::EmptyTopics)), attrs=[
              @view.attr_id("topic-list"),
              @view.attr("data-next-url", next_url),
            ]),
          ])
        }
        let content = @views.listing_page(
          frame,
          title,
          description,
          cards,
          view_categories(categories),
          None,
          "latest",
          page,
          has_more,
          base_path,
          next_url,
        )
        ctx.html_ok(content)
      }
    }
  }
}
