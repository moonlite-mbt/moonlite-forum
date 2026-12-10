//! Topic listings, the topic detail page and topic level actions.

///|
pub fn placeholder_user(id : Int64, username : String) -> @gen.User {
  {
    id,
    username,
    email: "",
    name: username,
    password_hash: "",
    bio: "",
    location: "",
    website: "",
    admin: false,
    moderator: false,
    trust_level: 0L,
    topic_count: 0L,
    post_count: 0L,
    likes_given: 0L,
    likes_received: 0L,
    email_level: 1L,
    notification_prefs: "",
    created_at: 0L,
    last_seen_at: 0L,
    silenced_until: 0L,
    suspended_until: 0L,
    warnings: 0L,
    approved: 1L,
    solutions_count: 0L,
    avatar_upload_id: 0L,
    title: "",
    totp_secret: "",
    totp_enabled: false,
    session_version: 1L,
  }
}

///|
pub async fn all_categories(
  state : AppState,
) -> Array[@gen.Category] raise @record.DbError {
  state.repo().all(
    @gen.category_model(),
    conditions=[@record.where_ne("slug", @record.Text("messages"))],
    order=Some("position"),
  )
}

///|
pub async fn category_by_slug(
  state : AppState,
  slug : String,
) -> @gen.Category? raise @record.DbError {
  let rows = state.repo().all(
    @gen.category_model(),
    conditions=[@record.where_eq("slug", @record.Text(slug))],
    limit=Some(1),
  )
  match rows {
    [category, ..] => Some(category)
    [] => None
  }
}

///|
pub fn page_param(ctx : @controller.Context[AppState]) -> Int32 {
  match ctx.query_param("page") {
    Some(raw) =>
      match parse_int64(raw) {
        Some(value) =>
          if value < 1L {
            1
          } else if value > 1000L {
            1000
          } else {
            value.to_int()
          }
        None => 1
      }
    None => 1
  }
}

///|
fn category_option(found : @gen.Category?) -> @gen.Category {
  match found {
    Some(value) => value
    None => {
      id: 0L,
      name: "Uncategorized",
      slug: "uncategorized",
      color: "777777",
      description: "",
      position: 0L,
      topic_count: 0L,
      post_count: 0L,
      created_at: 0L,
      parent_id: 0L,
      topic_template: "",
    }
  }
}

///|
pub async fn load_topic_cards(
  state : AppState,
  viewer : @gen.User?,
  topics : Array[@gen.Topic],
) -> Array[@views.TopicCard] raise @record.DbError {
  let repo = state.repo()
  let authors = repo.preload_belongs_to(topics, @model.topic_author())
  let categories = repo.preload_belongs_to(topics, @model.topic_category_of())
  let tags = repo.preload_many_to_many(topics, @model.topic_tags())
  let read : Map[Int64, @gen.TopicUser] = Map([])
  match viewer {
    Some(user) =>
      if !topics.is_empty() {
        let ids : Array[@record.SqlValue] = []
        for topic in topics {
          ids.push(@record.Int64(topic.id))
        }
        let rows = repo.all(
          @gen.topic_user_model(),
          conditions=[
            @record.where_eq("user_id", @record.Int64(user.id)),
            @record.where_in("topic_id", ids),
          ],
        )
        for row in rows {
          read[row.topic_id] = row
        }
      }
    None => ()
  }
  let cards : Array[@views.TopicCard] = []
  for topic in topics {
    let author = match authors.get_one(topic) {
      Some(value) => value
      None => placeholder_user(topic.user_id, "deleted")
    }
    let category = category_option(categories.get_one(topic))
    let tag_names : Array[String] = []
    for tag in tags.get(topic) {
      tag_names.push(tag.name)
    }
    let mut unread = 0L
    let mut bookmarked = false
    let mut bookmark_name = ""
    let mut bookmark_reminder_at = 0L
    match read.get(topic.id) {
      Some(entry) => {
        bookmarked = entry.bookmarked
        bookmark_name = entry.bookmark_name
        bookmark_reminder_at = entry.bookmark_reminder_at
        let diff = topic.highest_post_number - entry.last_read_post_number
        unread = if diff > 0L { diff } else { 0L }
      }
      None =>
        if viewer is Some(_) {
          unread = topic.highest_post_number
        }
    }
    cards.push({
      topic: view_topic(topic),
      author: view_author(author),
      category: view_category(category),
      tags: tag_names,
      unread,
      bookmarked,
      bookmark_name,
      bookmark_reminder_at,
    })
  }
  cards
}

///|
pub fn liked_post_ids(
  actions : Array[@gen.PostAction],
) -> Map[Int64, Bool] {
  let likes : Map[Int64, Bool] = Map([])
  for action in actions {
    if action.action_type == "like" {
      likes[action.post_id] = true
    }
  }
  likes
}

///|
pub async fn load_liked(
  state : AppState,
  viewer : @gen.User?,
  posts : Array[@gen.Post],
) -> Map[Int64, Bool] raise @record.DbError {
  match viewer {
    Some(user) =>
      if posts.is_empty() {
        Map([])
      } else {
        let ids : Array[@record.SqlValue] = []
        for post in posts {
          ids.push(@record.Int64(post.id))
        }
        let actions = state.repo().all(
          @gen.post_action_model(),
          conditions=[
            @record.where_eq("user_id", @record.Int64(user.id)),
            @record.where_eq("action_type", @record.Text("like")),
            @record.where_in("post_id", ids),
          ],
        )
        liked_post_ids(actions)
      }
    None => Map([])
  }
}

///|
pub fn post_views(
  posts : Array[@gen.Post],
  authors : @repo.Loaded[@gen.Post, @gen.User],
  likes : Map[Int64, Bool],
  viewer : @gen.User?,
  topic : @gen.Topic,
  reactions~ : Map[Int64, Array[@views.ReactionSummary]] = Map([]),
  polls~ : Map[Int64, Array[@views.PollView]] = Map([]),
  direct_replies~ : Map[Int64, Int64] = Map([]),
  reply_parents~ : Map[Int64, (String, String)] = Map([]),
  can_accept~ : Bool = false,
  min_wiki_trust~ : Int64 = 1L,
) -> Array[@views.PostView] {
  let views : Array[@views.PostView] = []
  for post in posts {
    let author = match authors.get_one(post) {
      Some(value) => value
      None => placeholder_user(post.user_id, "deleted")
    }
    let is_staff = match viewer {
      Some(user) => user.admin || user.moderator
      None => false
    }
    let can_edit = match viewer {
      Some(user) =>
        (user.id == post.user_id || is_staff || (post.wiki && user.trust_level >= min_wiki_trust)) &&
          !topic.archived
      None => false
    }
    let can_flag = match viewer {
      Some(user) => user.id != post.user_id && post.post_number > 1L && post.post_type != 4L
      None => false
    }
    let (reply_to_author, reply_to_excerpt) = if post.reply_to_post_number > 0L {
      reply_parents.get(post.reply_to_post_number).unwrap_or(("", ""))
    } else {
      ("", "")
    }
    views.push(@views.PostView::{
      post: view_post(post),
      author: view_author(author),
      liked: likes.get(post.id).unwrap_or(false),
      can_edit,
      can_flag,
      is_accepted: topic.accepted_post_id == post.id && post.id > 0L,
      can_accept: can_accept && post.post_type != 4L,
      reactions: reactions.get(post.id).unwrap_or([]),
      polls: polls.get(post.id).unwrap_or([]),
      direct_reply_count: direct_replies.get(post.post_number).unwrap_or(0L),
      reply_to_author,
      reply_to_excerpt,
    })
  }
  views
}

