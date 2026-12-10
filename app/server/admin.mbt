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
      "SELECT COUNT(*) FROM topics WHERE deleted = FALSE",
      [],
    ) catch { _ => 0L }
    let posts = scalar_count(
      state,
      "SELECT COUNT(*) FROM posts WHERE deleted = FALSE",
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
    @gen.category_group_model(),
    conditions=[@record.where_eq("category_id", @record.Int64(category_id))],
  ) catch {
    _ => []
  }
  let out = StringBuilder()
  let mut first = true
  for binding in bindings {
    let group = state.repo().find(@gen.group_model(), binding.group_id) catch {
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
      @gen.group_model(),
      conditions=[@record.where_eq("slug", @record.Text(slug))],
      limit=Some(1),
    ) catch {
      _ => []
    }
    match groups {
      [group, ..] => {
        let row : @gen.CategoryGroup = {
          id: 0L,
          category_id,
          group_id: group.id,
          permission,
        }
        ignore(
          state.repo().insert(@gen.category_group_model(), row) catch {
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
  categories : Array[@gen.Category],
  exclude_id : Int64,
  locale~ : String = "en",
) -> Array[(String, String)] {
  let options : Array[(String, String)] = [("0", i18n_for(locale).t_msg(@gen.I18nKey::ServerAdminParentTopLevel))]
  for category in categories {
    if category.parent_id == 0L && category.id != exclude_id {
      options.push((category.id.to_string(), category.name))
    }
  }
  options
}

///|
async fn has_children(state : AppState, category_id : Int64) -> Bool {
  let children = state.repo().all(
    @gen.category_model(),
    conditions=[@record.where_eq("parent_id", @record.Int64(category_id))],
    limit=Some(1),
  ) catch { _ => [] }
  !children.is_empty()
}

///|
async fn valid_parent(state : AppState, parent_id : Int64) -> Bool {
  let found = state.repo().find(@gen.category_model(), parent_id) catch {
    _ => None
  }
  match found {
    Some(parent) => parent.parent_id == 0L
    None => false
  }
}

///|
fn category_values(category : @gen.Category?) -> @views.CategoryValues {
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
        topic_template: value.topic_template,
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
        topic_template: "",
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
        parent_options(categories, 0L, locale=locale_for(ctx.request())),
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
    let topic_template = form_text(pairs, "topic_template").trim().to_owned()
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
      topic_template,
    }
    let errors : Array[(String, String)] = []
    if name.length() < 2 {
      errors.push(("name", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNameTooShort)))
    }
    if !valid_color(color) {
      errors.push(("color", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorColorInvalid)))
    }
    if parent_id != 0L && !valid_parent(state, parent_id) {
      errors.push(("parent_id", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorParentNotTopLevel)))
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
          parent_options(categories, 0L, locale=locale_for(ctx.request())),
          @views.errors_map(errors),
        ),
      )
    }
    let row : @gen.Category = {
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
      topic_template,
    }
    let created = try {
      state.repo().insert(@gen.category_model(), row)
    } catch {
      @record.UniqueViolation(_) =>
        raise @controller.UnprocessableEntity(errors=@views.errors_map([
          ("name", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNameOrSlugTaken)),
        ]))
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    match created {
      Some(new_id) =>
        if !groups.is_empty() {
          save_category_groups(state, new_id, groups)
        }
      None => ()
    }
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashCategoryCreated))
    ctx.redirect_to("/admin/categories")
  }
}

