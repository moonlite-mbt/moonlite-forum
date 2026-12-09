//! Staff actions: dashboard counters, category CRUD, the flag review queue and
//! user role changes.

///|
async fn scalar_count(
  state : AppState,
  sql : String,
  params : Array[@record.SqlValue],
) -> Int64 raise @record.DbError {
  let rows = state.repo().raw_query(@model.count_row_model(), sql, params)
  match rows {
    [row, ..] => row.value
    [] => 0L
  }
}

///|
pub fn dashboard_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let users = scalar_count(
      state,
      "SELECT COUNT(*) FROM users",
      [],
    ) catch { _ => 0L }
    let topics = scalar_count(
      state,
      "SELECT COUNT(*) FROM topics WHERE deleted = 0",
      [],
    ) catch { _ => 0L }
    let posts = scalar_count(
      state,
      "SELECT COUNT(*) FROM posts WHERE deleted = 0",
      [],
    ) catch { _ => 0L }
    let pending = scalar_count(
      state,
      "SELECT COUNT(*) FROM flags WHERE status = 'pending'",
      [],
    ) catch { _ => 0L }
    let frame = frame_for(state, ctx, Some(staff))
    ctx.html_ok(@views.admin_dashboard_page(frame, users, topics, posts, pending))
  }
}

///|
async fn category_group_slugs(state : AppState, category_id : Int64) -> String {
  let bindings = state.repo().all(
    @model.category_group_model(),
    conditions=[@record.where_eq("category_id", @record.Int64(category_id))],
  ) catch {
    _ => []
  }
  let out = StringBuilder()
  let mut first = true
  for binding in bindings {
    let group = state.repo().find(@model.group_model(), binding.group_id) catch {
      _ => None
    }
    match group {
      Some(value) => {
        if !first {
          out.write_char(',')
        }
        out.write_string(value.slug)
        first = false
      }
      None => ()
    }
  }
  out.to_string()
}

///|
async fn save_category_groups(
  state : AppState,
  category_id : Int64,
  text : String,
) -> Unit {
  ignore(
    state.repo().execute("DELETE FROM category_groups WHERE category_id = ?", [
      @record.Int64(category_id),
    ]),
  )
  for part in text.split(",") {
    let trimmed = part.trim().to_owned()
    if trimmed.is_empty() {
      continue
    }
    let pieces = trimmed.split(":").to_array()
    let slug = match pieces {
      [head, ..] => head.trim().to_owned()
      _ => trimmed
    }
    let raw_permission = match pieces {
      [_, second, ..] => second.trim().to_owned()
      _ => "see"
    }
    let permission = if ["see", "reply", "create"].contains(raw_permission) {
      raw_permission
    } else {
      "see"
    }
    if slug.is_empty() {
      continue
    }
    let groups = state.repo().all(
      @model.group_model(),
      conditions=[@record.where_eq("slug", @record.Text(slug))],
      limit=Some(1),
    ) catch {
      _ => []
    }
    match groups {
      [group, ..] => {
        let row : @model.CategoryGroup = {
          id: 0L,
          category_id,
          group_id: group.id,
          permission,
        }
        ignore(
          state.repo().insert(@model.category_group_model(), row) catch {
            _ => None
          },
        )
      }
      [] => ()
    }
  }
}

///|
fn parent_options(
  categories : Array[@model.Category],
  exclude_id : Int64,
) -> Array[(String, String)] {
  let options : Array[(String, String)] = [("0", "Top level")]
  for category in categories {
    if category.parent_id == 0L && category.id != exclude_id {
      options.push((category.id.to_string(), category.name))
    }
  }
  options
}

///|
async async fn has_children(state : AppState, category_id : Int64) -> Bool {
  let children = state.repo().all(
    @model.category_model(),
    conditions=[@record.where_eq("parent_id", @record.Int64(category_id))],
    limit=Some(1),
  ) catch { _ => [] }
  !children.is_empty()
}

///|
async async fn valid_parent(state : AppState, parent_id : Int64) -> Bool {
  let found = state.repo().find(@model.category_model(), parent_id) catch {
    _ => None
  }
  match found {
    Some(parent) => parent.parent_id == 0L
    None => false
  }
}

///|
fn category_values(category : @model.Category?) -> @views.CategoryValues {
  match category {
    Some(value) =>
      @views.CategoryValues::{
        name: value.name,
        slug: value.slug,
        color: value.color,
        description: value.description,
        position: value.position.to_string(),
        groups: "",
        parent_id: value.parent_id.to_string(),
      }
    None =>
      @views.CategoryValues::{
        name: "",
        groups: "",
        slug: "",
        color: "0088CC",
        description: "",
        position: "0",
        parent_id: "0",
      }
  }
}