///|
pub async fn require_topic(
  state : AppState,
  ctx : @controller.Context[AppState],
) -> @gen.Topic raise @controller.ControllerError {
  let id = ctx.param_int("id").to_int64()
  let found = state.repo().find(@gen.topic_model(), id) catch {
    err => raise @controller.Conflict(@record.DbError::message(err))
  }
  let topic = match found {
    Some(topic) =>
      if topic.deleted {
        raise @controller.NotFound(resource="topic")
      } else {
        topic
      }
    None => raise @controller.NotFound(resource="topic")
  }
  if topic.archetype == "private_message" {
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let visible = can_view_private_topic(state, viewer, topic) catch { _ => false }
    if !visible {
      raise @controller.NotFound(resource="topic")
    }
  }
  topic
}

///|
pub async fn ensure_can_view_topic(
  state : AppState,
  viewer : @gen.User?,
  topic : @gen.Topic,
) -> Unit raise @controller.ControllerError {
  if topic.archetype == "private_message" {
    let visible = can_view_private_topic(state, viewer, topic) catch { _ => false }
    if !visible {
      raise @controller.NotFound(resource="topic")
    }
  } else {
    let hidden = hidden_category_ids(state, viewer) catch { _ => [] }
    if hidden.contains(topic.category_id) {
      raise @controller.NotFound(resource="topic")
    }
  }
}

///|
/// Last read marker write. The update keeps the highest number seen.
pub async fn mark_read(
  state : AppState,
  viewer : @gen.User,
  topic : @gen.Topic,
  last_number : Int64,
) -> Unit raise @record.DbError {
  let now = state.now_micros()
  ignore(
    state.repo().execute(
      "INSERT INTO topic_users (topic_id, user_id, last_read_post_number, notification_level, bookmarked, created_at, updated_at) VALUES (?, ?, ?, 1, FALSE, ?, ?) ON CONFLICT (topic_id, user_id) DO UPDATE SET last_read_post_number = CASE WHEN excluded.last_read_post_number > topic_users.last_read_post_number THEN excluded.last_read_post_number ELSE topic_users.last_read_post_number END, updated_at = excluded.updated_at",
      [
        @record.Int64(topic.id),
        @record.Int64(viewer.id),
        @record.Int64(last_number),
        @record.TimestampUtc(now),
        @record.TimestampUtc(now),
      ],
    ),
  )
}

///|
async fn topic_user_row(
  state : AppState,
  viewer : @gen.User?,
  topic : @gen.Topic,
) -> @gen.TopicUser? raise @record.DbError {
  match viewer {
    Some(user) => {
      let rows = state.repo().all(
        @gen.topic_user_model(),
        conditions=[
          @record.where_eq("topic_id", @record.Int64(topic.id)),
          @record.where_eq("user_id", @record.Int64(user.id)),
        ],
        limit=Some(1),
      )
      match rows {
        [row, ..] => Some(row)
        [] => None
      }
    }
    None => None
  }
}

///|
async fn quote_draft(
  state : AppState,
  topic : @gen.Topic,
  number : Int64,
) -> String raise @record.DbError {
  let rows = state.repo().all(
    @gen.post_model(),
    conditions=[
      @record.where_eq("topic_id", @record.Int64(topic.id)),
      @record.where_eq("post_number", @record.Int64(number)),
    ],
    limit=Some(1),
  )
  match rows {
    [post, ..] => {
      let out = StringBuilder()
      let mut lines = 0
      for line in post.raw.split("\n") {
        if lines >= 6 {
          break
        }
        out.write_string("> ")
        out.write_string(line.to_owned())
        out.write_char('\n')
        lines = lines + 1
      }
      out.write_char('\n')
      out.to_string()
    }
    [] => ""
  }
}

///|
async fn topic_reply_maps(
  state : AppState,
  topic_id : Int64,
  viewer_is_staff : Bool,
  page_posts : Array[@gen.Post],
) -> (Map[Int64, Int64], Map[Int64, (String, String)]) {
  let repo = state.repo()
  let conditions : Array[@record.Condition] = [
    @record.where_eq("topic_id", @record.Int64(topic_id)),
    @record.where_eq("deleted", @record.Bool(false)),
  ]
  if !viewer_is_staff {
    conditions.push(@record.where_ne("post_type", @record.Int64(4L)))
  }
  let all_posts = repo.all(@gen.post_model(), conditions~) catch { _ => [] }
  let direct_replies : Map[Int64, Int64] = Map([])
  let by_number : Map[Int64, @gen.Post] = Map([])
  for item in all_posts {
    by_number[item.post_number] = item
    if item.reply_to_post_number > 0L {
      let current = direct_replies.get(item.reply_to_post_number).unwrap_or(0L)
      direct_replies[item.reply_to_post_number] = current + 1L
    }
  }
  let needed_parents : Array[@gen.Post] = []
  let seen_nums : Map[Int64, Bool] = Map([])
  for post in page_posts {
    let parent_num = post.reply_to_post_number
    if parent_num > 0L && !seen_nums.contains(parent_num) {
      seen_nums[parent_num] = true
      match by_number.get(parent_num) {
        Some(parent) => needed_parents.push(parent)
        None => ()
      }
    }
  }
  let reply_parents : Map[Int64, (String, String)] = Map([])
  if !needed_parents.is_empty() {
    let parent_authors = repo.preload_belongs_to(needed_parents, @model.post_author()) catch {
      _ => return (direct_replies, reply_parents)
    }
    for parent in needed_parents {
      let uname = match parent_authors.get_one(parent) {
        Some(author) => author.username
        None => "deleted"
      }
      let excerpt = @core.truncate(@markdown.plain_text(parent.raw), 180)
      reply_parents[parent.post_number] = (uname, excerpt)
    }
  }
  (direct_replies, reply_parents)
}