///|
async fn require_category_id(
  state : AppState,
  ctx : @controller.Context[AppState],
) -> @gen.Category raise @controller.ControllerError {
  let raw = ctx.param_required("id")
  let id = match parse_int64(raw) {
    Some(value) => value
    None => raise @controller.InvalidParam(field="id", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNotAnId))
  }
  let found = state.repo().find(@gen.category_model(), id) catch {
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
      topic_template: base.topic_template,
    }
    ctx.html_ok(
      @views.admin_category_edit_page(
        frame,
        view_category(category),
        values,
        parent_options(all_categories(state), category.id, locale=locale_for(ctx.request())),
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
    let topic_template = form_text(pairs, "topic_template").trim().to_owned()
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
      topic_template,
    }
    let errors : Array[(String, String)] = []
    if name.length() < 2 {
      errors.push(("name", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNameTooShort)))
    }
    if !valid_color(color) {
      errors.push(("color", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorColorInvalid)))
    }
    if parent_id == category.id {
      errors.push(("parent_id", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorParentSelf)))
    } else if parent_id != 0L && !valid_parent(state, parent_id) {
      errors.push(("parent_id", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorParentNotTopLevel)))
    } else if parent_id != 0L && has_children(state, category.id) {
      errors.push(("parent_id", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorRemoveSubcategoriesFirst)))
    }
    if !errors.is_empty() {
      let frame = frame_for(state, ctx, Some(staff))
      return ctx.html(
        @http.Status::unprocessable_entity(),
        @views.admin_category_edit_page(
          frame,
          view_category(category),
          values,
          parent_options(all_categories(state), category.id, locale=locale_for(ctx.request())),
          @views.errors_map(errors),
        ),
      )
    }
    ignore(
      state.repo().execute(
        "UPDATE categories SET name = ?, slug = ?, color = ?, description = ?, position = ?, parent_id = ?, topic_template = ? WHERE id = ?",
        [
          @record.Text(name),
          @record.Text(slug),
          @record.Text(color.to_lower()),
          @record.Text(description),
          @record.Int64(position),
          @record.Int64(parent_id),
          @record.Text(topic_template),
          @record.Int64(category.id),
        ],
      ),
    )
    save_category_groups(state, category.id, groups)
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashCategoryUpdated))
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
      "SELECT COUNT(*) FROM topics WHERE category_id = ? AND deleted = FALSE",
      [@record.Int64(category.id)],
    ) catch { _ => 0L }
    if topics > 0L {
      raise @controller.Conflict(
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorMoveOrDeleteTopicsFirst),
      )
    }
    if has_children(state, category.id) {
      raise @controller.Conflict(
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorDeleteOrReparentSubcategoriesFirst),
      )
    }
    ignore(
      state.repo().delete(@gen.category_model(), category) catch {
        _ => @record.ExecResult::new(0)
      },
    )
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashCategoryDeleted))
    ctx.redirect_to("/admin/categories")
  }
}

///|
async fn review_entry(
  state : AppState,
  reviewable : @gen.Reviewable,
  users : Map[Int64, String],
  locale~ : String = "en",
) -> @views.ReviewEntry {
  let dict = i18n_for(locale)
  let repo = state.repo()
  let flag = repo.find(@gen.flag_model(), reviewable.flag_id) catch { _ => None }
  let reporter = match flag {
    Some(value) => users.get(value.user_id).unwrap_or(dict.t_msg(@gen.I18nKey::ServerCommonSomeone))
    None => dict.t_msg(@gen.I18nKey::ServerCommonSomeone)
  }
  let claimant = if reviewable.claimed_by == 0L {
    ""
  } else {
    users.get(reviewable.claimed_by).unwrap_or(dict.t_msg(@gen.I18nKey::ServerCommonSomeone))
  }
  match reviewable.target_type {
    "post" => {
      let post = repo.find(@gen.post_model(), reviewable.target_id) catch { _ => None }
      match post {
        Some(value) => {
          let topic = repo.find(@gen.topic_model(), value.topic_id) catch { _ => None }
          let href = match topic {
            Some(item) => topic_path(item) + "#" + @views.post_anchor(value.post_number)
            None => "/latest"
          }
          {
            reviewable: view_reviewable(reviewable),
            label: dict.t_args(@gen.I18nKey::ServerAdminReviewPostLabel.key(), Map([("number", value.post_number.to_string())])),
            href,
            excerpt: value.cooked,
            reporter,
            claimant,
          }
        }
        None => {
          {
            reviewable: view_reviewable(reviewable),
            label: dict.t_msg(@gen.I18nKey::ServerAdminDeletedPost),
            href: "/latest",
            excerpt: "",
            reporter,
            claimant,
          }
        }
      }
    }
    "topic" => {
      let topic = repo.find(@gen.topic_model(), reviewable.target_id) catch { _ => None }
      match topic {
        Some(value) => {
          {
            reviewable: view_reviewable(reviewable),
            label: value.title,
            href: topic_path(value),
            excerpt: value.excerpt,
            reporter,
            claimant,
          }
        }
        None => {
          {
            reviewable: view_reviewable(reviewable),
            label: dict.t_msg(@gen.I18nKey::ServerAdminDeletedTopic),
            href: "/latest",
            excerpt: "",
            reporter,
            claimant,
          }
        }
      }
    }
    _ => {
      let user = repo.find(@gen.user_model(), reviewable.target_id) catch { _ => None }
      match user {
        Some(value) => {
          {
            reviewable: view_reviewable(reviewable),
            label: "@" + value.username,
            href: "/u/" + value.username,
            excerpt: "",
            reporter,
            claimant,
          }
        }
        None => {
          {
            reviewable: view_reviewable(reviewable),
            label: dict.t_msg(@gen.I18nKey::ServerAdminUnknownMember),
            href: "/u",
            excerpt: "",
            reporter,
            claimant,
          }
        }
      }
    }
  }
}