///|
fn valid_color(value : String) -> Bool {
  if value.length() != 3 && value.length() != 6 {
    return false
  }
  let mut ok = true
  for ch in value {
    match ch {
      '0'..<='9' | 'a'..<='f' | 'A'..<='F' => ()
      _ => ok = false
    }
  }
  ok
}

///|
pub fn admin_categories_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let categories = all_categories(state)
    let frame = frame_for(state, ctx, Some(staff))
    ctx.html_ok(
      @views.admin_categories_page(
        frame,
        view_categories(categories),
        category_values(None),
        parent_options(categories, 0L),
        Map([]),
      ),
    )
  }
}

///|
pub fn create_category_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let pairs = ctx.form_pairs()
    let name = form_text(pairs, "name").trim().to_owned()
    let given_slug = form_text(pairs, "slug").trim().to_owned()
    let color = form_text(pairs, "color").trim().to_owned()
    let description = form_text(pairs, "description").trim().to_owned()
    let position = form_int(pairs, "position").unwrap_or(0L)
    let parent_id = form_int(pairs, "parent_id").unwrap_or(0L)
    let slug = @views.slug_or(
      if given_slug.is_empty() { name } else { given_slug },
      "category",
    )
    let groups = form_text(pairs, "groups").trim().to_owned()
    let values = @views.CategoryValues::{
      name,
      slug,
      color,
      description,
      position: position.to_string(),
      groups,
      parent_id: parent_id.to_string(),
    }
    let errors : Array[(String, String)] = []
    if name.length() < 2 {
      errors.push(("name", "must be at least 2 characters"))
    }
    if !valid_color(color) {
      errors.push(("color", "must be 3 or 6 hex characters"))
    }
    if parent_id != 0L && !valid_parent(state, parent_id) {
      errors.push(("parent_id", "must be a top level category"))
    }
    if !errors.is_empty() {
      let frame = frame_for(state, ctx, Some(staff))
      let categories = all_categories(state)
      return ctx.html(
        @http.Status::unprocessable_entity(),
        @views.admin_categories_page(
          frame,
          view_categories(categories),
          values,
          parent_options(categories, 0L),
          @views.errors_map(errors),
        ),
      )
    }
    let row : @model.Category = {
      id: 0L,
      name,
      slug,
      color: color.to_lower(),
      description,
      position,
      topic_count: 0L,
      post_count: 0L,
      created_at: state.now_micros(),
      parent_id,
    }
    let created = try {
      state.repo().insert(@model.category_model(), row)
    } catch {
      @record.UniqueViolation(_) =>
        raise @controller.UnprocessableEntity(errors=@views.errors_map([
          ("name", "or slug is already used"),
        ]))
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    ignore(created)
    ctx.flash().notice("Category created.")
    ctx.redirect_to("/admin/categories")
  }
}

///|
async fn require_category_id(
  state : AppState,
  ctx : @controller.Context[AppState],
) -> @model.Category raise @controller.ControllerError {
  let raw = ctx.param_required("id")
  let id = match parse_int64(raw) {
    Some(value) => value
    None => raise @controller.InvalidParam(field="id", message="not an id")
  }
  let found = state.repo().find(@model.category_model(), id) catch {
    err => raise @controller.Conflict(@record.DbError::message(err))
  }
  match found {
    Some(category) => category
    None => raise @controller.NotFound(resource="category")
  }
}

///|
pub fn edit_category_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let category = require_category_id(state, ctx)
    let frame = frame_for(state, ctx, Some(staff))
    let base = category_values(Some(category))
    let values = @views.CategoryValues::{
      name: base.name,
      slug: base.slug,
      color: base.color,
      description: base.description,
      position: base.position,
      groups: category_group_slugs(state, category.id),
      parent_id: base.parent_id,
    }
    ctx.html_ok(
      @views.admin_category_edit_page(
        frame,
        view_category(category),
        values,
        parent_options(all_categories(state), category.id),
        Map([]),
      ),
    )
  }
}

