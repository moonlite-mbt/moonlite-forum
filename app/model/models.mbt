//! Hand-written relations and aggregate rows that schema codegen cannot infer
//! from SQL. Row structs, `Column` constants and `ModelDef`s come from the
//! generated `gen` package, imported here as `@gen`.

///|
/// Single column aggregate row for raw SQL (unread counts, tag histograms).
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
pub fn topic_author() -> @repo.BelongsTo[@gen.Topic, @gen.User] {
  @repo.belongs_to(
    @gen.user_model(),
    foreign_key="user_id",
    owner_key=fn(owner) { @record.Int64(owner.id) },
    child_key=fn(child) { @record.Int64(child.user_id) },
  )
}

///|
pub fn topic_category_of() -> @repo.BelongsTo[@gen.Topic, @gen.Category] {
  @repo.belongs_to(
    @gen.category_model(),
    foreign_key="category_id",
    owner_key=fn(owner) { @record.Int64(owner.id) },
    child_key=fn(child) { @record.Int64(child.category_id) },
  )
}

///|
pub fn topic_posts() -> @repo.HasMany[@gen.Topic, @gen.Post] {
  @repo.has_many(
    @gen.post_model(),
    foreign_key="topic_id",
    parent_key=fn(parent) { @record.Int64(parent.id) },
    child_key=fn(child) { @record.Int64(child.topic_id) },
  )
}

///|
pub fn post_author() -> @repo.BelongsTo[@gen.Post, @gen.User] {
  @repo.belongs_to(
    @gen.user_model(),
    foreign_key="user_id",
    owner_key=fn(owner) { @record.Int64(owner.id) },
    child_key=fn(child) { @record.Int64(child.user_id) },
  )
}

///|
pub fn topic_tags() -> @repo.ManyToMany[@gen.Topic, @gen.Tag] {
  @repo.many_to_many(
    @gen.tag_model(),
    join_table="topic_tags",
    parent_column="topic_id",
    child_column="tag_id",
    parent_key=fn(parent) { @record.Int64(parent.id) },
    child_key=fn(child) { @record.Int64(child.id) },
  )
}

///|
pub fn notification_actor() -> @repo.BelongsTo[@gen.Notification, @gen.User] {
  @repo.belongs_to(
    @gen.user_model(),
    foreign_key="actor_id",
    owner_key=fn(owner) { @record.Int64(owner.id) },
    child_key=fn(child) { @record.Int64(child.actor_id) },
  )
}

///|
pub fn group_members_users() -> @repo.BelongsTo[@gen.GroupMember, @gen.User] {
  @repo.belongs_to(
    @gen.user_model(),
    foreign_key="user_id",
    owner_key=fn(owner) { @record.Int64(owner.id) },
    child_key=fn(child) { @record.Int64(child.user_id) },
  )
}

///|
pub fn user_groups() -> @repo.ManyToMany[@gen.User, @gen.Group] {
  @repo.many_to_many(
    @gen.group_model(),
    join_table="group_members",
    parent_column="user_id",
    child_column="group_id",
    parent_key=fn(parent) { @record.Int64(parent.id) },
    child_key=fn(child) { @record.Int64(child.id) },
  )
}

///|
pub fn user_badges_many() -> @repo.ManyToMany[@gen.User, @gen.Badge] {
  @repo.many_to_many(
    @gen.badge_model(),
    join_table="user_badges",
    parent_column="user_id",
    child_column="badge_id",
    parent_key=fn(parent) { @record.Int64(parent.id) },
    child_key=fn(child) { @record.Int64(child.id) },
  )
}