///|
async fn render_topic(
  state : AppState,
  ctx : @controller.Context[AppState],
  viewer : @gen.User?,
  topic : @gen.Topic,
  page~ : Int32,
  draft~ : String,
  reply_to~ : Int64,
  errors~ : Map[String, Array[String]],
  status~ : @http.Status,
) -> @http.Response {
  let repo = state.repo()
  let page_size = state.page_size()
  let viewer_is_staff = match viewer {
    Some(user) => user.admin || user.moderator
    None => false
  }
  let conditions : Array[@record.Condition] = [
    @record.where_eq("topic_id", @record.Int64(topic.id)),
    @record.where_eq("deleted", @record.Bool(false)),
  ]
  if !viewer_is_staff {
    conditions.push(@record.where_ne("post_type", @record.Int64(4L)))
  }
  let total = repo.count(@gen.post_model(), conditions~)
  let page_count = if total <= 0L {
    1
  } else {
    ((total + page_size.to_int64() - 1L) / page_size.to_int64()).to_int()
  }
  let current = if page > page_count { page_count } else if page < 1 { 1 } else { page }
  let offset = (current - 1) * page_size
  let posts = repo.all(
    @gen.post_model(),
    conditions~,
    order=Some("post_number"),
    limit=Some(page_size),
    offset=Some(offset),
  )
  let authors = repo.preload_belongs_to(posts, @model.post_author())
  let likes = load_liked(state, viewer, posts)
  let reactions = load_post_reactions(state, viewer, posts) catch { _ => Map([]) }
  let polls = load_post_polls(state, viewer, posts) catch { _ => Map([]) }
  let (direct_replies, reply_parents) = topic_reply_maps(
    state,
    topic.id,
    viewer_is_staff,
    posts,
  )
  let can_accept = can_accept_solution(state, viewer, topic) catch { _ => false }
  let settings = load_site_settings(state)
  let views = post_views(
    posts,
    authors,
    likes,
    viewer,
    topic,
    reactions~,
    polls~,
    direct_replies~,
    reply_parents~,
    can_accept~,
    min_wiki_trust=settings.min_trust_to_edit_wiki,
  )
  let authors_of_topic = repo.preload_belongs_to([topic], @model.topic_author())
  let categories = repo.preload_belongs_to([topic], @model.topic_category_of())
  let tags = repo.preload_many_to_many([topic], @model.topic_tags())
  let author = match authors_of_topic.get_one(topic) {
    Some(value) => value
    None => placeholder_user(topic.user_id, "deleted")
  }
  let category = category_option(categories.get_one(topic))
  let tag_names : Array[String] = []
  for tag in tags.get(topic) {
    tag_names.push(tag.name)
  }
  let mut bookmarked = false
  let mut bookmark_name = ""
  let mut bookmark_reminder_at = 0L
  let mut watching = false
  match viewer {
    Some(user) => {
      let last_on_page = if views.is_empty() {
        topic.highest_post_number
      } else {
        match views[views.length() - 1] {
          view => view.post.post_number
        }
      }
      let relevant = if last_on_page > topic.highest_post_number {
        topic.highest_post_number
      } else {
        last_on_page
      }
      mark_read(state, user, topic, relevant)
      match topic_user_row(state, viewer, topic) {
        Some(row) => {
          bookmarked = row.bookmarked
          bookmark_name = row.bookmark_name
          bookmark_reminder_at = row.bookmark_reminder_at
          watching = row.notification_level >= 2L
        }
        None => ()
      }
    }
    None => ()
  }
  let can_moderate = match viewer {
    Some(user) => user.admin || user.moderator
    None => false
  }
  let frame = frame_for(state, ctx, viewer)
  let can_reply = match viewer {
    Some(_) => !topic.closed && !topic.archived &&
      can_reply_in(state, viewer, topic.category_id)
    None => false
  }
  let parent_category : @gen.Category? = if category.parent_id == 0L {
    None
  } else {
    repo.find(@gen.category_model(), category.parent_id) catch { _ => None }
  }
  let parent_view = match parent_category {
    Some(value) => Some(view_category(value))
    None => None
  }
  let participants = topic_participants(state, topic.id) catch { _ => [] }
  let split_from : (String, String)? = if topic.split_from_topic_id == 0L {
    None
  } else {
    match repo.find(@gen.topic_model(), topic.split_from_topic_id) {
      Some(source) => Some((source.title, topic_path(source)))
      None => None
    }
  }
  let timer_close_at = match close_timer_for(state, topic.id) {
    Some(timer) =>
      if timer.execute_at > state.now_micros() { Some(timer.execute_at) } else { None }
    None => None
  }
  let accepted_solution = load_accepted_solution(state, topic)
  let options = @views.TopicPageOptions::{
    author: view_author(author),
    category: view_category(category),
    parent_category: parent_view,
    tags: tag_names,
    posts: views,
    participants: view_authors(participants),
    split_from,
    page: current,
    page_count,
    bookmarked,
    bookmark_name,
    bookmark_reminder_at,
    watching,
    can_moderate,
    can_reply,
    can_whisper: viewer_is_staff,
    timer_close_at,
    accepted_solution,
    draft,
    reply_to,
    errors,
  }
  ctx.html(status, @views.topic_page(frame, view_topic(topic), options))
}

///|
pub async fn category_watch_level(
  state : AppState,
  category_id : Int64,
  user_id : Int64,
) -> Int64 {
  let rows = state.repo().all(
    @gen.category_user_model(),
    conditions=[
      @record.where_eq("category_id", @record.Int64(category_id)),
      @record.where_eq("user_id", @record.Int64(user_id)),
    ],
    limit=Some(1),
  ) catch {
    _ => []
  }
  match rows {
    [row, ..] => row.notification_level
    [] => 1L
  }
}

///|
pub async fn tag_watch_level(
  state : AppState,
  tag_name : String,
  user_id : Int64,
) -> Int64 {
  let tags = state.repo().all(
    @gen.tag_model(),
    conditions=[@record.where_eq("name", @record.Text(tag_name.trim().to_lower().to_owned()))],
    limit=Some(1),
  ) catch {
    _ => []
  }
  let tag_id = match tags {
    [t, ..] => t.id
    [] => return 1L
  }
  let rows = state.repo().all(
    @gen.tag_user_model(),
    conditions=[
      @record.where_eq("tag_id", @record.Int64(tag_id)),
      @record.where_eq("user_id", @record.Int64(user_id)),
    ],
    limit=Some(1),
  ) catch {
    _ => []
  }
  match rows {
    [row, ..] => row.notification_level
    [] => 1L
  }
}

///|
async fn muted_topic_ids_for_viewer(
  state : AppState,
  viewer : @gen.User?,
) -> (Array[Int64], Array[Int64]) {
  let muted_cats : Array[Int64] = []
  let muted_topics : Array[Int64] = []
  match viewer {
    None => ()
    Some(user) => {
      let cu_rows = state.repo().all(
        @gen.category_user_model(),
        conditions=[
          @record.where_eq("user_id", @record.Int64(user.id)),
          @record.where_eq("notification_level", @record.Int64(0L)),
        ],
      ) catch {
        _ => []
      }
      for row in cu_rows {
        if !muted_cats.contains(row.category_id) {
          muted_cats.push(row.category_id)
        }
      }
      let tu_rows = state.repo().all(
        @gen.tag_user_model(),
        conditions=[
          @record.where_eq("user_id", @record.Int64(user.id)),
          @record.where_eq("notification_level", @record.Int64(0L)),
        ],
      ) catch {
        _ => []
      }
      if !tu_rows.is_empty() {
        let tag_ids : Array[@record.SqlValue] = []
        for row in tu_rows {
          tag_ids.push(@record.Int64(row.tag_id))
        }
        let links = state.repo().all(
          @gen.topic_tag_model(),
          conditions=[@record.where_in("tag_id", tag_ids)],
        ) catch {
          _ => []
        }
        for link in links {
          if !muted_topics.contains(link.topic_id) {
            muted_topics.push(link.topic_id)
          }
        }
      }
    }
  }
  (muted_cats, muted_topics)
}