///|
pub fn update_category_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let category = require_category_id(state, ctx)
    let pairs = ctx.form_pairs()
    let name = form_text(pairs, "name").trim().to_owned()
    let given_slug = form_text(pairs, "slug").trim().to_owned()
    let color = form_text(pairs, "color").trim().to_owned()
    let description = form_text(pairs, "description").trim().to_owned()
    let position = form_int(pairs, "position").unwrap_or(category.position)
    let parent_id = form_int(pairs, "parent_id").unwrap_or(0L)
    let slug = @views.slug_or(
      if given_slug.is_empty() { name } else { given_slug },
      category.slug,
    )
    let groups = form_text(pairs, "groups").trim().to_owned()
    let values = @views.CategoryValues::{
      name,
      slug,
      color,
      description,
      position: position.to_string(),
      groups,
      parent_id: parent_id.to_string(),
    }
    let errors : Array[(String, String)] = []
    if name.length() < 2 {
      errors.push(("name", "must be at least 2 characters"))
    }
    if !valid_color(color) {
      errors.push(("color", "must be 3 or 6 hex characters"))
    }
    if parent_id == category.id {
      errors.push(("parent_id", "cannot be the category itself"))
    } else if parent_id != 0L && !valid_parent(state, parent_id) {
      errors.push(("parent_id", "must be a top level category"))
    } else if parent_id != 0L && has_children(state, category.id) {
      errors.push(("parent_id", "remove or reparent subcategories first"))
    }
    if !errors.is_empty() {
      let frame = frame_for(state, ctx, Some(staff))
      return ctx.html(
        @http.Status::unprocessable_entity(),
        @views.admin_category_edit_page(
          frame,
          view_category(category),
          values,
          parent_options(all_categories(state), category.id),
          @views.errors_map(errors),
        ),
      )
    }
    ignore(
      state.repo().execute(
        "UPDATE categories SET name = ?, slug = ?, color = ?, description = ?, position = ?, parent_id = ? WHERE id = ?",
        [
          @record.Text(name),
          @record.Text(slug),
          @record.Text(color.to_lower()),
          @record.Text(description),
          @record.Int64(position),
          @record.Int64(parent_id),
          @record.Int64(category.id),
        ],
      ),
    )
    save_category_groups(state, category.id, groups)
    ctx.flash().notice("Category updated.")
    ctx.redirect_to("/admin/categories")
  }
}

///|
pub fn delete_category_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    ignore(staff)
    let category = require_category_id(state, ctx)
    let topics = scalar_count(
      state,
      "SELECT COUNT(*) FROM topics WHERE category_id = ? AND deleted = 0",
      [@record.Int64(category.id)],
    ) catch { _ => 0L }
    if topics > 0L {
      raise @controller.Conflict(
        "move or delete the topics in this category first",
      )
    }
    if has_children(state, category.id) {
      raise @controller.Conflict(
        "delete or reparent the subcategories first",
      )
    }
    ignore(
      state.repo().delete(@model.category_model(), category) catch {
        _ => @record.ExecResult::new(0)
      },
    )
    ctx.flash().notice("Category deleted.")
    ctx.redirect_to("/admin/categories")
  }
}

///|
fn flag_entry(
  flag : @model.Flag,
  post : @model.Post,
  topic : @model.Topic,
  reporter : String,
  author : String,
) -> @views.FlagEntry {
  { flag: view_flag(flag), topic: view_topic(topic), post: view_post(post), reporter, author }
}

///|
fn build_flag_entries(
  flags : Array[@model.Flag],
  posts : Map[Int64, @model.Post],
  topics : Map[Int64, @model.Topic],
  users : Map[Int64, String],
) -> Array[@views.FlagEntry] {
  let entries : Array[@views.FlagEntry] = []
  for flag in flags {
    let post = match posts.get(flag.post_id) {
      Some(value) => value
      None => continue
    }
    let topic = match topics.get(post.topic_id) {
      Some(value) => value
      None => continue
    }
    entries.push(
      flag_entry(
        flag,
        post,
        topic,
        users.get(flag.user_id).unwrap_or("someone"),
        users.get(post.user_id).unwrap_or("someone"),
      ),
    )
  }
  entries
}

