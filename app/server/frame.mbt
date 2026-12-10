//! Request to view projection: the only place that turns `AppState` and the
//! controller context into the display values views consume.

///|
pub fn view_author(user : @gen.User) -> @views.AuthorView {
  {
    id: user.id,
    username: user.username,
    email: user.email,
    name: user.name,
    bio: user.bio,
    location: user.location,
    website: user.website,
    admin: user.admin,
    moderator: user.moderator,
    trust_level: user.trust_level,
    topic_count: user.topic_count,
    post_count: user.post_count,
    likes_given: user.likes_given,
    likes_received: user.likes_received,
    email_level: user.email_level,
    notification_prefs: user.notification_prefs,
    created_at: user.created_at,
    last_seen_at: user.last_seen_at,
    silenced_until: user.silenced_until,
    suspended_until: user.suspended_until,
    solutions_count: user.solutions_count,
    avatar_upload_id: user.avatar_upload_id,
    title: user.title,
  }
}

///|
pub fn view_authors(users : Array[@gen.User]) -> Array[@views.AuthorView] {
  let views : Array[@views.AuthorView] = []
  for user in users {
    views.push(view_author(user))
  }
  views
}

///|
pub fn view_viewer(user : @gen.User?) -> @views.AuthorView? {
  match user {
    Some(value) => Some(view_author(value))
    None => None
  }
}

///|
pub fn view_holder_map(
  holders : Map[Int64, Array[@gen.User]],
) -> Map[Int64, Array[@views.AuthorView]] {
  let projected : Map[Int64, Array[@views.AuthorView]] = Map([])
  for pair in holders {
    let (badge_id, users) = pair
    projected[badge_id] = view_authors(users)
  }
  projected
}

///|
pub fn view_topic(topic : @gen.Topic) -> @views.TopicView {
  {
    id: topic.id, title: topic.title, slug: topic.slug,
    category_id: topic.category_id, user_id: topic.user_id,
    posts_count: topic.posts_count, reply_count: topic.reply_count,
    like_count: topic.like_count, views: topic.views,
    highest_post_number: topic.highest_post_number,
    last_posted_at: topic.last_posted_at, created_at: topic.created_at,
    updated_at: topic.updated_at, pinned: topic.pinned, closed: topic.closed,
    archived: topic.archived, deleted: topic.deleted, excerpt: topic.excerpt,
    archetype: topic.archetype,
    slow_mode_seconds: topic.slow_mode_seconds,
    split_from_topic_id: topic.split_from_topic_id,
    accepted_post_id: topic.accepted_post_id,
    pinned_globally: topic.pinned_globally,
  }
}

///|
pub fn view_topics(topics : Array[@gen.Topic]) -> Array[@views.TopicView] {
  let views : Array[@views.TopicView] = []
  for topic in topics {
    views.push(view_topic(topic))
  }
  views
}

///|
pub fn view_topic_map(
  topics : Map[Int64, @gen.Topic],
) -> Map[Int64, @views.TopicView] {
  let projected : Map[Int64, @views.TopicView] = Map([])
  for pair in topics {
    let (id, topic) = pair
    projected[id] = view_topic(topic)
  }
  projected
}

///|
pub fn view_post(post : @gen.Post) -> @views.PostRowView {
  {
    id: post.id, topic_id: post.topic_id, user_id: post.user_id,
    post_number: post.post_number, raw: post.raw, cooked: post.cooked,
    reply_to_post_number: post.reply_to_post_number,
    like_count: post.like_count, reads: post.reads,
    word_count: post.word_count, version: post.version,
    deleted: post.deleted, created_at: post.created_at,
    updated_at: post.updated_at,
    wiki: post.wiki, whisper: post.post_type == 4L,
  }
}

///|
pub fn view_posts(posts : Array[@gen.Post]) -> Array[@views.PostRowView] {
  let views : Array[@views.PostRowView] = []
  for post in posts {
    views.push(view_post(post))
  }
  views
}

///|
pub fn view_flag(flag : @gen.Flag) -> @views.FlagView {
  {
    id: flag.id,
    post_id: flag.post_id,
    user_id: flag.user_id,
    reason: flag.reason,
    message: flag.message,
    status: flag.status,
    handled_by: flag.handled_by,
    handled_at: flag.handled_at,
    created_at: flag.created_at,
  }
}

