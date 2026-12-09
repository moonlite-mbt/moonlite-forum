//! Rows, typed columns and repository model definitions for the forum.
//!
//! Every model follows the shape `moonlite generate` emits: a plain struct, a
//! `ModelDef` that decodes a row and knows how to insert and update it, and a
//! handful of associations for preloading.

///|
fn text_of(row : Array[@record.SqlValue], index : Int) -> String {
  row[index].as_text().unwrap_or("")
}

///|
fn int_of(row : Array[@record.SqlValue], index : Int) -> Int64 {
  row[index].as_int().unwrap_or(0L)
}

///|
fn bool_of(row : Array[@record.SqlValue], index : Int) -> Bool {
  row[index].as_bool().unwrap_or(false)
}

///|
#derive(Eq, Debug)
pub(all) struct User {
  id : Int64
  username : String
  email : String
  name : String
  password_hash : String
  bio : String
  location : String
  website : String
  admin : Bool
  moderator : Bool
  trust_level : Int64
  topic_count : Int64
  post_count : Int64
  likes_given : Int64
  likes_received : Int64
  email_level : Int64
  notification_prefs : String
  created_at : Int64
  last_seen_at : Int64
  silenced_until : Int64
  suspended_until : Int64
}

///|
pub fn user_model() -> @repo.ModelDef[User] {
  @repo.ModelDef::new(
    "users",
    "id",
    [
      "id",
      "username",
      "email",
      "name",
      "password_hash",
      "bio",
      "location",
      "website",
      "admin",
      "moderator",
      "trust_level",
      "topic_count",
      "post_count",
      "likes_given",
      "likes_received",
      "email_level",
      "notification_prefs",
      "created_at",
      "last_seen_at",
      "silenced_until",
      "suspended_until",
    ],
    fn(row) raise @record.DbError {
      if row.length() < 21 {
        raise @record.DecodeFailed(message="users row has fewer than 19 columns")
      }
      {
        id: int_of(row, 0),
        username: text_of(row, 1),
        email: text_of(row, 2),
        name: text_of(row, 3),
        password_hash: text_of(row, 4),
        bio: text_of(row, 5),
        location: text_of(row, 6),
        website: text_of(row, 7),
        admin: bool_of(row, 8),
        moderator: bool_of(row, 9),
        trust_level: int_of(row, 10),
        topic_count: int_of(row, 11),
        post_count: int_of(row, 12),
        likes_given: int_of(row, 13),
        likes_received: int_of(row, 14),
        email_level: int_of(row, 15),
        notification_prefs: text_of(row, 16),
        created_at: int_of(row, 17),
        last_seen_at: int_of(row, 18),
        silenced_until: int_of(row, 19),
        suspended_until: int_of(row, 20),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("username", @record.Text(value.username)),
        ("email", @record.Text(value.email)),
        ("name", @record.Text(value.name)),
        ("password_hash", @record.Text(value.password_hash)),
        ("bio", @record.Text(value.bio)),
        ("location", @record.Text(value.location)),
        ("website", @record.Text(value.website)),
        ("admin", @record.Bool(value.admin)),
        ("moderator", @record.Bool(value.moderator)),
        ("trust_level", @record.Int64(value.trust_level)),
        ("topic_count", @record.Int64(value.topic_count)),
        ("post_count", @record.Int64(value.post_count)),
        ("likes_given", @record.Int64(value.likes_given)),
        ("likes_received", @record.Int64(value.likes_received)),
        ("email_level", @record.Int64(value.email_level)),
        ("notification_prefs", @record.Text(value.notification_prefs)),
        ("created_at", @record.TimestampUtc(value.created_at)),
        ("last_seen_at", @record.TimestampUtc(value.last_seen_at)),
        ("silenced_until", @record.Int64(value.silenced_until)),
        ("suspended_until", @record.Int64(value.suspended_until)),
      ]
    },
    fn(value) {
      [
        ("username", @record.Text(value.username)),
        ("email", @record.Text(value.email)),
        ("name", @record.Text(value.name)),
        ("password_hash", @record.Text(value.password_hash)),
        ("bio", @record.Text(value.bio)),
        ("location", @record.Text(value.location)),
        ("website", @record.Text(value.website)),
        ("admin", @record.Bool(value.admin)),
        ("moderator", @record.Bool(value.moderator)),
        ("trust_level", @record.Int64(value.trust_level)),
        ("topic_count", @record.Int64(value.topic_count)),
        ("post_count", @record.Int64(value.post_count)),
        ("likes_given", @record.Int64(value.likes_given)),
        ("likes_received", @record.Int64(value.likes_received)),
        ("email_level", @record.Int64(value.email_level)),
        ("notification_prefs", @record.Text(value.notification_prefs)),
        ("created_at", @record.TimestampUtc(value.created_at)),
        ("last_seen_at", @record.TimestampUtc(value.last_seen_at)),
        ("silenced_until", @record.Int64(value.silenced_until)),
        ("suspended_until", @record.Int64(value.suspended_until)),
      ]
    },
  )
}

