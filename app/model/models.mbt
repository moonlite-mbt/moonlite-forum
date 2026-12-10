//! Row structs, model definitions and typed columns come from the generated
//! `gen/schema.mbt` module. This package re-exports the generated symbols so
//! controllers keep using `@model.*`, and adds the associations that schema
//! codegen cannot infer from SQL.

// Generated row types.
pub type ApiKey = @gen.ApiKey
pub type Badge = @gen.Badge
pub type Category = @gen.Category
pub type CategoryGroup = @gen.CategoryGroup
pub type CategoryModerator = @gen.CategoryModerator
pub type Draft = @gen.Draft
pub type EmailLog = @gen.EmailLog
pub type EmailToken = @gen.EmailToken
pub type Flag = @gen.Flag
pub type Group = @gen.Group
pub type GroupMember = @gen.GroupMember
pub type Invite = @gen.Invite
pub type MutedUser = @gen.MutedUser
pub type Notification = @gen.Notification
pub type Post = @gen.Post
pub type PostAction = @gen.PostAction
pub type PostRevision = @gen.PostRevision
pub type Reviewable = @gen.Reviewable
pub type StaffLog = @gen.StaffLog
pub type Tag = @gen.Tag
pub type Topic = @gen.Topic
pub type TopicUser = @gen.TopicUser
pub type Upload = @gen.Upload
pub type User = @gen.User
pub type UserBadge = @gen.UserBadge
pub type WatchedWord = @gen.WatchedWord

// Generated model definitions.
pub fn api_key_model() -> @repo.ModelDef[ApiKey] {
  @gen.api_key_model()
}
pub fn badge_model() -> @repo.ModelDef[Badge] {
  @gen.badge_model()
}
pub fn category_model() -> @repo.ModelDef[Category] {
  @gen.category_model()
}
pub fn category_group_model() -> @repo.ModelDef[CategoryGroup] {
  @gen.category_group_model()
}
pub fn category_moderator_model() -> @repo.ModelDef[CategoryModerator] {
  @gen.category_moderator_model()
}
pub fn draft_model() -> @repo.ModelDef[Draft] {
  @gen.draft_model()
}
pub fn email_log_model() -> @repo.ModelDef[EmailLog] {
  @gen.email_log_model()
}
pub fn email_token_model() -> @repo.ModelDef[EmailToken] {
  @gen.email_token_model()
}
pub fn flag_model() -> @repo.ModelDef[Flag] {
  @gen.flag_model()
}
pub fn group_model() -> @repo.ModelDef[Group] {
  @gen.group_model()
}
pub fn group_member_model() -> @repo.ModelDef[GroupMember] {
  @gen.group_member_model()
}
pub fn invite_model() -> @repo.ModelDef[Invite] {
  @gen.invite_model()
}
pub fn muted_user_model() -> @repo.ModelDef[MutedUser] {
  @gen.muted_user_model()
}
pub fn notification_model() -> @repo.ModelDef[Notification] {
  @gen.notification_model()
}
pub fn post_model() -> @repo.ModelDef[Post] {
  @gen.post_model()
}
pub fn post_action_model() -> @repo.ModelDef[PostAction] {
  @gen.post_action_model()
}
pub fn post_revision_model() -> @repo.ModelDef[PostRevision] {
  @gen.post_revision_model()
}
pub fn reviewable_model() -> @repo.ModelDef[Reviewable] {
  @gen.reviewable_model()
}
pub fn staff_log_model() -> @repo.ModelDef[StaffLog] {
  @gen.staff_log_model()
}
pub fn tag_model() -> @repo.ModelDef[Tag] {
  @gen.tag_model()
}
pub fn topic_model() -> @repo.ModelDef[Topic] {
  @gen.topic_model()
}
pub fn topic_user_model() -> @repo.ModelDef[TopicUser] {
  @gen.topic_user_model()
}
pub fn upload_model() -> @repo.ModelDef[Upload] {
  @gen.upload_model()
}
pub fn user_model() -> @repo.ModelDef[User] {
  @gen.user_model()
}
pub fn user_badge_model() -> @repo.ModelDef[UserBadge] {
  @gen.user_badge_model()
}
pub fn watched_word_model() -> @repo.ModelDef[WatchedWord] {
  @gen.watched_word_model()
}

pub let user_username : @repo.Column[User, String] = @gen.user_username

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
      { value: row[0].as_int().unwrap_or(0L) }
    },
    fn(value) { @record.Int64(value.value) },
    fn(_value) { [] },
    fn(_value) { [] },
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
pub fn notification_actor() -> @repo.BelongsTo[Notification, User] {
  @repo.belongs_to(
    user_model(),
    foreign_key="actor_id",
    owner_key=fn(owner) { @record.Int64(owner.id) },
    child_key=fn(child) { @record.Int64(child.actor_id) },
  )
}

///|
pub fn group_members_users() -> @repo.BelongsTo[GroupMember, User] {
  @repo.belongs_to(
    user_model(),
    foreign_key="user_id",
    owner_key=fn(owner) { @record.Int64(owner.id) },
    child_key=fn(child) { @record.Int64(child.user_id) },
  )
}

///|
pub fn user_groups() -> @repo.ManyToMany[User, Group] {
  @repo.many_to_many(
    group_model(),
    join_table="group_members",
    parent_column="user_id",
    child_column="group_id",
    parent_key=fn(parent) { @record.Int64(parent.id) },
    child_key=fn(child) { @record.Int64(child.id) },
  )
}

///|
pub fn user_badges_many() -> @repo.ManyToMany[User, Badge] {
  @repo.many_to_many(
    badge_model(),
    join_table="user_badges",
    parent_column="user_id",
    child_column="badge_id",
    parent_key=fn(parent) { @record.Int64(parent.id) },
    child_key=fn(child) { @record.Int64(child.id) },
  )
}
