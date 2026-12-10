///|
fn sample_frame(viewer : @view.Viewer?) -> Frame {
  Frame::new(i18n=en_i18n(), site_name="MoonLite", viewer~, now=1000000000000L, path="/t/hello/7")
}

///|
fn sample_author(username : String) -> AuthorView {
  {
    id: 3L,
    username,
    email: "",
    name: "",
    bio: "",
    location: "",
    website: "",
    admin: false,
    moderator: false,
    trust_level: 1L,
    topic_count: 1L,
    post_count: 1L,
    likes_given: 0L,
    likes_received: 0L,
    email_level: 1L,
    notification_prefs: "",
    created_at: 0L,
    last_seen_at: 0L,
    silenced_until: 0L,
    suspended_until: 0L,
    solutions_count: 0L,
    avatar_upload_id: 0L,
    title: "",
  }
}

///|
fn sample_category() -> CategoryView {
  {
    id: 2L,
    name: "General",
    slug: "general",
    color: "0088cc",
    description: "",
    position: 1L,
    topic_count: 1L,
    post_count: 1L,
    parent_id: 0L,
    topic_template: "",
  }
}

///|
fn sample_topic() -> TopicView {
  {
    id: 7L,
    title: "Hello MoonLite",
    slug: "hello-moonlite",
    category_id: 2L,
    user_id: 3L,
    posts_count: 1L,
    reply_count: 0L,
    like_count: 2L,
    views: 5L,
    highest_post_number: 1L,
    last_posted_at: 0L,
    created_at: 0L,
    updated_at: 0L,
    pinned: false,
    closed: false,
    archived: false,
    deleted: false,
    excerpt: "Hello from the snapshot",
    archetype: "regular",
    slow_mode_seconds: 0L,
    split_from_topic_id: 0L,
    accepted_post_id: 0L,
    pinned_globally: false,
  }
}

///|
test "topic pages render the post, author, category and actions" {
  let author = sample_author("moon")
  let post : PostRowView = {
    id: 11L,
    topic_id: 7L,
    user_id: 3L,
    post_number: 1L,
    raw: "Hello **world**",
    cooked: "<p>Hello <strong>world</strong></p>",
    reply_to_post_number: 0L,
    like_count: 2L,
    reads: 0L,
    word_count: 2L,
    version: 1L,
    deleted: false,
    created_at: 0L,
    updated_at: 0L,
    wiki: false,
    whisper: false,
  }
  let view : PostView = {
    post,
    author,
    liked: false,
    can_edit: false,
    can_flag: false,
    is_accepted: false,
    can_accept: false,
    reactions: [],
    polls: [],
    direct_reply_count: 0L,
    reply_to_author: "",
    reply_to_excerpt: "",
  }
  let options : TopicPageOptions = {
    author,
    category: sample_category(),
    parent_category: None,
    tags: ["moonbit"],
    posts: [view],
    participants: [author],
    split_from: None,
    page: 1,
    page_count: 1,
    bookmarked: false,
    bookmark_name: "",
    bookmark_reminder_at: 0L,
    watching: false,
    can_moderate: false,
    can_reply: true,
    can_whisper: false,
    timer_close_at: None,
    accepted_solution: None,
    draft: "",
    reply_to: 0L,
    errors: Map([]),
  }
  let html = @view.render(
    topic_page(
      sample_frame(Some(@view.Viewer::new("ruby", id=4L))),
      sample_topic(),
      options,
    ),
  )
  for needle in [
    "Hello MoonLite",
    "General",
    "moonbit",
    "Hello <strong>world</strong>",
    "avatar",
    ">moon<",
    "Like · 2",
    "Bookmark",
    "Reply",
  ] {
    if !html.contains(needle) {
      fail("topic page snapshot is missing " + needle)
    }
  }
}

///|
test "group pages list members and the join state" {
  let group : GroupView = {
    id: 5L,
    name: "Designers",
    slug: "designers",
    color: "0088CC",
    bio: "Interface talk",
    visibility: 0L,
    member_count: 2L,
    created_at: 0L,
  }
  let members = [sample_author("moon"), sample_author("ruby")]
  let viewer = sample_author("moon")
  let html = @view.render(
    group_page(
      sample_frame(Some(@view.Viewer::new("moon", id=3L))),
      group,
      members,
      true,
      Some(viewer),
    ),
  )
  for needle in ["Designers", "Interface talk", "@moon", "@ruby", "Leave group"] {
    if !html.contains(needle) {
      fail("group page snapshot is missing " + needle)
    }
  }
}

///|
test "profile pages render trust, groups and badges" {
  let user = sample_author("moon")
  let activity : ProfileActivity = {
    topics: [],
    posts: [],
    topic_titles: Map([]),
    topics_by_id: Map([]),
  }
  let group : GroupView = {
    id: 5L,
    name: "Designers",
    slug: "designers",
    color: "0088CC",
    bio: "",
    visibility: 0L,
    member_count: 1L,
    created_at: 0L,
  }
  let badge : BadgeView = {
    id: 9L,
    name: "Welcome",
    slug: "welcome",
    description: "Joined the community.",
    icon: "sparkles",
    color: "E45735",
    badge_type: 3L,
    created_at: 0L,
  }
  let progress : TrustProgress = {
    level: 2L,
    posts: 3L,
    likes: 1L,
    days: 2L,
    next_level: 3L,
    posts_needed: 12L,
    likes_needed: 4L,
    days_needed: 28L,
  }
  let html = @view.render(
    profile_page(sample_frame(None), user, activity, [group], [badge], progress),
  )
  for needle in [
    "@moon",
    "TL2",
    "Member",
    "Trust",
    "Groups",
    "Designers",
    "Badges",
    "Welcome",
    "Next: Regular",
  ] {
    if !html.contains(needle) {
      fail("profile page snapshot is missing " + needle)
    }
  }
}