///|
pub fn view_watched_word(word : @gen.WatchedWord) -> @views.WatchedWordView {
  {
    id: word.id,
    word: word.word,
    action: word.action,
    replacement: word.replacement,
    enabled: word.enabled,
    created_at: word.created_at,
  }
}

///|
pub fn view_watched_words(words : Array[@gen.WatchedWord]) -> Array[@views.WatchedWordView] {
  let views : Array[@views.WatchedWordView] = []
  for word in words {
    views.push(view_watched_word(word))
  }
  views
}

///|
pub fn view_reviewable(reviewable : @gen.Reviewable) -> @views.ReviewableView {
  {
    id: reviewable.id,
    target_type: reviewable.target_type,
    target_id: reviewable.target_id,
    flag_id: reviewable.flag_id,
    reason: reviewable.reason,
    score: reviewable.score,
    status: reviewable.status,
    claimed_by: reviewable.claimed_by,
    handled_by: reviewable.handled_by,
    handled_at: reviewable.handled_at,
    created_at: reviewable.created_at,
  }
}

///|
pub fn view_notification(notification : @gen.Notification) -> @views.NotificationView {
  {
    id: notification.id,
    user_id: notification.user_id,
    notification_type: notification.notification_type,
    topic_id: notification.topic_id,
    post_id: notification.post_id,
    actor_id: notification.actor_id,
    read: notification.read,
    created_at: notification.created_at,
  }
}

///|
pub fn view_tag(tag : @gen.Tag) -> @views.TagView {
  { id: tag.id, name: tag.name, topic_count: tag.topic_count }
}

///|
pub fn view_tags(tags : Array[@gen.Tag]) -> Array[@views.TagView] {
  let views : Array[@views.TagView] = []
  for tag in tags {
    views.push(view_tag(tag))
  }
  views
}

///|
pub fn view_staff_log(log : @gen.StaffLog) -> @views.StaffLogView {
  {
    id: log.id,
    actor_id: log.actor_id,
    action: log.action,
    target_type: log.target_type,
    target_id: log.target_id,
    details: log.details,
    created_at: log.created_at,
  }
}

///|
pub fn view_staff_logs(logs : Array[@gen.StaffLog]) -> Array[@views.StaffLogView] {
  let views : Array[@views.StaffLogView] = []
  for log in logs {
    views.push(view_staff_log(log))
  }
  views
}

///|
pub fn view_email_log(log : @gen.EmailLog) -> @views.EmailLogView {
  {
    id: log.id,
    user_id: log.user_id,
    recipient: log.recipient,
    email_type: log.email_type,
    subject: log.subject,
    body: log.body,
    status: log.status,
    detail: log.detail,
    created_at: log.created_at,
  }
}

///|
pub fn view_email_logs(logs : Array[@gen.EmailLog]) -> Array[@views.EmailLogView] {
  let views : Array[@views.EmailLogView] = []
  for log in logs {
    views.push(view_email_log(log))
  }
  views
}

///|
pub fn view_draft(draft : @gen.Draft) -> @views.DraftView {
  {
    id: draft.id,
    user_id: draft.user_id,
    draft_key: draft.draft_key,
    title: draft.title,
    raw: draft.raw,
    created_at: draft.updated_at,
    updated_at: draft.updated_at,
  }
}

///|
pub fn view_drafts(drafts : Array[@gen.Draft]) -> Array[@views.DraftView] {
  let views : Array[@views.DraftView] = []
  for draft in drafts {
    views.push(view_draft(draft))
  }
  views
}

///|
pub fn view_badge(badge : @gen.Badge) -> @views.BadgeView {
  {
    id: badge.id,
    name: badge.name,
    slug: badge.slug,
    description: badge.description,
    icon: badge.icon,
    color: badge.color,
    badge_type: badge.badge_type,
    created_at: badge.created_at,
  }
}

///|
pub fn view_badges(badges : Array[@gen.Badge]) -> Array[@views.BadgeView] {
  let views : Array[@views.BadgeView] = []
  for badge in badges {
    views.push(view_badge(badge))
  }
  views
}

///|
pub fn view_badge_map(
  badges : Map[Int64, Array[@gen.Badge]],
) -> Map[Int64, Array[@views.BadgeView]] {
  let projected : Map[Int64, Array[@views.BadgeView]] = Map([])
  for pair in badges {
    let (user_id, values) = pair
    projected[user_id] = view_badges(values)
  }
  projected
}

