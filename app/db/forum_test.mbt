///|
async test "migrations, seed and counters round trip" {
  let dir = ".test_tmp/forum_db_test"
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch { _ => () }
  @fs.mkdir(dir, recursive=true, allow_exist=true) catch {
    err => abort("mkdir: " + @core.error_message(err))
  }
  let forum = @db.Forum::open(
    url="sqlite:" + dir + "/forum.db",
    migrations_dir=Some("db/migrations/sqlite"),
    pool_config=@pool.PoolConfig::new(min_idle=1, max_size=2),
  ) catch {
    err => abort("open: " + @record.DbError::message(err))
  }
  let repo = forum.repo()
  let seeded = forum.seed(
    password_hash="not-a-real-hash",
    now_micros=1764547200000000L,
  ) catch {
    err => abort("seed: " + @record.DbError::message(err))
  }
  if !seeded {
    fail("a fresh database must be seeded")
  }
  let again = forum.seed(
    password_hash="ignored",
    now_micros=1764547200000000L,
  ) catch {
    err => abort("reseed: " + @record.DbError::message(err))
  }
  if again {
    fail("seeding twice must not duplicate the demo data")
  }
  let users = repo.all(@model.user_model()) catch {
    err => abort("users: " + @record.DbError::message(err))
  }
  if users.length() != 3 {
    fail("expected 3 demo users, got " + users.length().to_string())
  }
  let topics = repo.all(@model.topic_model()) catch {
    err => abort("topics: " + @record.DbError::message(err))
  }
  if topics.length() != 5 {
    fail("expected 5 demo topics, got " + topics.length().to_string())
  }
  let posts = repo.all(@model.post_model()) catch {
    err => abort("posts: " + @record.DbError::message(err))
  }
  if posts.length() != 12 {
    fail("expected 12 demo posts, got " + posts.length().to_string())
  }
  let categories = repo.all(@model.category_model(), order=Some("position")) catch {
    err => abort("categories: " + @record.DbError::message(err))
  }
  if categories.length() != 5 {
    fail("expected 5 categories (including the hidden Messages one)")
  }
  let announcements = categories[0]
  if announcements.topic_count != 1L {
    fail("category counters must be recomputed")
  }
  let welcome = topics[0]
  if welcome.posts_count != 3L || welcome.highest_post_number != 3L {
    fail("the welcome topic must count three posts")
  }
  if !welcome.pinned {
    fail("the welcome topic is pinned")
  }
  if welcome.like_count != 2L {
    fail("the welcome post must record two likes")
  }
  let tags = repo.all(@model.tag_model()) catch {
    err => abort("tags: " + @record.DbError::message(err))
  }
  if tags.length() < 5 {
    fail("expected seeded tags")
  }
  let notifications = repo.all(@model.notification_model()) catch {
    err => abort("notifications: " + @record.DbError::message(err))
  }
  if notifications.length() != 3 {
    fail("the seed must create three notifications")
  }
  // Reading state survives the upsert rewrite used by `mark_read`.
  ignore(
    repo.execute(
      "INSERT INTO topic_users (topic_id, user_id, last_read_post_number, notification_level, bookmarked, created_at, updated_at) VALUES (?, ?, 2, 1, FALSE, 0, 0) ON CONFLICT (topic_id, user_id) DO UPDATE SET last_read_post_number = excluded.last_read_post_number",
      [@record.Int64(welcome.id), @record.Int64(users[0].id)],
    ),
  ) catch {
    err => abort("topic users: " + @record.DbError::message(err))
  }
  let read = repo.all(@model.topic_user_model()) catch {
    err => abort("topic users: " + @record.DbError::message(err))
  }
  if read.length() != 1 || read[0].last_read_post_number != 2L {
    fail("topic_users upsert must store the read marker")
  }
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch { _ => () }
}

///|
async test "the production bootstrap creates one administrator and no demo content" {
  let dir = ".test_tmp/forum_admin_test"
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch { _ => () }
  @fs.mkdir(dir, recursive=true, allow_exist=true) catch {
    err => abort("mkdir: " + @core.error_message(err))
  }
  let forum = @db.Forum::open(
    url="sqlite:" + dir + "/forum.db",
    migrations_dir=Some("db/migrations/sqlite"),
    pool_config=@pool.PoolConfig::new(min_idle=1, max_size=2),
  ) catch {
    err => abort("open: " + @record.DbError::message(err))
  }
  let empty = forum.user_count() catch {
    err => abort("count: " + @record.DbError::message(err))
  }
  if empty != 0L {
    fail("a fresh database has no accounts")
  }
  ignore(
    forum.create_admin(
      username="root",
      email="root@example.com",
      name="Root",
      password_hash="not-a-real-hash",
      now_micros=1764547200000000L,
    ) catch {
      err => abort("create admin: " + @record.DbError::message(err))
    },
  )
  let users = forum.repo().all(@model.user_model()) catch {
    err => abort("users: " + @record.DbError::message(err))
  }
  if users.length() != 1 {
    fail("the bootstrap must create exactly one account")
  }
  if !users[0].admin || !users[0].moderator {
    fail("the bootstrap account is staff")
  }
  let topics = forum.repo().count(@model.topic_model()) catch {
    err => abort("topics: " + @record.DbError::message(err))
  }
  if topics != 0L {
    fail("no demo topics outside development")
  }
  @fs.rmdir(dir, recursive=true, allow_missing=true) catch { _ => () }
}