///|
pub fn listing_action(
  sort : String,
  category_slug : String?,
) -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    process_due_timers(state)
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let category = match category_slug {
      Some(slug) =>
        match category_by_slug(state, slug) {
          Some(value) => Some(value)
          None => raise @controller.NotFound(resource="category")
        }
      None => None
    }
    let hidden = hidden_category_ids(state, viewer)
    match category {
      Some(value) =>
        if hidden.contains(value.id) {
          raise @controller.NotFound(resource="category")
        }
      None => ()
    }
    let requested = match ctx.query_param("sort") {
      Some(value) => value
      None => sort
    }
    let active_sort = if requested == "top" { "top" } else { "latest" }
    let raw_status = ctx.query_param("status").unwrap_or("")
    let status_filter = if raw_status == "solved" || raw_status == "unsolved" {
      raw_status
    } else {
      ""
    }
    let page = page_param(ctx)
    let page_size = state.page_size()
    let conditions : Array[@record.Condition] = [
      @record.where_eq("deleted", @record.Bool(false)),
      @record.where_ne("archetype", @record.Text("private_message")),
    ]
    if status_filter == "solved" {
      conditions.push(@record.where_gt("accepted_post_id", @record.Int64(0L)))
    } else if status_filter == "unsolved" {
      conditions.push(@record.where_eq("accepted_post_id", @record.Int64(0L)))
    }
    let mut category_watch = 1L
    match category {
      Some(value) => {
        conditions.push(
          @record.where_eq("category_id", @record.Int64(value.id)),
        )
        match viewer {
          Some(u) => category_watch = category_watch_level(state, value.id, u.id)
          None => ()
        }
      }
      None => {
        let (muted_cats, muted_topics) = muted_topic_ids_for_viewer(state, viewer)
        for cid in muted_cats {
          conditions.push(@record.where_ne("category_id", @record.Int64(cid)))
        }
        for tid in muted_topics {
          conditions.push(@record.where_ne("id", @record.Int64(tid)))
        }
      }
    }
    for id in hidden {
      conditions.push(@record.where_ne("category_id", @record.Int64(id)))
    }
    let pin_col = match category {
      Some(_) => "pinned"
      None => "pinned_globally"
    }
    let order_expr = if active_sort == "top" {
      pin_col + " DESC, like_count DESC, last_posted_at DESC"
    } else {
      pin_col + " DESC, last_posted_at DESC"
    }
    let offset = (page - 1) * page_size
    let rows = state.repo().all(
      @gen.topic_model(),
      conditions~,
      order_expr=Some(order_expr),
      limit=Some(page_size + 1),
      offset=Some(offset),
    )
    let has_more = rows.length() > page_size
    let topics = if has_more {
      rows[:page_size].to_owned()
    } else {
      rows
    }
    let cards = load_topic_cards(state, viewer, topics)
    let categories : Array[@gen.Category] = []
    for value in all_categories(state) {
      if !hidden.contains(value.id) {
        categories.push(value)
      }
    }
    let base_path = match category {
      Some(value) => @views.category_path(view_category(value))
      None => if active_sort == "top" { "/top" } else { "/latest" }
    }
    let title = match category {
      Some(value) => value.name
      None => if active_sort == "top" { t_req_key(ctx.request(), @gen.I18nKey::ServerPageTopTitle) } else { t_req_key(ctx.request(), @gen.I18nKey::ServerPageLatestTitle) }
    }
    let description = match category {
      Some(value) => value.description
      None =>
        if active_sort == "top" {
          t_req_key(ctx.request(), @gen.I18nKey::ServerPageTopDescription)
        } else {
          t_req_key(ctx.request(), @gen.I18nKey::ServerPageLatestDescription)
        }
    }
    let frame = frame_for(state, ctx, viewer)
    let next_parts : Array[String] = []
    if active_sort == "top" {
      next_parts.push("sort=top")
    }
    if !status_filter.is_empty() {
      next_parts.push("status=" + status_filter)
    }
    let next_prefix = if next_parts.is_empty() {
      ""
    } else {
      next_parts.join("&") + "&"
    }
    let next_url = if has_more {
      base_path + "?" + next_prefix + "page=" + (page + 1).to_string() +
      "&partial=1"
    } else {
      ""
    }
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
      match category {
        Some(value) => Some(view_category(value))
        None => None
      },
      active_sort,
      page,
      has_more,
      base_path,
      next_url,
      status_filter~,
      category_watch_level=category_watch,
    )
    ctx.html_ok(content)
  }
}

///|
async fn page_for_post_number(
  state : AppState,
  viewer : @gen.User?,
  topic : @gen.Topic,
  post_number : Int64,
) -> Int32 {
  if post_number <= 1L {
    return 1
  }
  let viewer_is_staff = match viewer {
    Some(user) => user.admin || user.moderator
    None => false
  }
  let conditions : Array[@record.Condition] = [
    @record.where_eq("topic_id", @record.Int64(topic.id)),
    @record.where_eq("deleted", @record.Bool(false)),
    @record.where_lte("post_number", @record.Int64(post_number)),
  ]
  if !viewer_is_staff {
    conditions.push(@record.where_ne("post_type", @record.Int64(4L)))
  }
  let pos = state.repo().count(@gen.post_model(), conditions~) catch { _ => 1L }
  let page_size = state.page_size().to_int64()
  if pos <= 0L {
    1
  } else {
    ((pos - 1L) / page_size + 1L).to_int()
  }
}

///|
pub fn show_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    process_due_timers(state)
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let topic = require_topic(state, ctx)
    if hidden_category_ids(state, viewer).contains(topic.category_id) {
      raise @controller.NotFound(resource="topic")
    }
    let page = match ctx.query_param("page") {
      Some(_) => page_param(ctx)
      None =>
        match ctx.query_param("post") {
          Some(raw_post) =>
            match parse_int64(raw_post) {
              Some(num) => page_for_post_number(state, viewer, topic, num)
              None => 1
            }
          None => 1
        }
    }
    let mut draft = ""
    let mut reply_to = 0L
    match ctx.query_param("quote") {
      Some(raw) =>
        match parse_int64(raw) {
          Some(number) => {
            reply_to = number
            draft = quote_draft(state, topic, number) catch { _ => "" }
          }
          None => ()
        }
      None => ()
    }
    ignore(
      state.repo().execute("UPDATE topics SET views = views + 1 WHERE id = ?", [
        @record.Int64(topic.id),
      ]) catch { _ => @record.ExecResult::new(0) },
    )
    render_topic(
      state,
      ctx,
      viewer,
      topic,
      page~,
      draft~,
      reply_to~,
      errors=Map([]),
      status=@http.Status::ok(),
    )
  }
}

///|
pub fn new_topic_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let user = require_user(state, ctx.request())
    let hidden = hidden_category_ids(state, viewer)
    let visible_categories : Array[@gen.Category] = []
    for cat in all_categories(state) {
      if !hidden.contains(cat.id) {
        visible_categories.push(cat)
      }
    }
    let requested_cat = ctx.query_param("category").unwrap_or("").trim().to_owned()
    let mut selected_category : @gen.Category? = None
    if !requested_cat.is_empty() {
      let req_id = parse_int64(requested_cat)
      for cat in visible_categories {
        if cat.slug == requested_cat || req_id == Some(cat.id) {
          selected_category = Some(cat)
          break
        }
      }
    }
    let chosen = match selected_category {
      Some(c) => Some(c)
      None =>
        match visible_categories {
          [first, ..] => Some(first)
          [] => None
        }
    }
    let draft = draft_for(state, user.id, "new_topic")
    let saved_title = match draft {
      Some(value) => value.title
      None => ""
    }
    let mut saved_raw = match draft {
      Some(value) => value.raw
      None => ""
    }
    let selected_id = match chosen {
      Some(c) => {
        if saved_raw.trim().is_empty() && !c.topic_template.is_empty() {
          saved_raw = c.topic_template
        }
        c.id
      }
      None => 0L
    }
    let values = @views.ComposerValues::{
      title: saved_title,
      raw: saved_raw,
      category_id: selected_id,
      tags: "",
    }
    let frame = frame_for(state, ctx, viewer)
    ctx.html_ok(
      @views.new_topic_page(
        frame,
        view_categories(visible_categories),
        values,
        Map([]),
      ),
    )
  }
}

