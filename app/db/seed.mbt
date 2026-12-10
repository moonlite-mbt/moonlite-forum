//! Deterministic demo content for a fresh database.

///|
pub(all) struct PublishedTopic {
  topic_id : Int64
  post_ids : Array[Int64]
}

///|
async fn insert_user(
  repo : @repo.Repo,
  username~ : String,
  email~ : String,
  name~ : String,
  password_hash~ : String,
  admin~ : Bool,
  moderator~ : Bool,
  created_at~ : Int64,
) -> Int64 raise @record.DbError {
  let row : @gen.User = {
    id: 0L,
    username,
    email,
    name,
    password_hash,
    bio: "",
    location: "",
    website: "",
    admin,
    moderator,
    trust_level: if admin { 4L } else { 1L },
    topic_count: 0L,
    post_count: 0L,
    likes_given: 0L,
    likes_received: 0L,
    email_level: 1L,
    notification_prefs: "",
    created_at,
    last_seen_at: created_at,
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
  match repo.insert(@gen.user_model(), row) {
    Some(id) => id
    None => raise @record.DecodeFailed(message="seed could not create a user")
  }
}

///|
async fn insert_category(
  repo : @repo.Repo,
  name~ : String,
  slug~ : String,
  color~ : String,
  description~ : String,
  position~ : Int64,
  created_at~ : Int64,
) -> Int64 raise @record.DbError {
  let row : @gen.Category = {
    id: 0L,
    name,
    slug,
    color,
    description,
    position,
    topic_count: 0L,
    post_count: 0L,
    created_at,
    parent_id: 0L,
    topic_template: "",
  }
  match repo.insert(@gen.category_model(), row) {
    Some(id) => id
    None => raise @record.DecodeFailed(message="seed could not create a category")
  }
}

///|
async fn ensure_tag(
  repo : @repo.Repo,
  name : String,
) -> @gen.Tag raise @record.DbError {
  let found = repo.all(
    @gen.tag_model(),
    conditions=[@record.where_eq("name", @record.Text(name))],
    limit=Some(1),
  )
  match found {
    [tag, ..] => tag
    [] => {
      let tag : @gen.Tag = { id: 0L, name, topic_count: 0L }
      match repo.insert(@gen.tag_model(), tag) {
        Some(id) => { ..tag, id: id, }
        None => raise @record.DecodeFailed(message="seed could not create a tag")
      }
    }
  }
}

///|
async fn attach_tag(
  repo : @repo.Repo,
  topic : @gen.Topic,
  name : String,
) -> Unit raise @record.DbError {
  let tag = ensure_tag(repo, name)
  repo.attach(@model.topic_tags(), topic, tag)
}

///|
async fn insert_post(
  repo : @repo.Repo,
  topic_id~ : Int64,
  user_id~ : Int64,
  post_number~ : Int64,
  raw~ : String,
  reply_to~ : Int64,
  created_at~ : Int64,
) -> Int64 raise @record.DbError {
  let row : @gen.Post = {
    id: 0L,
    topic_id,
    user_id,
    post_number,
    raw,
    cooked: @markdown.render_to_string(raw),
    reply_to_post_number: reply_to,
    like_count: 0L,
    reads: 0L,
    word_count: @markdown.word_count(raw).to_int64(),
    version: 1L,
    deleted: false,
    created_at,
    updated_at: created_at,
    wiki: false,
    post_type: 1L,
  }
  match repo.insert(@gen.post_model(), row) {
    Some(id) => id
    None => raise @record.DecodeFailed(message="seed could not create a post")
  }
}

///|
/// Creates a topic with its opening post and replies. `posts` holds
/// `(author id, raw markdown, created_at micros)`.
async fn publish_topic(
  repo : @repo.Repo,
  title~ : String,
  slug~ : String,
  category_id~ : Int64,
  user_id~ : Int64,
  pinned~ : Bool,
  views~ : Int64,
  tags~ : Array[String],
  posts~ : Array[(Int64, String, Int64)],
) -> PublishedTopic raise @record.DbError {
  let post_ids : Array[Int64] = []
  let mut post_number = 0L
  let mut last_at = 0L
  let created_at = match posts {
    [(_, _, value), ..] => value
    [] => 0L
  }
  for entry in posts {
    let (_, _, at) = entry
    post_number = post_number + 1L
    last_at = at
  }
  let excerpt = match posts {
    [(_, raw, _), ..] => @core.truncate(@markdown.plain_text(raw), 180)
    [] => ""
  }
  let topic : @gen.Topic = {
    id: 0L,
    title,
    slug,
    category_id,
    user_id,
    posts_count: posts.length().to_int64(),
    reply_count: (posts.length() - 1).to_int64(),
    like_count: 0L,
    views,
    highest_post_number: post_number,
    last_posted_at: last_at,
    created_at,
    updated_at: last_at,
    pinned,
    closed: false,
    archived: false,
    deleted: false,
    excerpt,
    archetype: "regular",
    slow_mode_seconds: 0L,
    split_from_topic_id: 0L,
    accepted_post_id: 0L,
    pinned_globally: pinned,
  }
  let topic_id = match repo.insert(@gen.topic_model(), topic) {
    Some(id) => id
    None => raise @record.DecodeFailed(message="seed could not create a topic")
  }
  let mut number = 0L
  for entry in posts {
    let (author_id, raw, at) = entry
    number = number + 1L
    post_ids.push(
      insert_post(
        repo,
        topic_id~,
        user_id=author_id,
        post_number=number,
        raw~,
        reply_to=0L,
        created_at=at,
      ),
    )
  }
  let stored : @gen.Topic = { ..topic, id: topic_id, }
  for name in tags {
    attach_tag(repo, stored, name)
  }
  { topic_id, post_ids, }
}

///|
async fn grant_like(
  repo : @repo.Repo,
  post_id : Int64,
  user_id : Int64,
  created_at : Int64,
) -> Unit raise @record.DbError {
  let action : @gen.PostAction = {
    id: 0L,
    post_id,
    user_id,
    action_type: "like",
    created_at,
  }
  match repo.insert(@gen.post_action_model(), action) {
    Some(_) => ()
    None => ()
  }
}

///|
async fn notify(
  repo : @repo.Repo,
  user_id : Int64,
  notification_type : String,
  topic_id : Int64,
  post_id : Int64,
  actor_id : Int64,
  read : Bool,
  created_at : Int64,
) -> Unit raise @record.DbError {
  let row : @gen.Notification = {
    id: 0L,
    user_id,
    notification_type,
    topic_id,
    post_id,
    actor_id,
    read,
    created_at,
  }
  match repo.insert(@gen.notification_model(), row) {
    Some(_) => ()
    None => ()
  }
}

///|
/// Number of accounts, used to tell whether a production deployment still needs
/// its bootstrap administrator.
pub async fn Forum::user_count(self : Forum) -> Int64 raise @record.DbError {
  self.repo.count(@gen.user_model())
}

///|
/// Creates the single administrator of a deployment that never seeds the demo
/// fixtures, the equivalent of Discourse's `rake admin:create`.
pub async fn Forum::create_admin(
  self : Forum,
  username~ : String,
  email~ : String,
  name~ : String,
  password_hash~ : String,
  now_micros~ : Int64,
) -> Int64 raise @record.DbError {
  insert_user(
    self.repo,
    username~,
    email~,
    name~,
    password_hash~,
    admin=true,
    moderator=true,
    created_at=now_micros,
  )
}

///|
/// Populates an empty forum with categories, accounts, topics and replies.
/// Returns `false` when the database already has users.
pub async fn Forum::seed(
  self : Forum,
  password_hash~ : String,
  now_micros~ : Int64,
) -> Bool raise @record.DbError {
  let repo = self.repo
  if repo.count(@gen.user_model()) > 0L {
    return false
  }
  let day = 86400000000L
  let hour = 3600000000L
  let admin_id = insert_user(
    repo,
    username="admin",
    email="admin@forum.local",
    name="Ada Admin",
    password_hash~,
    admin=true,
    moderator=true,
    created_at=now_micros - 30L * day,
  )
  let ruby_id = insert_user(
    repo,
    username="ruby",
    email="ruby@forum.local",
    name="Ruby Rivers",
    password_hash~,
    admin=false,
    moderator=true,
    created_at=now_micros - 20L * day,
  )
  let moon_id = insert_user(
    repo,
    username="moon",
    email="moon@forum.local",
    name="Moon Moon",
    password_hash~,
    admin=false,
    moderator=false,
    created_at=now_micros - 10L * day,
  )
  let announcements = insert_category(
    repo,
    name="Announcements",
    slug="announcements",
    color="e45735",
    description="Official news about this community.",
    position=0L,
    created_at=now_micros - 30L * day,
  )
  let general = insert_category(
    repo,
    name="General",
    slug="general",
    color="0088cc",
    description="Anything that does not fit anywhere else.",
    position=1L,
    created_at=now_micros - 30L * day,
  )
  let feedback = insert_category(
    repo,
    name="Feedback",
    slug="feedback",
    color="25AAE2",
    description="Ideas and bug reports about the forum itself.",
    position=2L,
    created_at=now_micros - 30L * day,
  )
  let showcase = insert_category(
    repo,
    name="Showcase",
    slug="showcase",
    color="F1592A",
    description="Projects built with MoonBit and MoonLite.",
    position=3L,
    created_at=now_micros - 30L * day,
  )
  let messages = insert_category(
    repo,
    name="Messages",
    slug="messages",
    color="6B7280",
    description="Private message container (hidden).",
    position=99L,
    created_at=now_micros - 30L * day,
  )
  ignore(messages)
  let welcome = publish_topic(
    repo,
    title="Welcome to the MoonLite forum",
    slug="welcome-to-the-moonlite-forum",
    category_id=announcements,
    user_id=admin_id,
    pinned=true,
    views=184L,
    tags=["welcome"],
    posts=[
      (
        admin_id,
        "Welcome! This is a small community forum built with the MoonLite framework for MoonBit.\n\n- **Be kind.** Assume good faith.\n- **Search first.** Your question may already have an answer.\n- **Pick the right category** and add tags so others can find your topic.\n\nPosts support `Markdown`, so **bold**, *italics*, lists and links all work:\n\n```moonbit\nfn main {\n  println(\"hello, forum\")\n}\n```",
        now_micros - 9L * day,
      ),
      (
        ruby_id,
        "Happy to be here. The category colours and read tracking already feel much nicer than the tools we migrated from.",
        now_micros - 9L * day + 2L * hour,
      ),
      (
        moon_id,
        "Thanks for setting this up! [Discourse](https://www.discourse.org) has been the reference for the design.",
        now_micros - 9L * day + 5L * hour,
      ),
    ],
  )
  let architecture = publish_topic(
    repo,
    title="How do you structure a MoonLite app?",
    slug="how-do-you-structure-a-moonlite-app",
    category_id=general,
    user_id=ruby_id,
    pinned=false,
    views=96L,
    tags=["moonbit", "architecture"],
    posts=[
      (
        ruby_id,
        "I am starting a new project and I wonder how you split controllers, models and views.\n\nMy current layout:\n\n1. `app/model` for rows and `ModelDef`s\n2. `app/server` for actions and views\n3. `app/db` for migrations and seeding\n\nIs there anything you would change?",
        now_micros - 6L * day,
      ),
      (
        admin_id,
        "That layout is the one the generator emits, and it scales well. Two additions worth making early:\n\n- keep **policies** next to the actions that use them\n- put every write behind a `Repo::transaction` once a request touches more than one table\n\nA reply with `> quoted text` helps when threads get long.",
        now_micros - 6L * day + 3L * hour,
      ),
      (
        moon_id,
        "I would also add a `tests/` package that drives the real router with `TestClient`; it caught three regressions for me last week.",
        now_micros - 5L * day,
      ),
    ],
  )
  let _ = publish_topic(
    repo,
    title="Show us your best keyboard shortcuts",
    slug="show-us-your-best-keyboard-shortcuts",
    category_id=general,
    user_id=moon_id,
    pinned=false,
    views=41L,
    tags=["chat"],
    posts=[
      (
        moon_id,
        "I will start: `Ctrl+R` to rebuild, `Ctrl+T` to run the test suite and `Ctrl+K` to jump to a topic. What are yours?",
        now_micros - 3L * day,
      ),
      (
        ruby_id,
        "`g c` for a category, `g u` for my profile. Muscle memory from the old forum.",
        now_micros - 3L * day + hour,
      ),
    ],
  )
  let _ = publish_topic(
    repo,
    title="Dark mode contrast on the topic list",
    slug="dark-mode-contrast-on-the-topic-list",
    category_id=feedback,
    user_id=ruby_id,
    pinned=false,
    views=27L,
    tags=["design", "accessibility"],
    posts=[
      (
        ruby_id,
        "The unread badge is a little low contrast against the dark background. Could we darken the shadow or use a brighter accent?",
        now_micros - 2L * day,
      ),
      (
        admin_id,
        "Agreed, the accent moved from `#0088cc` to `#4aa3df`. Thank you for the report.",
        now_micros - 2L * day + 4L * hour,
      ),
    ],
  )
  let _ = publish_topic(
    repo,
    title="Showcase: a tiny RSS reader in MoonBit",
    slug="showcase-a-tiny-rss-reader-in-moonbit",
    category_id=showcase,
    user_id=moon_id,
    pinned=false,
    views=63L,
    tags=["showcase", "moonbit"],
    posts=[
      (
        moon_id,
        "I wrote a 400 line RSS reader that renders through a MoonLite island.\n\nIt stores feeds in SQLite, refreshes every ten minutes and keeps the last 50 items per feed. Source is on my profile.",
        now_micros - day,
      ),
      (
        admin_id,
        "Love it. Cross posting this to the **Announcements** category.",
        now_micros - day + 2L * hour,
      ),
    ],
  )
  grant_like(repo, welcome.post_ids[0], ruby_id, now_micros - 9L * day + hour)
  grant_like(repo, welcome.post_ids[0], moon_id, now_micros - 9L * day + 2L * hour)
  grant_like(repo, architecture.post_ids[0], admin_id, now_micros - 6L * day + hour)
  grant_like(repo, architecture.post_ids[1], moon_id, now_micros - 5L * day + hour)
  grant_like(repo, architecture.post_ids[2], ruby_id, now_micros - 4L * day)
  notify(
    repo,
    admin_id,
    "replied",
    architecture.topic_id,
    architecture.post_ids[1],
    ruby_id,
    false,
    now_micros - 6L * day + 3L * hour,
  )
  notify(
    repo,
    admin_id,
    "liked",
    architecture.topic_id,
    architecture.post_ids[1],
    moon_id,
    false,
    now_micros - 5L * day + hour,
  )
  notify(
    repo,
    ruby_id,
    "liked",
    architecture.topic_id,
    architecture.post_ids[0],
    admin_id,
    true,
    now_micros - 6L * day + hour,
  )
  let team_id = repo.insert(
    @gen.group_model(),
    {
      id: 0L,
      name: "Community Team",
      slug: "community-team",
      color: "E45735",
      bio: "Keeps the forum welcoming, on topic and tidy.",
      visibility: 2L,
      member_count: 0L,
      created_at: now_micros,
    },
  ).unwrap_or(0L)
  let designers_id = repo.insert(
    @gen.group_model(),
    {
      id: 0L,
      name: "Designers",
      slug: "designers",
      color: "0088CC",
      bio: "Interface, accessibility and visual design talks.",
      visibility: 0L,
      member_count: 0L,
      created_at: now_micros,
    },
  ).unwrap_or(0L)
  let readers_id = repo.insert(
    @gen.group_model(),
    {
      id: 0L,
      name: "Readers",
      slug: "readers",
      color: "25AA55",
      bio: "People who follow along and like good posts.",
      visibility: 0L,
      member_count: 0L,
      created_at: now_micros,
    },
  ).unwrap_or(0L)
  let memberships : Array[(Int64, Int64)] = [
    (team_id, admin_id),
    (team_id, ruby_id),
    (designers_id, moon_id),
    (readers_id, admin_id),
    (readers_id, ruby_id),
    (readers_id, moon_id),
  ]
  for membership in memberships {
    let (group_id, user_id) = membership
    if group_id > 0L {
      ignore(
        repo.insert(
          @gen.group_member_model(),
          {
            id: 0L,
            group_id,
            user_id,
            created_at: now_micros,
          },
        ),
      )
    }
  }
  let badge_specs : Array[(String, String, String, String, Int64)] = [
    ("Welcome", "welcome", "Joined the community.", "sparkles", 3L),
    ("First Post", "first_post", "Wrote a first topic or reply.", "pencil", 3L),
    ("Appreciated", "appreciated", "Received ten likes.", "heart", 2L),
    ("Regular", "regular", "Reached trust level 2.", "calendar", 2L),
    ("Leader", "leader", "Reached trust level 3.", "crown", 1L),
  ]
  let badge_ids : Map[String, Int64] = Map([])
  for spec in badge_specs {
    let (name, slug, description, icon, badge_type) = spec
    let id = repo.insert(
      @gen.badge_model(),
      {
        id: 0L,
        name,
        slug,
        description,
        icon,
        color: "E45735",
        badge_type,
        created_at: now_micros,
      },
    ).unwrap_or(0L)
    badge_ids[slug] = id
  }
  let buddy : Array[(String, Int64)] = [
    ("welcome", admin_id),
    ("welcome", ruby_id),
    ("welcome", moon_id),
    ("first_post", admin_id),
    ("first_post", ruby_id),
    ("first_post", moon_id),
    ("appreciated", ruby_id),
    ("regular", ruby_id),
    ("leader", admin_id),
  ]
  for grant in buddy {
    let (slug, user_id) = grant
    let badge_id = badge_ids.get(slug).unwrap_or(0L)
    if badge_id > 0L {
      ignore(
        repo.insert(
          @gen.user_badge_model(),
          {
            id: 0L,
            badge_id,
            user_id,
            granted_at: now_micros,
          },
        ),
      )
    }
  }
  self.recount()
  true
}