///|
pub fn flags_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let repo = state.repo()
    let pending = repo.all(
      @gen.reviewable_model(),
      conditions=[@record.where_eq("status", @record.Text("pending"))],
      order=Some("id"),
      limit=Some(100),
    )
    let handled = repo.all(
      @gen.reviewable_model(),
      conditions=[@record.where_ne("status", @record.Text("pending"))],
      order=Some("id"),
      direction=@record.Desc,
      limit=Some(10),
    )
    let all : Array[@gen.Reviewable] = []
    for item in pending {
      all.push(item)
    }
    for item in handled {
      all.push(item)
    }
    let reporters : Array[@record.SqlValue] = []
    for item in all {
      let flag = repo.find(@gen.flag_model(), item.flag_id) catch { _ => None }
      match flag {
        Some(value) =>
          if !reporters.contains(@record.Int64(value.user_id)) {
            reporters.push(@record.Int64(value.user_id))
          }
        None => ()
      }
      if item.claimed_by != 0L && !reporters.contains(@record.Int64(item.claimed_by)) {
        reporters.push(@record.Int64(item.claimed_by))
      }
    }
    let users : Map[Int64, String] = Map([])
    if !reporters.is_empty() {
      for user in repo.all(
        @gen.user_model(),
        conditions=[@record.where_in("id", reporters)],
      ) {
        users[user.id] = user.username
      }
    }
    let pending_entries : Array[@views.ReviewEntry] = []
    for item in pending {
      pending_entries.push(review_entry(state, item, users, locale=locale_for(ctx.request())))
    }
    let handled_entries : Array[@views.ReviewEntry] = []
    for item in handled {
      handled_entries.push(review_entry(state, item, users, locale=locale_for(ctx.request())))
    }
    let frame = frame_for(state, ctx, Some(staff))
    ctx.html_ok(@views.admin_review_page(frame, pending_entries, handled_entries))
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
      None => raise @controller.InvalidParam(field="id", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNotAnId))
    }
    let found = state.repo().find(@gen.reviewable_model(), id) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    let reviewable = match found {
      Some(value) => value
      None => raise @controller.NotFound(resource="reviewable")
    }
    if reviewable.claimed_by != 0L && reviewable.claimed_by != staff.id {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorReviewClaimed))
    }
    let pairs = ctx.form_pairs()
    let decision = form_text(pairs, "decision")
    let now = state.now_micros()
    let status = if decision == "agree" { "agreed" } else { "disagreed" }
    let repo = state.repo()
    if status == "agreed" {
      match reviewable.target_type {
        "post" => {
          let posts = repo.all(
            @gen.post_model(),
            conditions=[@record.where_eq("id", @record.Int64(reviewable.target_id))],
            limit=Some(1),
          )
          for post in posts {
            let deleted = reviewable.reason != "queued_post"
            ignore(
              repo.execute("UPDATE posts SET deleted = ? WHERE id = ?", [
                @record.Bool(deleted),
                @record.Int64(post.id),
              ]),
            )
            let notice_type = if reviewable.reason == "queued_post" {
              "approved"
            } else {
              "flagged"
            }
            notify(state, post.user_id, notice_type, 0L, post.id, staff.id) catch {
              _ => ()
            }
          }
          state.forum().recount() catch { _ => () }
        }
        "topic" => ignore(
          repo.execute("UPDATE topics SET closed = TRUE WHERE id = ?", [
            @record.Int64(reviewable.target_id),
          ]),
        )
        _ => ignore(
          repo.execute(
            "UPDATE users SET warnings = warnings + 1 WHERE id = ?",
            [@record.Int64(reviewable.target_id)],
          ),
        )
      }
    }
    ignore(
      repo.execute(
        "UPDATE reviewables SET status = ?, handled_by = ?, handled_at = ? WHERE id = ?",
        [
          @record.Text(status),
          @record.Int64(staff.id),
          @record.TimestampUtc(now),
          @record.Int64(reviewable.id),
        ],
      ),
    )
    ignore(
      repo.execute(
        "UPDATE flags SET status = ?, handled_by = ?, handled_at = ? WHERE target_type = ? AND target_id = ? AND status = 'pending'",
        [
          @record.Text(status),
          @record.Int64(staff.id),
          @record.TimestampUtc(now),
          @record.Text(reviewable.target_type),
          @record.Int64(reviewable.target_id),
        ],
      ),
    )
    log_staff(
      state,
      staff,
      "review_flag",
      reviewable.target_type,
      reviewable.target_id,
      decision + " · " + status + " · score " + reviewable.score.to_string(),
    )
    ctx.flash().notice(t_args_req_key(ctx.request(), @gen.I18nKey::ServerFlashReviewDecision, Map([("status", status)])))
    ctx.redirect_to("/admin/flags")
  }
}