///|
pub let user_username : @repo.Column[User, String] = @repo.Column::new(
  "users",
  "username",
)

///|
pub let user_email : @repo.Column[User, String] = @repo.Column::new(
  "users",
  "email",
)

///|
#derive(Eq, Debug)
pub(all) struct Category {
  id : Int64
  name : String
  slug : String
  color : String
  description : String
  position : Int64
  topic_count : Int64
  post_count : Int64
  created_at : Int64
  parent_id : Int64
}

///|
pub fn category_model() -> @repo.ModelDef[Category] {
  @repo.ModelDef::new(
    "categories",
    "id",
    [
      "id",
      "name",
      "slug",
      "color",
      "description",
      "position",
      "topic_count",
      "post_count",
      "created_at",
      "parent_id",
    ],
    fn(row) raise @record.DbError {
      if row.length() < 10 {
        raise @record.DecodeFailed(
          message="categories row has fewer than 10 columns",
        )
      }
      {
        id: int_of(row, 0),
        name: text_of(row, 1),
        slug: text_of(row, 2),
        color: text_of(row, 3),
        description: text_of(row, 4),
        position: int_of(row, 5),
        topic_count: int_of(row, 6),
        post_count: int_of(row, 7),
        created_at: int_of(row, 8),
        parent_id: int_of(row, 9),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("name", @record.Text(value.name)),
        ("slug", @record.Text(value.slug)),
        ("color", @record.Text(value.color)),
        ("description", @record.Text(value.description)),
        ("position", @record.Int64(value.position)),
        ("topic_count", @record.Int64(value.topic_count)),
        ("post_count", @record.Int64(value.post_count)),
        ("created_at", @record.TimestampUtc(value.created_at)),
        ("parent_id", @record.Int64(value.parent_id)),
      ]
    },
    fn(value) {
      [
        ("name", @record.Text(value.name)),
        ("slug", @record.Text(value.slug)),
        ("color", @record.Text(value.color)),
        ("description", @record.Text(value.description)),
        ("position", @record.Int64(value.position)),
        ("topic_count", @record.Int64(value.topic_count)),
        ("post_count", @record.Int64(value.post_count)),
        ("created_at", @record.TimestampUtc(value.created_at)),
        ("parent_id", @record.Int64(value.parent_id)),
      ]
    },
  )
}

///|
pub let category_slug : @repo.Column[Category, String] = @repo.Column::new(
  "categories",
  "slug",
)

///|
#derive(Eq, Debug)
pub(all) struct Topic {
  id : Int64
  title : String
  slug : String
  category_id : Int64
  user_id : Int64
  posts_count : Int64
  reply_count : Int64
  like_count : Int64
  views : Int64
  highest_post_number : Int64
  last_posted_at : Int64
  created_at : Int64
  updated_at : Int64
  pinned : Bool
  closed : Bool
  archived : Bool
  deleted : Bool
  excerpt : String
  archetype : String
  slow_mode_seconds : Int64
}