///|
pub fn view_group(group : @gen.Group) -> @views.GroupView {
  {
    id: group.id,
    name: group.name,
    slug: group.slug,
    color: group.color,
    bio: group.bio,
    visibility: group.visibility,
    member_count: group.member_count,
    created_at: group.created_at,
  }
}

///|
pub fn view_groups(groups : Array[@gen.Group]) -> Array[@views.GroupView] {
  let views : Array[@views.GroupView] = []
  for group in groups {
    views.push(view_group(group))
  }
  views
}

///|
pub fn view_group_map(
  groups : Map[Int64, Array[@gen.Group]],
) -> Map[Int64, Array[@views.GroupView]] {
  let projected : Map[Int64, Array[@views.GroupView]] = Map([])
  for pair in groups {
    let (user_id, values) = pair
    projected[user_id] = view_groups(values)
  }
  projected
}

///|
pub fn view_category(category : @gen.Category) -> @views.CategoryView {
  {
    id: category.id,
    name: category.name,
    slug: category.slug,
    color: category.color,
    description: category.description,
    position: category.position,
    topic_count: category.topic_count,
    post_count: category.post_count,
    parent_id: category.parent_id,
    topic_template: category.topic_template,
  }
}

///|
pub fn view_categories(categories : Array[@gen.Category]) -> Array[@views.CategoryView] {
  let views : Array[@views.CategoryView] = []
  for category in categories {
    views.push(view_category(category))
  }
  views
}

///|
pub async fn unread_notification_count(
  state : AppState,
  viewer : @gen.User?,
) -> Int64 {
  match viewer {
    Some(user) => {
      let rows = state.repo().raw_query(
        @model.count_row_model(),
        "SELECT COUNT(*) FROM notifications WHERE user_id = ? AND read = FALSE",
        [@record.Int64(user.id)],
      ) catch {
        _ => []
      }
      match rows {
        [row, ..] => row.value
        [] => 0L
      }
    }
    None => 0L
  }
}

///
/// Moonlight stylesheets for any page shell: tokens, the theme, the forum skin
/// and finally generated view CSS, with the path convention adding segment CSS.
pub fn theme_stylesheets(state : AppState, path : String) -> Array[@view.VNode] {
  let stylesheet_path = if path.has_prefix("/c/") { "/categories" } else { path }
  @assets.stylesheet_tags(
    state.assets().manifest(),
    stylesheet_path,
    always=[
      "base.css",
      "fonts.css",
      "icons.css",
      "moonlight.css",
      "components.css",
      "layout.css",
      "pages.css",
      "generated.css",
    ],
  )
}

///|
pub async fn frame_for(
  state : AppState,
  ctx : @controller.Context[AppState],
  viewer : @gen.User?,
) -> @views.Frame {
  let token = state.csrf().token(ctx.request()) catch { _ => "" }
  let unread = unread_notification_count(state, viewer)
  let settings = load_site_settings(state)
  let (projected, viewer_avatar_upload_id) = match viewer {
    Some(user) =>
      (
        Some(
          @view.Viewer::new(
            user.username,
            id=user.id,
            name=Some(user.name),
            admin=user.admin,
            moderator=user.moderator,
          ),
        ),
        user.avatar_upload_id,
      )
    None => (None, 0L)
  }
  let request_path = ctx.request().path()
  let resolved_locale = locale_for(ctx.request(), default_locale=settings.default_locale)
  @views.Frame::new(
    i18n=i18n_for(resolved_locale),
    site_name=settings.site_name,
    site_description=settings.site_description,
    csrf_token=token,
    viewer=projected,
    viewer_avatar_upload_id~,
    notice=ctx.flash().notice_message(),
    alert=ctx.flash().alert_message(),
    stylesheet=None,
    stylesheets=theme_stylesheets(state, request_path),
    now=state.now_micros(),
    unread_notifications=unread,
    path=ctx.request().path(),
    script=@assets.script_tag(state.assets().manifest(), "app.js"),
    editor_script=state.assets().url("markdown-editor.js"),
    csp_nonce=@security.csp_nonce(ctx.request()),
    importmap=Some(
      @assets.importmap_tag(
        state.assets().manifest(),
        site_importmap(),
        nonce=@security.csp_nonce(ctx.request()),
      ),
    ),
  )
}