///|
pub fn claim_reviewable_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let id = match parse_int64(ctx.param_required("id")) {
      Some(value) => value
      None => raise @controller.InvalidParam(field="id", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNotAnId))
    }
    let found = state.repo().find(@gen.reviewable_model(), id) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    let reviewable = match found {
      Some(value) => value
      None => raise @controller.NotFound(resource="reviewable")
    }
    if reviewable.claimed_by != 0L && reviewable.claimed_by != staff.id {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorReviewAlreadyClaimed))
    }
    ignore(
      state.repo().execute(
        "UPDATE reviewables SET claimed_by = ? WHERE id = ?",
        [@record.Int64(staff.id), @record.Int64(reviewable.id)],
      ),
    )
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashReviewClaimed))
    ctx.redirect_to("/admin/flags")
  }
}

///|
pub fn admin_users_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let users = state.repo().all(
      @gen.user_model(),
      order=Some("id"),
      limit=Some(200),
    )
    let pending_rows = state.repo().raw_query(
      @model.count_row_model(),
      "SELECT id FROM users WHERE approved = FALSE",
      [],
    ) catch { _ => [] }
    let pending : Array[Int64] = []
    for row in pending_rows {
      pending.push(row.value)
    }
    let frame = frame_for(state, ctx, Some(staff))
    ctx.html_ok(@views.admin_users_page(frame, view_authors(users), pending))
  }
}

///|
pub fn approve_user_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let id = match parse_int64(ctx.param_required("id")) {
      Some(value) => value
      None => raise @controller.InvalidParam(field="id", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNotAnId))
    }
    let found = state.repo().find(@gen.user_model(), id) catch { _ => None }
    let target = match found {
      Some(value) => value
      None => raise @controller.NotFound(resource="user")
    }
    ignore(
      state.repo().execute("UPDATE users SET approved = TRUE WHERE id = ?", [
        @record.Int64(target.id),
      ]),
    )
    log_staff(state, staff, "approve_user", "user", target.id, "approved")
    notify(state, target.id, "approved", 0L, 0L, staff.id) catch { _ => () }
    ctx.flash().notice(t_args_req_key(ctx.request(), @gen.I18nKey::ServerFlashUserApproved, Map([("username", target.username)])))
    ctx.redirect_to("/admin/users")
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
      None => raise @controller.InvalidParam(field="id", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNotAnId))
    }
    let found = state.repo().find(@gen.user_model(), id) catch {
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
        "UPDATE users SET admin = TRUE WHERE id = ?"
      "demote_admin" =>
        "UPDATE users SET admin = FALSE WHERE id = ?"
      "promote_moderator" =>
        "UPDATE users SET moderator = TRUE WHERE id = ?"
      "demote_moderator" =>
        "UPDATE users SET moderator = FALSE WHERE id = ?"
      _ => ""
    }
    if statement.is_empty() {
      raise @controller.InvalidParam(field="role", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorUnknownRoleChange))
    }
    if target.id == staff.id && role == "demote_admin" {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCannotRemoveOwnAdmin))
    }
    ignore(state.repo().execute(statement, [@record.Int64(target.id)]))
    log_staff(state, staff, role, "user", target.id, "role")
    ctx.flash().notice(t_args_req_key(ctx.request(), @gen.I18nKey::ServerFlashRoleUpdated, Map([("username", target.username)])))
    ctx.redirect_to("/admin/users")
  }
}

///
/// Staff-wide view of every private conversation; individual messages stay
/// readable only by their participants and administrators.
pub fn admin_messages_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let repo = state.repo()
    let topics = repo.all(
      @gen.topic_model(),
      conditions=[
        @record.where_eq("archetype", @record.Text("private_message")),
        @record.where_eq("deleted", @record.Bool(false)),
      ],
      order=Some("last_posted_at"),
      direction=@record.Desc,
      limit=Some(200),
    ) catch { _ => [] }
    let entries : Array[(@views.TopicView, Array[@views.AuthorView])] = []
    for topic in topics {
      let memberships = repo.all(
        @gen.topic_user_model(),
        conditions=[@record.where_eq("topic_id", @record.Int64(topic.id))],
      ) catch { _ => [] }
      let participants : Array[@gen.User] = []
      for membership in memberships {
        match repo.find(@gen.user_model(), membership.user_id) {
          Some(user) => participants.push(user)
          None => ()
        }
      }
      if participants.is_empty() {
        match repo.find(@gen.user_model(), topic.user_id) {
          Some(user) => participants.push(user)
          None => ()
        }
      }
      entries.push((view_topic(topic), view_authors(participants)))
    }
    let frame = frame_for(state, ctx, Some(staff))
    ctx.html_ok(@views.admin_messages_page(frame, entries))
  }
}