///|
pub fn create_topic_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let user = require_user(state, ctx.request())
    ensure_can_post(state, user)
    let settings = load_site_settings(state)
    if !user.admin && !user.moderator &&
      user.trust_level < settings.min_trust_to_create_topic {
      raise @controller.Forbidden(
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorTopicTrustRequired),
      )
    }
    let pairs = ctx.form_pairs()
    let title = form_text(pairs, "title").trim().to_owned()
    let filtered = apply_words(state, form_text(pairs, "raw").trim().to_owned())
    let raw = filtered.text
    let first_post = !user.admin && !user.moderator &&
      user.trust_level == 0L && user.post_count == 0L
    let tags_text = form_text(pairs, "tags").trim().to_owned()
    let category_id = form_int(pairs, "category_id").unwrap_or(0L)
    if !can_create_in(state, viewer, category_id) {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCategoryNoNewTopics))
    }
    let categories = all_categories(state)
    let frame = frame_for(state, ctx, viewer)
    let errors : Array[(String, String)] = []
    if title.length() < 8 {
      errors.push(("title", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorPasswordTooShort)))
    }
    if title.length() > 200 {
      errors.push(("title", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorTitleTooLong)))
    }
    if raw.length() < 15 {
      errors.push(("raw", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorBodyTooShort15)))
    }
    let mut category = None
    for candidate in categories {
      if candidate.id == category_id {
        category = Some(candidate)
      }
    }
    if category is None {
      errors.push(("category_id", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorChooseACategory)))
    }
    let values = @views.ComposerValues::{
      title,
      raw,
      category_id,
      tags: tags_text,
    }
    if !errors.is_empty() {
      return ctx.html(
        @http.Status::unprocessable_entity(),
        @views.new_topic_page(frame, view_categories(categories), values, @views.errors_map(errors)),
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
          "INSERT INTO topics (title, slug, category_id, user_id, posts_count, reply_count, like_count, views, highest_post_number, last_posted_at, created_at, updated_at, pinned, closed, archived, deleted, excerpt) VALUES (?, ?, ?, ?, 1, 0, 0, 0, 1, ?, ?, ?, FALSE, FALSE, FALSE, FALSE, ?)",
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
          tx.execute(
            "UPDATE users SET topic_count = topic_count + 1, post_count = post_count + 1 WHERE id = ?",
            [@record.Int64(user.id)],
          ),
        )
        ignore(
          tx.execute(
            "UPDATE categories SET topic_count = topic_count + 1, post_count = post_count + 1 WHERE id = ?",
            [@record.Int64(category_id)],
          ),
        )
        (id, first_post_id)
      },
    )
    let topic_row : @gen.Topic = {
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
    sync_post_polls(state, post_id, raw) catch { _ => () }
    let parsed_tags = split_tags(tags_text)
    for tag in parsed_tags {
      attach_tag(state, topic_row, tag) catch { _ => () }
    }
    if first_post || filtered.flag {
      let reason = if first_post { "queued_post" } else { "watched_word" }
      queue_post_review(state, topic_id, 1L, user, reason, 2L) catch { _ => () }
    }
    notify_topic_mentions(state, topic_row, post_id, user, raw) catch { _ => () }
    notify_linked(state, topic_row, post_id, user, raw) catch { _ => () }
    notify_category_and_tag_watchers(state, topic_row, post_id, user, parsed_tags) catch { _ => () }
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
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashTopicCreated))
    ctx.redirect_to(topic_path(topic_row))
  }
}

///|
pub async fn attach_tag(
  state : AppState,
  topic : @gen.Topic,
  name : String,
) -> Unit raise @record.DbError {
  let repo = state.repo()
  let rows = repo.all(
    @gen.tag_model(),
    conditions=[@record.where_eq("name", @record.Text(name))],
    limit=Some(1),
  )
  let tag = match rows {
    [found, ..] => found
    [] => {
      let created : @gen.Tag = { id: 0L, name, topic_count: 0L }
      match repo.insert(@gen.tag_model(), created) {
        Some(id) => { ..created, id: id, }
        None => raise @record.DecodeFailed(message="could not create a tag")
      }
    }
  }
  repo.attach(@model.topic_tags(), topic, tag)
  ignore(
    repo.execute("UPDATE tags SET topic_count = topic_count + 1 WHERE id = ?", [
      @record.Int64(tag.id),
    ]),
  )
}

///|
pub fn reply_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    process_due_timers(state)
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let user = require_user(state, ctx.request())
    ensure_can_post(state, user)
    let topic = require_topic(state, ctx)
    if !can_reply_in(state, viewer, topic.category_id) {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCategoryNoReplies))
    }
    if topic.closed || topic.archived {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorTopicClosed))
    }
    if topic.slow_mode_seconds > 0L &&
      !user.admin &&
      !user.moderator &&
      topic.last_posted_at + topic.slow_mode_seconds * 1000000L > state.now_micros() {
      raise @controller.Conflict(
        "slow mode is on: wait " + topic.slow_mode_seconds.to_string() + "s between replies",
      )
    }
    let pairs = ctx.form_pairs()
    let filtered = apply_words(state, form_text(pairs, "raw").trim().to_owned())
    let raw = filtered.text
    let first_post = !user.admin && !user.moderator &&
      user.trust_level == 0L && user.post_count == 0L
    let reply_to = form_int(pairs, "reply_to").unwrap_or(0L)
    let errors : Array[(String, String)] = []
    if raw.length() < 2 {
      errors.push(("raw", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCannotBeBlank)))
    }
    if reply_to > topic.highest_post_number {
      errors.push(("raw", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorQuotedPostMissing)))
    }
    if !errors.is_empty() {
      return render_topic(
        state,
        ctx,
        viewer,
        topic,
        page=1,
        draft=raw,
        reply_to~,
        errors=@views.errors_map(errors),
        status=@http.Status::unprocessable_entity(),
      )
    }
    let now = state.now_micros()
    let cooked = render_post_html(raw)
    let words = @markdown.word_count(raw).to_int64()
    let number = topic.highest_post_number + 1L
    let is_whisper = (user.admin || user.moderator) &&
      form_text(pairs, "whisper") == "1"
    let post_type = if is_whisper { 4L } else { 1L }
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
          tx.execute(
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
          tx.execute(
            "UPDATE users SET post_count = post_count + 1 WHERE id = ?",
            [@record.Int64(user.id)],
          ),
        )
        id
      },
    )
    sync_post_polls(state, post_id, raw) catch { _ => () }
    notify_reply(state, topic, post_id, user, raw, reply_to) catch { _ => () }
    notify_linked(state, topic, post_id, user, raw) catch { _ => () }
    if first_post || filtered.flag {
      let reason = if first_post { "queued_post" } else { "watched_word" }
      queue_post_review(state, topic.id, number, user, reason, 2L) catch { _ => () }
    }
    ignore(grant_badge(state, user.id, "first_post") catch { _ => false })
    ignore(refresh_trust_level(state, user) catch { _ => user.trust_level })
    if topic.archetype != "private_message" && !is_whisper {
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
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashReplyPosted))
    ctx.redirect_to(topic_path(topic) + "#" + @views.post_anchor(number))
  }
}