///|
pub fn topic_model() -> @repo.ModelDef[Topic] {
  @repo.ModelDef::new(
    "topics",
    "id",
    [
      "id",
      "title",
      "slug",
      "category_id",
      "user_id",
      "posts_count",
      "reply_count",
      "like_count",
      "views",
      "highest_post_number",
      "last_posted_at",
      "created_at",
      "updated_at",
      "pinned",
      "closed",
      "archived",
      "deleted",
      "excerpt",
      "archetype",
      "slow_mode_seconds",
    ],
    fn(row) raise @record.DbError {
      if row.length() < 20 {
        raise @record.DecodeFailed(message="topics row has fewer than 20 columns")
      }
      {
        id: int_of(row, 0),
        title: text_of(row, 1),
        slug: text_of(row, 2),
        category_id: int_of(row, 3),
        user_id: int_of(row, 4),
        posts_count: int_of(row, 5),
        reply_count: int_of(row, 6),
        like_count: int_of(row, 7),
        views: int_of(row, 8),
        highest_post_number: int_of(row, 9),
        last_posted_at: int_of(row, 10),
        created_at: int_of(row, 11),
        updated_at: int_of(row, 12),
        pinned: bool_of(row, 13),
        closed: bool_of(row, 14),
        archived: bool_of(row, 15),
        deleted: bool_of(row, 16),
        excerpt: text_of(row, 17),
        archetype: text_of(row, 18),
        slow_mode_seconds: int_of(row, 19),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("title", @record.Text(value.title)),
        ("slug", @record.Text(value.slug)),
        ("category_id", @record.Int64(value.category_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("posts_count", @record.Int64(value.posts_count)),
        ("reply_count", @record.Int64(value.reply_count)),
        ("like_count", @record.Int64(value.like_count)),
        ("views", @record.Int64(value.views)),
        ("highest_post_number", @record.Int64(value.highest_post_number)),
        ("last_posted_at", @record.TimestampUtc(value.last_posted_at)),
        ("created_at", @record.TimestampUtc(value.created_at)),
        ("updated_at", @record.TimestampUtc(value.updated_at)),
        ("pinned", @record.Bool(value.pinned)),
        ("closed", @record.Bool(value.closed)),
        ("archived", @record.Bool(value.archived)),
        ("deleted", @record.Bool(value.deleted)),
        ("excerpt", @record.Text(value.excerpt)),
        ("archetype", @record.Text(value.archetype)),
        ("slow_mode_seconds", @record.Int64(value.slow_mode_seconds)),
      ]
    },
    fn(value) {
      [
        ("title", @record.Text(value.title)),
        ("slug", @record.Text(value.slug)),
        ("category_id", @record.Int64(value.category_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("posts_count", @record.Int64(value.posts_count)),
        ("reply_count", @record.Int64(value.reply_count)),
        ("like_count", @record.Int64(value.like_count)),
        ("views", @record.Int64(value.views)),
        ("highest_post_number", @record.Int64(value.highest_post_number)),
        ("last_posted_at", @record.TimestampUtc(value.last_posted_at)),
        ("created_at", @record.TimestampUtc(value.created_at)),
        ("updated_at", @record.TimestampUtc(value.updated_at)),
        ("pinned", @record.Bool(value.pinned)),
        ("closed", @record.Bool(value.closed)),
        ("archived", @record.Bool(value.archived)),
        ("deleted", @record.Bool(value.deleted)),
        ("excerpt", @record.Text(value.excerpt)),
        ("archetype", @record.Text(value.archetype)),
        ("slow_mode_seconds", @record.Int64(value.slow_mode_seconds)),
      ]
    },
  )
}

///|
pub let topic_category : @repo.Column[Topic, Int64] = @repo.Column::new(
  "topics",
  "category_id",
)

///|
pub let topic_deleted : @repo.Column[Topic, Bool] = @repo.Column::new(
  "topics",
  "deleted",
)

///|
#derive(Eq, Debug)
pub(all) struct Post {
  id : Int64
  topic_id : Int64
  user_id : Int64
  post_number : Int64
  raw : String
  cooked : String
  reply_to_post_number : Int64
  like_count : Int64
  reads : Int64
  word_count : Int64
  version : Int64
  deleted : Bool
  created_at : Int64
  updated_at : Int64
}

///|
pub fn post_model() -> @repo.ModelDef[Post] {
  @repo.ModelDef::new(
    "posts",
    "id",
    [
      "id",
      "topic_id",
      "user_id",
      "post_number",
      "raw",
      "cooked",
      "reply_to_post_number",
      "like_count",
      "reads",
      "word_count",
      "version",
      "deleted",
      "created_at",
      "updated_at",
    ],
    fn(row) raise @record.DbError {
      if row.length() < 14 {
        raise @record.DecodeFailed(message="posts row has fewer than 14 columns")
      }
      {
        id: int_of(row, 0),
        topic_id: int_of(row, 1),
        user_id: int_of(row, 2),
        post_number: int_of(row, 3),
        raw: text_of(row, 4),
        cooked: text_of(row, 5),
        reply_to_post_number: int_of(row, 6),
        like_count: int_of(row, 7),
        reads: int_of(row, 8),
        word_count: int_of(row, 9),
        version: int_of(row, 10),
        deleted: bool_of(row, 11),
        created_at: int_of(row, 12),
        updated_at: int_of(row, 13),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("topic_id", @record.Int64(value.topic_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("post_number", @record.Int64(value.post_number)),
        ("raw", @record.Text(value.raw)),
        ("cooked", @record.Text(value.cooked)),
        ("reply_to_post_number", @record.Int64(value.reply_to_post_number)),
        ("like_count", @record.Int64(value.like_count)),
        ("reads", @record.Int64(value.reads)),
        ("word_count", @record.Int64(value.word_count)),
        ("version", @record.Int64(value.version)),
        ("deleted", @record.Bool(value.deleted)),
        ("created_at", @record.TimestampUtc(value.created_at)),
        ("updated_at", @record.TimestampUtc(value.updated_at)),
      ]
    },
    fn(value) {
      [
        ("topic_id", @record.Int64(value.topic_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("post_number", @record.Int64(value.post_number)),
        ("raw", @record.Text(value.raw)),
        ("cooked", @record.Text(value.cooked)),
        ("reply_to_post_number", @record.Int64(value.reply_to_post_number)),
        ("like_count", @record.Int64(value.like_count)),
        ("reads", @record.Int64(value.reads)),
        ("word_count", @record.Int64(value.word_count)),
        ("version", @record.Int64(value.version)),
        ("deleted", @record.Bool(value.deleted)),
        ("created_at", @record.TimestampUtc(value.created_at)),
        ("updated_at", @record.TimestampUtc(value.updated_at)),
      ]
    },
  )
}

///|
pub let post_topic : @repo.Column[Post, Int64] = @repo.Column::new(
  "posts",
  "topic_id",
)

///|
pub let post_deleted : @repo.Column[Post, Bool] = @repo.Column::new(
  "posts",
  "deleted",
)

///|
#derive(Eq, Debug)
pub(all) struct TopicUser {
  id : Int64
  topic_id : Int64
  user_id : Int64
  last_read_post_number : Int64
  notification_level : Int64
  bookmarked : Bool
  created_at : Int64
  updated_at : Int64
}

///|
pub fn topic_user_model() -> @repo.ModelDef[TopicUser] {
  @repo.ModelDef::new(
    "topic_users",
    "id",
    [
      "id",
      "topic_id",
      "user_id",
      "last_read_post_number",
      "notification_level",
      "bookmarked",
      "created_at",
      "updated_at",
    ],
    fn(row) raise @record.DbError {
      if row.length() < 8 {
        raise @record.DecodeFailed(
          message="topic_users row has fewer than 8 columns",
        )
      }
      {
        id: int_of(row, 0),
        topic_id: int_of(row, 1),
        user_id: int_of(row, 2),
        last_read_post_number: int_of(row, 3),
        notification_level: int_of(row, 4),
        bookmarked: bool_of(row, 5),
        created_at: int_of(row, 6),
        updated_at: int_of(row, 7),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("topic_id", @record.Int64(value.topic_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("last_read_post_number", @record.Int64(value.last_read_post_number)),
        ("notification_level", @record.Int64(value.notification_level)),
        ("bookmarked", @record.Bool(value.bookmarked)),
        ("created_at", @record.TimestampUtc(value.created_at)),
        ("updated_at", @record.TimestampUtc(value.updated_at)),
      ]
    },
    fn(value) {
      [
        ("topic_id", @record.Int64(value.topic_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("last_read_post_number", @record.Int64(value.last_read_post_number)),
        ("notification_level", @record.Int64(value.notification_level)),
        ("bookmarked", @record.Bool(value.bookmarked)),
        ("created_at", @record.TimestampUtc(value.created_at)),
        ("updated_at", @record.TimestampUtc(value.updated_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct PostAction {
  id : Int64
  post_id : Int64
  user_id : Int64
  action_type : String
  created_at : Int64
}

///|
pub fn post_action_model() -> @repo.ModelDef[PostAction] {
  @repo.ModelDef::new(
    "post_actions",
    "id",
    ["id", "post_id", "user_id", "action_type", "created_at"],
    fn(row) raise @record.DbError {
      if row.length() < 5 {
        raise @record.DecodeFailed(
          message="post_actions row has fewer than 5 columns",
        )
      }
      {
        id: int_of(row, 0),
        post_id: int_of(row, 1),
        user_id: int_of(row, 2),
        action_type: text_of(row, 3),
        created_at: int_of(row, 4),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("post_id", @record.Int64(value.post_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("action_type", @record.Text(value.action_type)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
    fn(value) {
      [
        ("post_id", @record.Int64(value.post_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("action_type", @record.Text(value.action_type)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct Flag {
  id : Int64
  post_id : Int64
  target_type : String
  target_id : Int64
  user_id : Int64
  reason : String
  message : String
  weight : Int64
  status : String
  handled_by : Int64
  handled_at : Int64
  created_at : Int64
}

///|
pub fn flag_model() -> @repo.ModelDef[Flag] {
  @repo.ModelDef::new(
    "flags",
    "id",
    [
      "id",
      "post_id",
      "target_type",
      "target_id",
      "user_id",
      "reason",
      "message",
      "weight",
      "status",
      "handled_by",
      "handled_at",
      "created_at",
    ],
    fn(row) raise @record.DbError {
      if row.length() < 12 {
        raise @record.DecodeFailed(message="flags row has fewer than 12 columns")
      }
      {
        id: int_of(row, 0),
        post_id: int_of(row, 1),
        target_type: text_of(row, 2),
        target_id: int_of(row, 3),
        user_id: int_of(row, 4),
        reason: text_of(row, 5),
        message: text_of(row, 6),
        weight: int_of(row, 7),
        status: text_of(row, 8),
        handled_by: int_of(row, 9),
        handled_at: int_of(row, 10),
        created_at: int_of(row, 11),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("post_id", @record.Int64(value.post_id)),
        ("target_type", @record.Text(value.target_type)),
        ("target_id", @record.Int64(value.target_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("reason", @record.Text(value.reason)),
        ("message", @record.Text(value.message)),
        ("weight", @record.Int64(value.weight)),
        ("status", @record.Text(value.status)),
        ("handled_by", @record.Int64(value.handled_by)),
        ("handled_at", @record.TimestampUtc(value.handled_at)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
    fn(value) {
      [
        ("post_id", @record.Int64(value.post_id)),
        ("target_type", @record.Text(value.target_type)),
        ("target_id", @record.Int64(value.target_id)),
        ("user_id", @record.Int64(value.user_id)),
        ("reason", @record.Text(value.reason)),
        ("message", @record.Text(value.message)),
        ("weight", @record.Int64(value.weight)),
        ("status", @record.Text(value.status)),
        ("handled_by", @record.Int64(value.handled_by)),
        ("handled_at", @record.TimestampUtc(value.handled_at)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct WatchedWord {
  id : Int64
  word : String
  action : String
  replacement : String
  enabled : Bool
  created_at : Int64
}

///|
pub fn watched_word_model() -> @repo.ModelDef[WatchedWord] {
  @repo.ModelDef::new(
    "watched_words",
    "id",
    ["id", "word", "action", "replacement", "enabled", "created_at"],
    fn(row) raise @record.DbError {
      if row.length() < 6 {
        raise @record.DecodeFailed(message="watched_words row has fewer than 6 columns")
      }
      {
        id: int_of(row, 0),
        word: text_of(row, 1),
        action: text_of(row, 2),
        replacement: text_of(row, 3),
        enabled: bool_of(row, 4),
        created_at: int_of(row, 5),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("word", @record.Text(value.word)),
        ("action", @record.Text(value.action)),
        ("replacement", @record.Text(value.replacement)),
        ("enabled", @record.Bool(value.enabled)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
    fn(value) {
      [
        ("word", @record.Text(value.word)),
        ("action", @record.Text(value.action)),
        ("replacement", @record.Text(value.replacement)),
        ("enabled", @record.Bool(value.enabled)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct Reviewable {
  id : Int64
  target_type : String
  target_id : Int64
  flag_id : Int64
  reason : String
  score : Int64
  status : String
  claimed_by : Int64
  handled_by : Int64
  handled_at : Int64
  created_at : Int64
}

///|
pub fn reviewable_model() -> @repo.ModelDef[Reviewable] {
  @repo.ModelDef::new(
    "reviewables",
    "id",
    [
      "id",
      "target_type",
      "target_id",
      "flag_id",
      "reason",
      "score",
      "status",
      "claimed_by",
      "handled_by",
      "handled_at",
      "created_at",
    ],
    fn(row) raise @record.DbError {
      if row.length() < 11 {
        raise @record.DecodeFailed(message="reviewables row has fewer than 11 columns")
      }
      {
        id: int_of(row, 0),
        target_type: text_of(row, 1),
        target_id: int_of(row, 2),
        flag_id: int_of(row, 3),
        reason: text_of(row, 4),
        score: int_of(row, 5),
        status: text_of(row, 6),
        claimed_by: int_of(row, 7),
        handled_by: int_of(row, 8),
        handled_at: int_of(row, 9),
        created_at: int_of(row, 10),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("target_type", @record.Text(value.target_type)),
        ("target_id", @record.Int64(value.target_id)),
        ("flag_id", @record.Int64(value.flag_id)),
        ("reason", @record.Text(value.reason)),
        ("score", @record.Int64(value.score)),
        ("status", @record.Text(value.status)),
        ("claimed_by", @record.Int64(value.claimed_by)),
        ("handled_by", @record.Int64(value.handled_by)),
        ("handled_at", @record.TimestampUtc(value.handled_at)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
    fn(value) {
      [
        ("target_type", @record.Text(value.target_type)),
        ("target_id", @record.Int64(value.target_id)),
        ("flag_id", @record.Int64(value.flag_id)),
        ("reason", @record.Text(value.reason)),
        ("score", @record.Int64(value.score)),
        ("status", @record.Text(value.status)),
        ("claimed_by", @record.Int64(value.claimed_by)),
        ("handled_by", @record.Int64(value.handled_by)),
        ("handled_at", @record.TimestampUtc(value.handled_at)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct Notification {
  id : Int64
  user_id : Int64
  notification_type : String
  topic_id : Int64
  post_id : Int64
  actor_id : Int64
  read : Bool
  created_at : Int64
}

///|
pub fn notification_model() -> @repo.ModelDef[Notification] {
  @repo.ModelDef::new(
    "notifications",
    "id",
    [
      "id",
      "user_id",
      "notification_type",
      "topic_id",
      "post_id",
      "actor_id",
      "read",
      "created_at",
    ],
    fn(row) raise @record.DbError {
      if row.length() < 8 {
        raise @record.DecodeFailed(
          message="notifications row has fewer than 8 columns",
        )
      }
      {
        id: int_of(row, 0),
        user_id: int_of(row, 1),
        notification_type: text_of(row, 2),
        topic_id: int_of(row, 3),
        post_id: int_of(row, 4),
        actor_id: int_of(row, 5),
        read: bool_of(row, 6),
        created_at: int_of(row, 7),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("user_id", @record.Int64(value.user_id)),
        ("notification_type", @record.Text(value.notification_type)),
        ("topic_id", @record.Int64(value.topic_id)),
        ("post_id", @record.Int64(value.post_id)),
        ("actor_id", @record.Int64(value.actor_id)),
        ("read", @record.Bool(value.read)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
    fn(value) {
      [
        ("user_id", @record.Int64(value.user_id)),
        ("notification_type", @record.Text(value.notification_type)),
        ("topic_id", @record.Int64(value.topic_id)),
        ("post_id", @record.Int64(value.post_id)),
        ("actor_id", @record.Int64(value.actor_id)),
        ("read", @record.Bool(value.read)),
        ("created_at", @record.TimestampUtc(value.created_at)),
      ]
    },
  )
}

///|
#derive(Eq, Debug)
pub(all) struct Tag {
  id : Int64
  name : String
  topic_count : Int64
}

///|
pub fn tag_model() -> @repo.ModelDef[Tag] {
  @repo.ModelDef::new(
    "tags",
    "id",
    ["id", "name", "topic_count"],
    fn(row) raise @record.DbError {
      if row.length() < 3 {
        raise @record.DecodeFailed(message="tags row has fewer than 3 columns")
      }
      {
        id: int_of(row, 0),
        name: text_of(row, 1),
        topic_count: int_of(row, 2),
      }
    },
    fn(value) { @record.Int64(value.id) },
    fn(value) {
      [
        ("name", @record.Text(value.name)),
        ("topic_count", @record.Int64(value.topic_count)),
      ]
    },
    fn(value) {
      [
        ("name", @record.Text(value.name)),
        ("topic_count", @record.Int64(value.topic_count)),
      ]
    },
  )
}

//! Associations.

///|
pub fn topic_author() -> @repo.BelongsTo[Topic, User] {
  @repo.belongs_to(
    user_model(),
    foreign_key="user_id",
    owner_key=fn(owner) { @record.Int64(owner.id) },
    child_key=fn(child) { @record.Int64(child.user_id) },
  )
}

///|
pub fn topic_category_of() -> @repo.BelongsTo[Topic, Category] {
  @repo.belongs_to(
    category_model(),
    foreign_key="category_id",
    owner_key=fn(owner) { @record.Int64(owner.id) },
    child_key=fn(child) { @record.Int64(child.category_id) },
  )
}

///|
pub fn topic_posts() -> @repo.HasMany[Topic, Post] {
  @repo.has_many(
    post_model(),
    foreign_key="topic_id",
    parent_key=fn(parent) { @record.Int64(parent.id) },
    child_key=fn(child) { @record.Int64(child.topic_id) },
  )
}

///|
pub fn post_author() -> @repo.BelongsTo[Post, User] {
  @repo.belongs_to(
    user_model(),
    foreign_key="user_id",
    owner_key=fn(owner) { @record.Int64(owner.id) },
    child_key=fn(child) { @record.Int64(child.user_id) },
  )
}

///|
pub fn topic_tags() -> @repo.ManyToMany[Topic, Tag] {
  @repo.many_to_many(
    tag_model(),
    join_table="topic_tags",
    parent_column="topic_id",
    child_column="tag_id",
    parent_key=fn(parent) { @record.Int64(parent.id) },
    child_key=fn(child) { @record.Int64(child.id) },
  )
}

///|
/// Single column aggregate row for the raw SQL the forum needs beyond the
/// query builder (unread counts, tag histograms).
#derive(Eq, Debug)
pub(all) struct CountRow {
  value : Int64
}

///|
pub fn count_row_model() -> @repo.ModelDef[CountRow] {
  @repo.ModelDef::new(
    "counts",
    "value",
    ["value"],
    fn(row) raise @record.DbError {
      if row.length() < 1 {
        raise @record.DecodeFailed(message="count row has no columns")
      }
      { value: int_of(row, 0) }
    },
    fn(value) { @record.Int64(value.value) },
    fn(_value) { [] },
    fn(_value) { [] },
  )
}

///|
pub fn notification_actor() -> @repo.BelongsTo[Notification, User] {
  @repo.belongs_to(
    user_model(),
    foreign_key="actor_id",
    owner_key=fn(owner) { @record.Int64(owner.id) },
    child_key=fn(child) { @record.Int64(child.actor_id) },
  )
}