///|
pub fn flags_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let repo = state.repo()
    let pending = repo.all(
      @model.flag_model(),
      conditions=[@record.where_eq("status", @record.Text("pending"))],
      order=Some("id"),
      direction=@record.Desc,
    )
    let handled = repo.all(
      @model.flag_model(),
      conditions=[
        @record.where_ne("status", @record.Text("pending")),
      ],
      order=Some("id"),
      direction=@record.Desc,
      limit=Some(10),
    )
    let all_flags : Array[@model.Flag] = []
    for flag in pending {
      all_flags.push(flag)
    }
    for flag in handled {
      all_flags.push(flag)
    }
    let posts : Map[Int64, @model.Post] = Map([])
    let topics : Map[Int64, @model.Topic] = Map([])
    let users : Map[Int64, String] = Map([])
    if !all_flags.is_empty() {
      let post_values : Array[@record.SqlValue] = []
      for flag in all_flags {
        if !post_values.contains(@record.Int64(flag.post_id)) {
          post_values.push(@record.Int64(flag.post_id))
        }
      }
      let found_posts = repo.all(
        @model.post_model(),
        conditions=[@record.where_in("id", post_values)],
      )
      let topic_values : Array[@record.SqlValue] = []
      for post in found_posts {
        posts[post.id] = post
        if !topic_values.contains(@record.Int64(post.topic_id)) {
          topic_values.push(@record.Int64(post.topic_id))
        }
      }
      let found_topics = repo.all(
        @model.topic_model(),
        conditions=[@record.where_in("id", topic_values)],
      )
      for topic in found_topics {
        topics[topic.id] = topic
      }
      let found_users = repo.all(@model.user_model())
      for user in found_users {
        users[user.id] = user.username
      }
    }
    let pending_entries = build_flag_entries(pending, posts, topics, users)
    let handled_entries = build_flag_entries(handled, posts, topics, users)
    let frame = frame_for(state, ctx, Some(staff))
    ctx.html_ok(@views.admin_flags_page(frame, pending_entries, handled_entries))
  }
}

///|
pub fn review_flag_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let raw = ctx.param_required("id")
    let id = match parse_int64(raw) {
      Some(value) => value
      None => raise @controller.InvalidParam(field="id", message="not an id")
    }
    let found = state.repo().find(@model.flag_model(), id) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    let flag = match found {
      Some(value) => value
      None => raise @controller.NotFound(resource="flag")
    }
    let pairs = ctx.form_pairs()
    let decision = form_text(pairs, "decision")
    let now = state.now_micros()
    let status = if decision == "agree" { "agreed" } else { "disagreed" }
    ignore(
      state.repo().execute(
        "UPDATE flags SET status = ?, handled_by = ?, handled_at = ? WHERE id = ?",
        [
          @record.Text(status),
          @record.Int64(staff.id),
          @record.TimestampUtc(now),
          @record.Int64(flag.id),
        ],
      ),
    )
    if decision == "agree" {
      ignore(
        state.repo().execute("UPDATE posts SET deleted = 1 WHERE id = ?", [
          @record.Int64(flag.post_id),
        ]),
      )
      let posts = state.repo().all(
        @model.post_model(),
        conditions=[@record.where_eq("id", @record.Int64(flag.post_id))],
        limit=Some(1),
      )
      match posts {
        [post, ..] =>
          notify(state, post.user_id, "flagged", 0L, post.id, staff.id) catch {
            _ => ()
          }
        [] => ()
      }
      state.forum().recount() catch { _ => () }
    }
    log_staff(
      state,
      staff,
      "review_flag",
      "post",
      flag.post_id,
      decision + " · " + status,
    )
    ctx.flash().notice("Flag " + status + ".")
    ctx.redirect_to("/admin/flags")
  }
}

///|
pub fn admin_users_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let users = state.repo().all(
      @model.user_model(),
      order=Some("id"),
      limit=Some(200),
    )
    let frame = frame_for(state, ctx, Some(staff))
    ctx.html_ok(@views.admin_users_page(frame, view_authors(users)))
  }
}

///|
pub fn update_user_role_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let raw = ctx.param_required("id")
    let id = match parse_int64(raw) {
      Some(value) => value
      None => raise @controller.InvalidParam(field="id", message="not an id")
    }
    let found = state.repo().find(@model.user_model(), id) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    let target = match found {
      Some(value) => value
      None => raise @controller.NotFound(resource="user")
    }
    let pairs = ctx.form_pairs()
    let role = form_text(pairs, "role")
    let statement = match role {
      "promote_admin" =>
        "UPDATE users SET admin = 1 WHERE id = ?"
      "demote_admin" =>
        "UPDATE users SET admin = 0 WHERE id = ?"
      "promote_moderator" =>
        "UPDATE users SET moderator = 1 WHERE id = ?"
      "demote_moderator" =>
        "UPDATE users SET moderator = 0 WHERE id = ?"
      _ => ""
    }
    if statement.is_empty() {
      raise @controller.InvalidParam(field="role", message="unknown role change")
    }
    if target.id == staff.id && role == "demote_admin" {
      raise @controller.Forbidden("you cannot remove your own admin role")
    }
    ignore(state.repo().execute(statement, [@record.Int64(target.id)]))
    log_staff(state, staff, role, "user", target.id, "role")
    ctx.flash().notice("Role updated for @" + target.username + ".")
    ctx.redirect_to("/admin/users")
  }
}