///|
pub fn moderate_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let pairs = ctx.form_pairs()
    let action = form_text(pairs, "action")
    let topic = if action == "restore" {
      let id = ctx.param_int("id").to_int64()
      let found = state.repo().find(@gen.topic_model(), id) catch {
        err => raise @controller.Conflict(@record.DbError::message(err))
      }
      match found {
        Some(topic) => topic
        None => raise @controller.NotFound(resource="topic")
      }
    } else {
      require_topic(state, ctx)
    }
    if !can_moderate_category(state, Some(user), topic.category_id) {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCanModerateOwnCategories))
    }
    let statement = match action {
      "pin" =>
        "UPDATE topics SET pinned = NOT pinned, pinned_globally = NOT pinned WHERE id = ?"
      "pin_globally" =>
        "UPDATE topics SET pinned = TRUE, pinned_globally = TRUE WHERE id = ?"
      "pin_category" =>
        "UPDATE topics SET pinned = TRUE, pinned_globally = FALSE WHERE id = ?"
      "unpin" =>
        "UPDATE topics SET pinned = FALSE, pinned_globally = FALSE WHERE id = ?"
      "close" =>
        "UPDATE topics SET closed = NOT closed WHERE id = ?"
      "archive" =>
        "UPDATE topics SET archived = NOT archived WHERE id = ?"
      "delete" => "UPDATE topics SET deleted = TRUE WHERE id = ?"
      "restore" => "UPDATE topics SET deleted = FALSE WHERE id = ?"
      "slow" => ""
      _ => ""
    }
    if action == "slow" {
      let seconds = form_int(pairs, "seconds").unwrap_or(0L)
      if seconds < 0L || seconds > 3600L {
        raise @controller.InvalidParam(
          field="seconds",
          message="slow mode must be between 0 and 3600 seconds",
        )
      }
      ignore(
        state.repo().execute(
          "UPDATE topics SET slow_mode_seconds = ? WHERE id = ?",
          [@record.Int64(seconds), @record.Int64(topic.id)],
        ),
      )
      log_staff(state, user, "moderate_slow", "topic", topic.id, seconds.to_string())
      ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashSlowModeSet))
      return ctx.redirect_to(topic_path(topic))
    }
    if statement.is_empty() {
      raise @controller.InvalidParam(field="action", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorUnknownAction))
    }
    ignore(state.repo().execute(statement, [@record.Int64(topic.id)]))
    log_staff(state, user, "moderate_" + action, "topic", topic.id, "")
    if action == "restore" {
      ignore(
        state.repo().execute("UPDATE posts SET deleted = FALSE WHERE topic_id = ?", [
          @record.Int64(topic.id),
        ]),
      )
    }
    if action == "delete" {
      ignore(
        state.repo().execute("UPDATE posts SET deleted = TRUE WHERE topic_id = ?", [
          @record.Int64(topic.id),
        ]),
      )
      state.forum().recount() catch { _ => () }
      if topic.archetype != "private_message" {
        dispatch_webhook_event(
          state,
          "topic_deleted",
          Json::object(
            Map([
              ("topic_id", Json::number(topic.id.to_double())),
              ("slug", Json::string(topic.slug)),
              ("moderator", Json::string(user.username)),
            ]),
          ),
        )
      }
      ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashTopicRemoved))
      return ctx.redirect_to("/latest")
    }
    state.forum().recount() catch { _ => () }
    if topic.archetype != "private_message" {
      dispatch_webhook_event(
        state,
        "topic_updated",
        Json::object(
          Map([
            ("topic_id", Json::number(topic.id.to_double())),
            ("action", Json::string(action)),
            ("moderator", Json::string(user.username)),
          ]),
        ),
      )
    }
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashTopicUpdated))
    ctx.redirect_to(topic_path(topic))
  }
}

///|
pub fn bookmark_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let topic = require_topic(state, ctx)
    ensure_can_view_topic(state, Some(user), topic)
    let now = state.now_micros()
    let pairs = ctx.form_pairs()
    let mode = form_text(pairs, "mode").trim().to_owned()
    let has_note = form_value(pairs, "bookmark_name") is Some(_)
    let has_reminder = form_value(pairs, "reminder_hours") is Some(_)
    if mode == "remove" {
      ignore(
        state.repo().execute(
          "INSERT INTO topic_users (topic_id, user_id, last_read_post_number, notification_level, bookmarked, created_at, updated_at, bookmark_name, bookmark_reminder_at, bookmark_reminder_sent) VALUES (?, ?, 0, 1, FALSE, ?, ?, '', 0, FALSE) ON CONFLICT (topic_id, user_id) DO UPDATE SET bookmarked = FALSE, bookmark_name = '', bookmark_reminder_at = 0, bookmark_reminder_sent = FALSE, updated_at = excluded.updated_at",
          [
            @record.Int64(topic.id),
            @record.Int64(user.id),
            @record.TimestampUtc(now),
            @record.TimestampUtc(now),
          ],
        ),
      )
      ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashBookmarkRemoved))
      return ctx.redirect_to(topic_path(topic))
    }
    if mode == "save" || has_note || has_reminder {
      let note = @core.truncate(form_text(pairs, "bookmark_name").trim().to_owned(), 140)
      let hours = match form_int(pairs, "reminder_hours") {
        Some(value) => if value < 0L { 0L } else if value > 8760L { 8760L } else { value }
        None => 0L
      }
      let reminder_at = if hours > 0L {
        now + hours * 3600L * 1000000L
      } else {
        0L
      }
      ignore(
        state.repo().execute(
          "INSERT INTO topic_users (topic_id, user_id, last_read_post_number, notification_level, bookmarked, created_at, updated_at, bookmark_name, bookmark_reminder_at, bookmark_reminder_sent) VALUES (?, ?, 0, 1, TRUE, ?, ?, ?, ?, FALSE) ON CONFLICT (topic_id, user_id) DO UPDATE SET bookmarked = TRUE, bookmark_name = excluded.bookmark_name, bookmark_reminder_at = excluded.bookmark_reminder_at, bookmark_reminder_sent = FALSE, updated_at = excluded.updated_at",
          [
            @record.Int64(topic.id),
            @record.Int64(user.id),
            @record.TimestampUtc(now),
            @record.TimestampUtc(now),
            @record.Text(note),
            @record.Int64(reminder_at),
          ],
        ),
      )
      notify(state, topic.user_id, "bookmarked", topic.id, 0L, user.id) catch {
        _ => ()
      }
      ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashBookmarkSaved))
      return ctx.redirect_to(topic_path(topic))
    }
    ignore(
      state.repo().execute(
        "INSERT INTO topic_users (topic_id, user_id, last_read_post_number, notification_level, bookmarked, created_at, updated_at) VALUES (?, ?, 0, 1, TRUE, ?, ?) ON CONFLICT (topic_id, user_id) DO UPDATE SET bookmarked = NOT topic_users.bookmarked, bookmark_name = CASE WHEN topic_users.bookmarked THEN '' ELSE topic_users.bookmark_name END, bookmark_reminder_at = CASE WHEN topic_users.bookmarked THEN 0 ELSE topic_users.bookmark_reminder_at END, bookmark_reminder_sent = CASE WHEN topic_users.bookmarked THEN FALSE ELSE topic_users.bookmark_reminder_sent END, updated_at = excluded.updated_at",
        [
          @record.Int64(topic.id),
          @record.Int64(user.id),
          @record.TimestampUtc(now),
          @record.TimestampUtc(now),
        ],
      ),
    )
    let rows = state.repo().all(
      @gen.topic_user_model(),
      conditions=[
        @record.where_eq("topic_id", @record.Int64(topic.id)),
        @record.where_eq("user_id", @record.Int64(user.id)),
      ],
      limit=Some(1),
    ) catch { _ => [] }
    for row in rows {
      if row.bookmarked {
        notify(state, topic.user_id, "bookmarked", topic.id, 0L, user.id) catch {
          _ => ()
        }
      }
    }
    ctx.redirect_to(topic_path(topic))
  }
}

///|
pub fn watch_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let topic = require_topic(state, ctx)
    ensure_can_view_topic(state, Some(user), topic)
    let now = state.now_micros()
    ignore(
      state.repo().execute(
        "INSERT INTO topic_users (topic_id, user_id, last_read_post_number, notification_level, bookmarked, created_at, updated_at) VALUES (?, ?, 0, 3, FALSE, ?, ?) ON CONFLICT (topic_id, user_id) DO UPDATE SET notification_level = CASE WHEN topic_users.notification_level >= 2 THEN 1 ELSE 3 END, updated_at = excluded.updated_at",
        [
          @record.Int64(topic.id),
          @record.Int64(user.id),
          @record.TimestampUtc(now),
          @record.TimestampUtc(now),
        ],
      ),
    )
    ctx.redirect_to(topic_path(topic))
  }
}

