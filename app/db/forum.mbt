///|
/// The forum database: a startup connection used for migrations, a pool for
/// request serving and a repository bound to that pool.
pub struct Forum {
  database : @bootstrap.Database
  repo : @repo.Repo
}

///|
fn default_migrations_dir(dialect : @record.Dialect) -> String {
  match dialect {
    @record.Postgres => "db/migrations/postgres"
    _ => "db/migrations/sqlite"
  }
}

///|
/// Opens `url`, applies pending migrations and builds the repository pool.
/// `MOONLITE_FORUM_MIGRATIONS` overrides the dialect specific default.
pub async fn Forum::open(
  url~ : String,
  migrations_dir~ : String? = None,
  pool_config~ : @pool.PoolConfig = @pool.PoolConfig::new(min_idle=1, max_size=8),
) -> Forum raise @record.DbError {
  let database = @bootstrap.Database::open(url)
  let dir = match migrations_dir {
    Some(value) => value
    None =>
      match @env.get_env_var("MOONLITE_FORUM_MIGRATIONS") {
        Some(value) => value
        None => default_migrations_dir(database.dialect())
      }
  }
  ignore(database.migrate(dir))
  let repo = @repo.Repo::new(database.pool(config=pool_config), dialect=database.dialect())
  { database, repo, }
}

///|
pub fn Forum::repo(self : Forum) -> @repo.Repo {
  self.repo
}

///|
pub fn Forum::database(self : Forum) -> @bootstrap.Database {
  self.database
}

///|
pub fn Forum::dialect(self : Forum) -> @record.Dialect {
  self.database.dialect()
}

///|
/// Recomputed denormalised counters. Seeding and moderator actions call it so
/// the list pages never need a `COUNT(*)` per row.
pub async fn Forum::recount(self : Forum) -> Unit raise @record.DbError {
  let repo = self.repo
  ignore(
    repo.execute(
      "UPDATE users SET topic_count = (SELECT COUNT(*) FROM topics WHERE topics.user_id = users.id AND topics.deleted = FALSE), post_count = (SELECT COUNT(*) FROM posts WHERE posts.user_id = users.id AND posts.deleted = FALSE), likes_given = (SELECT COUNT(*) FROM post_actions WHERE post_actions.user_id = users.id AND post_actions.action_type = 'like'), likes_received = (SELECT COUNT(*) FROM post_actions JOIN posts ON posts.id = post_actions.post_id WHERE posts.user_id = users.id AND post_actions.action_type = 'like')",
      [],
    ),
  )
  ignore(
    repo.execute(
      "UPDATE categories SET topic_count = (SELECT COUNT(*) FROM topics WHERE topics.category_id = categories.id AND topics.deleted = FALSE), post_count = (SELECT COUNT(*) FROM posts JOIN topics ON topics.id = posts.topic_id WHERE topics.category_id = categories.id AND topics.deleted = FALSE AND posts.deleted = FALSE)",
      [],
    ),
  )
  ignore(
    repo.execute(
      "UPDATE topics SET like_count = (SELECT COUNT(*) FROM post_actions JOIN posts ON posts.id = post_actions.post_id WHERE posts.topic_id = topics.id AND post_actions.action_type = 'like')",
      [],
    ),
  )
  ignore(
    repo.execute(
      "UPDATE tags SET topic_count = (SELECT COUNT(*) FROM topic_tags JOIN topics ON topics.id = topic_tags.topic_id WHERE topic_tags.tag_id = tags.id AND topics.deleted = FALSE)",
      [],
    ),
  )
  ignore(
    repo.execute(
      "UPDATE users SET solutions_count = (SELECT COUNT(*) FROM topics JOIN posts ON posts.id = topics.accepted_post_id WHERE posts.user_id = users.id AND topics.deleted = FALSE AND posts.deleted = FALSE)",
      [],
    ),
  )
}