///|
/// Staff action: merge every post of this topic into another topic.
pub fn merge_topic_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let source = require_topic(state, ctx)
    if !can_moderate_category(state, Some(user), source.category_id) {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCanModerateOwnCategories))
    }
    let source_path = "/t/" + source.slug + "/" + source.id.to_string()
    let pairs = ctx.form_pairs()
    let into_id = form_int(pairs, "into_topic_id").unwrap_or(0L)
    let found = state.repo().find(@gen.topic_model(), into_id) catch {
      _ => None
    }
    match found {
      Some(target) =>
        if target.id == source.id || target.archetype == "private_message" {
          ctx.redirect_to(source_path)
        } else {
          let repo = state.repo()
          let now = state.now_micros()
          let posts = repo.all(
            @gen.post_model(),
            conditions=[@record.where_eq("topic_id", @record.Int64(source.id))],
            order_expr=Some("post_number ASC"),
            limit=Some(1000),
          ) catch {
            _ => []
          }
          let mut next_number = target.highest_post_number
          for item in posts {
            next_number = next_number + 1L
            ignore(
              repo.execute(
                "UPDATE posts SET topic_id = ?, post_number = ?, updated_at = ? WHERE id = ?",
                [
                  @record.Int64(target.id),
                  @record.Int64(next_number),
                  @record.TimestampUtc(now),
                  @record.Int64(item.id),
                ],
              ),
            )
          }
          ignore(
            repo.execute(
              "UPDATE topics SET deleted = TRUE, closed = TRUE, posts_count = 0, reply_count = 0 WHERE id = ?",
              [@record.Int64(source.id)],
            ),
          )
          if !posts.is_empty() {
            ignore(
              repo.execute(
                "UPDATE topics SET posts_count = posts_count + ?, highest_post_number = ?, last_posted_at = ? WHERE id = ?",
                [
                  @record.Int64(posts.length().to_int64()),
                  @record.Int64(next_number),
                  @record.TimestampUtc(now),
                  @record.Int64(target.id),
                ],
              ),
            )
          }
          log_staff(
            state,
            user,
            "merge_topic",
            "topic",
            source.id,
            "into " + target.id.to_string(),
          )
          ctx.redirect_to("/t/" + target.slug + "/" + target.id.to_string())
        }
      None => ctx.redirect_to(source_path)
    }
  }
}

///
/// Distinct authors of the visible posts, in first appearance order.
pub async fn topic_participants(
  state : AppState,
  topic_id : Int64,
) -> Array[@gen.User] raise @record.DbError {
  let repo = state.repo()
  let rows = repo.all(
    @gen.post_model(),
    conditions=[
      @record.where_eq("topic_id", @record.Int64(topic_id)),
      @record.where_eq("deleted", @record.Bool(false)),
    ],
    order=Some("post_number"),
  )
  let users : Array[@gen.User] = []
  let seen : Map[Int64, Bool] = Map([])
  for row in rows {
    if !seen.contains(row.user_id) {
      seen[row.user_id] = true
      match repo.find(@gen.user_model(), row.user_id) {
        Some(user) => users.push(user)
        None => ()
      }
    }
  }
  users
}

///
/// Staff action: move posts from `from_post_number` onwards into a new topic.
pub fn split_topic_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let source = require_topic(state, ctx)
    let source_path = topic_path(source)
    if !can_moderate_category(state, Some(user), source.category_id) {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCanModerateOwnCategories))
    }
    let invalid = fn(message : String) -> @http.Response {
      ctx.flash().alert(message)
      ctx.redirect_to(source_path)
    }
    if source.archetype == "private_message" {
      return invalid(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorSplitPrivate))
    }
    let pairs = ctx.form_pairs()
    let title = form_text(pairs, "title").trim().to_owned()
    let from = form_int(pairs, "from_post_number").unwrap_or(0L)
    if title.length() < 3 || title.length() > 200 {
      return invalid(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorSplitTitleInvalid))
    }
    if from < 2L || from > source.highest_post_number {
      return invalid(
        t_args_req_key(ctx.request(), @gen.I18nKey::ServerErrorSplitPostRange, Map([("max", source.highest_post_number.to_string())])),
      )
    }
    let repo = state.repo()
    let posts = repo.all(
      @gen.post_model(),
      conditions=[
        @record.where_eq("topic_id", @record.Int64(source.id)),
        @record.where_eq("deleted", @record.Bool(false)),
      ],
      order_expr=Some("post_number ASC"),
    ) catch { _ => [] }
    let moved : Array[@gen.Post] = []
    let mut source_last_at = source.created_at
    for post in posts {
      if post.post_number >= from {
        moved.push(post)
      } else {
        source_last_at = post.created_at
      }
    }
    if moved.is_empty() {
      return invalid(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorSplitNoPosts))
    }
    let now = state.now_micros()
    let slug = @views.slug_or(title, "topic")
    let excerpt = @core.truncate(@markdown.plain_text(moved[0].raw), 180)
    let author_id = moved[0].user_id
    let new_id = repo.transaction(
      async fn(tx) -> Int64 raise @record.DbError {
        let id = insert_row_id(
          tx.connection(),
          state.repo().dialect(),
          "INSERT INTO topics (title, slug, category_id, user_id, posts_count, reply_count, like_count, views, highest_post_number, last_posted_at, created_at, updated_at, pinned, closed, archived, deleted, excerpt, archetype, slow_mode_seconds, split_from_topic_id) VALUES (?, ?, ?, ?, ?, 0, 0, 0, ?, ?, ?, ?, FALSE, FALSE, FALSE, FALSE, ?, 'regular', 0, ?)",
          [
            @record.Text(title),
            @record.Text(slug),
            @record.Int64(source.category_id),
            @record.Int64(author_id),
            @record.Int64(moved.length().to_int64()),
            @record.Int64(moved.length().to_int64()),
            @record.TimestampUtc(moved[moved.length() - 1].created_at),
            @record.TimestampUtc(now),
            @record.TimestampUtc(now),
            @record.Text(excerpt),
            @record.Int64(source.id),
          ],
        )
        let mut number = 0L
        for post in moved {
          number = number + 1L
          ignore(
            tx.execute(
              "UPDATE posts SET topic_id = ?, post_number = ?, reply_to_post_number = 0 WHERE id = ?",
              [
                @record.Int64(id),
                @record.Int64(number),
                @record.Int64(post.id),
              ],
            ),
          )
        }
        let remaining = source.posts_count - moved.length().to_int64()
        let reply_count = if remaining > 1L { remaining - 1L } else { 0L }
        ignore(
          tx.execute(
            "UPDATE topics SET posts_count = ?, reply_count = ?, highest_post_number = ?, last_posted_at = ? WHERE id = ?",
            [
              @record.Int64(remaining),
              @record.Int64(reply_count),
              @record.Int64(from - 1L),
              @record.TimestampUtc(source_last_at),
              @record.Int64(source.id),
            ],
          ),
        )
        ignore(
          tx.execute(
            "UPDATE categories SET topic_count = topic_count + 1 WHERE id = ?",
            [@record.Int64(source.category_id)],
          ),
        )
        ignore(
          tx.execute(
            "UPDATE users SET topic_count = topic_count + 1 WHERE id = ?",
            [@record.Int64(author_id)],
          ),
        )
        id
      },
    ) catch {
      err => {
        ctx.flash().alert(
          t_args_req_key(ctx.request(), @gen.I18nKey::ServerErrorSplitFailed, Map([("error", @record.DbError::message(err))])),
        )
        return ctx.redirect_to(source_path)
      }
    }
    log_staff(
      state,
      user,
      "split_topic",
      "topic",
      source.id,
      "into " + new_id.to_string(),
    )
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashTopicSplit))
    ctx.redirect_to("/t/" + slug + "/" + new_id.to_string())
  }
}

///|
pub fn post_replies_json_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let topic = require_topic(state, ctx)
    ensure_can_view_topic(state, viewer, topic)
    let post_number = ctx.param_int("post_number").to_int64()
    let viewer_is_staff = match viewer {
      Some(user) => user.admin || user.moderator
      None => false
    }
    let target_conds : Array[@record.Condition] = [
      @record.where_eq("topic_id", @record.Int64(topic.id)),
      @record.where_eq("post_number", @record.Int64(post_number)),
      @record.where_eq("deleted", @record.Bool(false)),
    ]
    if !viewer_is_staff {
      target_conds.push(@record.where_ne("post_type", @record.Int64(4L)))
    }
    let targets = state.repo().all(@gen.post_model(), conditions=target_conds, limit=Some(1))
    if targets.is_empty() {
      raise @controller.NotFound(resource="post")
    }
    let reply_conds : Array[@record.Condition] = [
      @record.where_eq("topic_id", @record.Int64(topic.id)),
      @record.where_eq("reply_to_post_number", @record.Int64(post_number)),
      @record.where_eq("deleted", @record.Bool(false)),
    ]
    if !viewer_is_staff {
      reply_conds.push(@record.where_ne("post_type", @record.Int64(4L)))
    }
    let replies = state.repo().all(
      @gen.post_model(),
      conditions=reply_conds,
      order=Some("post_number"),
      limit=Some(50),
    )
    let authors = state.repo().preload_belongs_to(replies, @model.post_author())
    let items : Array[Json] = []
    for reply in replies {
      let author = match authors.get_one(reply) {
        Some(value) => value
        None => placeholder_user(reply.user_id, "deleted")
      }
      let href = topic_path(topic) + "?post=" + reply.post_number.to_string() + "#" + @views.post_anchor(reply.post_number)
      items.push(
        Json::object(
          Map([
            ("id", Json::number(reply.id.to_double())),
            ("post_number", Json::number(reply.post_number.to_double())),
            ("username", Json::string(author.username)),
            ("name", Json::string(author.name)),
            ("excerpt", Json::string(@core.truncate(@markdown.plain_text(reply.raw), 200))),
            ("cooked", Json::string(reply.cooked)),
            ("created_at", Json::string(@core.format_utc_timestamp(reply.created_at))),
            ("href", Json::string(href)),
          ]),
        ),
      )
    }
    ctx.json_response(
      @http.Status::ok(),
      Json::object(
        Map([
          ("post_number", Json::number(post_number.to_double())),
          ("replies", Json::array(items)),
        ]),
      ),
    )
  }
}

///|
pub fn post_summary_json_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let topic = require_topic(state, ctx)
    ensure_can_view_topic(state, viewer, topic)
    let post_number = ctx.param_int("post_number").to_int64()
    let viewer_is_staff = match viewer {
      Some(user) => user.admin || user.moderator
      None => false
    }
    let conds : Array[@record.Condition] = [
      @record.where_eq("topic_id", @record.Int64(topic.id)),
      @record.where_eq("post_number", @record.Int64(post_number)),
      @record.where_eq("deleted", @record.Bool(false)),
    ]
    if !viewer_is_staff {
      conds.push(@record.where_ne("post_type", @record.Int64(4L)))
    }
    let rows = state.repo().all(@gen.post_model(), conditions=conds, limit=Some(1))
    let post = match rows {
      [first, ..] => first
      [] => raise @controller.NotFound(resource="post")
    }
    let author = match (state.repo().find(@gen.user_model(), post.user_id) catch { _ => None }) {
      Some(user) => user
      None => placeholder_user(post.user_id, "deleted")
    }
    let href = topic_path(topic) + "?post=" + post.post_number.to_string() + "#" + @views.post_anchor(post.post_number)
    ctx.json_response(
      @http.Status::ok(),
      Json::object(
        Map([
          ("post_number", Json::number(post.post_number.to_double())),
          ("username", Json::string(author.username)),
          ("name", Json::string(author.name)),
          ("excerpt", Json::string(@core.truncate(@markdown.plain_text(post.raw), 240))),
          ("cooked", Json::string(post.cooked)),
          ("created_at", Json::string(@core.format_utc_timestamp(post.created_at))),
          ("href", Json::string(href)),
        ]),
      ),
    )
  }
}

///|
fn clamp_watch_level(raw : Int64?) -> Int64 {
  match raw {
    Some(v) => if v >= 0L && v <= 3L { v } else { 1L }
    None => 1L
  }
}

///|
pub fn watch_category_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let slug = ctx.param_required("slug") catch {
      _ => raise @controller.NotFound(resource="category")
    }
    let category = match category_by_slug(state, slug) {
      Some(c) => c
      None => raise @controller.NotFound(resource="category")
    }
    if hidden_category_ids(state, Some(user)).contains(category.id) {
      raise @controller.NotFound(resource="category")
    }
    let pairs = ctx.form_pairs()
    let level = clamp_watch_level(form_int(pairs, "notification_level"))
    let now = state.now_micros()
    ignore(
      state.repo().execute(
        "INSERT INTO category_users (category_id, user_id, notification_level, created_at, updated_at) VALUES (?, ?, ?, ?, ?) ON CONFLICT (category_id, user_id) DO UPDATE SET notification_level = excluded.notification_level, updated_at = excluded.updated_at",
        [
          @record.Int64(category.id),
          @record.Int64(user.id),
          @record.Int64(level),
          @record.TimestampUtc(now),
          @record.TimestampUtc(now),
        ],
      ),
    )
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashCategoryWatchSaved))
    ctx.redirect_to(@views.category_path(view_category(category)))
  }
}

///|
pub fn watch_tag_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let name = ctx.param_required("name") catch {
      _ => raise @controller.NotFound(resource="tag")
    }
    let clean = name.trim().to_lower().to_owned()
    if clean.is_empty() {
      raise @controller.NotFound(resource="tag")
    }
    let repo = state.repo()
    let tags = repo.all(
      @gen.tag_model(),
      conditions=[@record.where_eq("name", @record.Text(clean))],
      limit=Some(1),
    )
    let tag_id = match tags {
      [found, ..] => found.id
      [] =>
        match (
          repo.insert(
            @gen.tag_model(),
            { id: 0L, name: clean, topic_count: 0L },
          ) catch {
            _ => None
          }
        ) {
          Some(id) => id
          None => raise @controller.NotFound(resource="tag")
        }
    }
    let pairs = ctx.form_pairs()
    let level = clamp_watch_level(form_int(pairs, "notification_level"))
    let now = state.now_micros()
    ignore(
      repo.execute(
        "INSERT INTO tag_users (tag_id, user_id, notification_level, created_at, updated_at) VALUES (?, ?, ?, ?, ?) ON CONFLICT (tag_id, user_id) DO UPDATE SET notification_level = excluded.notification_level, updated_at = excluded.updated_at",
        [
          @record.Int64(tag_id),
          @record.Int64(user.id),
          @record.Int64(level),
          @record.TimestampUtc(now),
          @record.TimestampUtc(now),
        ],
      ),
    )
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashTagWatchSaved))
    ctx.redirect_to("/tag/" + clean)
  }
}

