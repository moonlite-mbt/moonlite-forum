//! Groups: public membership pages plus staff management.

///|
pub async fn all_groups(state : AppState) -> Array[@model.Group] raise @record.DbError {
  state.repo().all(
    @model.group_model(),
    order=Some("member_count"),
    direction=@record.Desc,
  )
}

///|
pub async fn group_by_slug(
  state : AppState,
  slug : String,
) -> @model.Group? raise @record.DbError {
  let rows = state.repo().all(
    @model.group_model(),
    conditions=[@record.where_eq("slug", @record.Text(slug))],
    limit=Some(1),
  )
  match rows {
    [group, ..] => Some(group)
    [] => None
  }
}

///|
pub async fn group_by_id(
  state : AppState,
  id : Int64,
) -> @model.Group? raise @record.DbError {
  state.repo().find(@model.group_model(), id)
}

///|
pub async fn group_member(
  state : AppState,
  group_id : Int64,
  user_id : Int64,
) -> Bool raise @record.DbError {
  let rows = state.repo().all(
    @model.group_member_model(),
    conditions=[
      @record.where_eq("group_id", @record.Int64(group_id)),
      @record.where_eq("user_id", @record.Int64(user_id)),
    ],
    limit=Some(1),
  )
  !rows.is_empty()
}

///|
pub async fn group_members(
  state : AppState,
  group_id : Int64,
  limit~ : Int32 = 60,
) -> Array[@model.User] raise @record.DbError {
  let repo = state.repo()
  let memberships = repo.all(
    @model.group_member_model(),
    conditions=[@record.where_eq("group_id", @record.Int64(group_id))],
    order=Some("created_at"),
    limit=Some(limit),
  )
  let users = repo.preload_belongs_to(memberships, @model.group_members_users())
  let result : Array[@model.User] = []
  for membership in memberships {
    match users.get_one(membership) {
      Some(user) => result.push(user)
      None => ()
    }
  }
  result
}

///|
pub async fn refresh_group_count(
  state : AppState,
  group_id : Int64,
) -> Unit raise @record.DbError {
  ignore(
    state.repo().execute(
      "UPDATE groups SET member_count = (SELECT COUNT(*) FROM group_members WHERE group_id = ?) WHERE id = ?",
      [@record.Int64(group_id), @record.Int64(group_id)],
    ),
  )
}

///|
pub async fn groups_for_user(
  state : AppState,
  user : @model.User,
) -> Array[@model.Group] raise @record.DbError {
  let loaded = state.repo().preload_many_to_many([user], @model.user_groups())
  loaded.get(user)
}

///|
fn group_visibility_label(visibility : Int64) -> String {
  match visibility {
    1 => "Members only"
    2 => "Staff only"
    _ => "Public"
  }
}

///|
fn group_card(_frame : @views.Frame, group : @model.Group) -> @view.VNode {
  @view.a(
    @views.safe_url("/g/" + group.slug),
    [
      @view.div([
        @view.span([@view.text(group.name)], attrs=[@view.attr_class("group-name")]),
        @view.span([
          @view.text(group.member_count.to_string() + " members"),
        ], attrs=[@view.attr_class("group-count")]),
      ], attrs=[@view.attr_class("group-card-head")]),
      @view.p([@view.text(group.bio)], attrs=[@view.attr_class("group-bio")]),
      @view.span([
        @view.text(group_visibility_label(group.visibility)),
      ], attrs=[@view.attr_class("group-visibility")]),
    ],
    attrs=[
      @view.attr_class("group-card"),
      @view.attr("style", "border-color: #" + group.color),
      @view.attr("data-group-card", group.slug),
    ],
  )
}

///|
pub fn groups_page(
  frame : @views.Frame,
  groups : Array[@model.Group],
) -> @view.VNode {
  let cards : Array[@view.VNode] = []
  for group in groups {
    cards.push(group_card(frame, group))
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Groups")]),
      @view.p([
        @view.text(
          "Join a group to follow its members, receive mentions and show a " +
          "membership badge on your profile.",
        ),
      ], attrs=[@view.attr_class("page-description")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div(cards, attrs=[@view.attr_class("group-grid")]),
  ]
  if frame.staff() {
    body.push(
      @view.p([
        @view.a(@views.safe_url("/admin/groups"), [
          @view.text("Manage groups"),
        ]),
      ], attrs=[@view.attr_class("admin-shortcut")]),
    )
  }
  @views.page(frame, "Groups", body)
}

///|
fn member_tile(_frame : @views.Frame, user : @model.User) -> @view.VNode {
  @view.div([
    @views.avatar(user, size="sm"),
    @view.div([
      @view.a(@views.safe_url("/u/" + user.username), [
        @view.text(user.name),
      ], attrs=[@view.attr("data-user-card", user.username)]),
      @view.span([
        @view.text("@"),
        @view.text(user.username),
      ], attrs=[@view.attr_class("member-handle")]),
    ], attrs=[@view.attr_class("member-main")]),
  ], attrs=[@view.attr_class("member-tile")])
}

///|
pub fn group_page(
  frame : @views.Frame,
  group : @model.Group,
  members : Array[@model.User],
  is_member : Bool,
  viewer : @model.User?,
) -> @view.VNode {
  let tiles : Array[@view.VNode] = []
  for user in members {
    tiles.push(member_tile(frame, user))
  }
  let actions : Array[@view.VNode] = []
  match viewer {
    Some(_) =>
      if is_member {
        actions.push(
          @view.form_with_csrf(@views.safe_url("/g/" + group.slug + "/leave"), frame.csrf_token(), [
            @view.button([@view.text("Leave group")], attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("button"),
            ]),
          ], http_method="delete"),
        )
      } else if group.visibility == 0L {
        actions.push(
          @view.form_with_csrf(@views.safe_url("/g/" + group.slug + "/join"), frame.csrf_token(), [
            @view.button([@view.text("Join group")], attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("button button-primary"),
            ]),
          ]),
        )
      }
    None => ()
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.div([
        @view.h1([@view.text(group.name)]),
        @view.span([
          @view.text(group_visibility_label(group.visibility)),
          @view.text(" · "),
          @view.text(group.member_count.to_string() + " members"),
        ], attrs=[@view.attr_class("group-meta")]),
      ]),
      @view.div(actions, attrs=[@view.attr_class("group-actions")]),
    ], attrs=[@view.attr_class("page-header group-header"), @view.attr("style", "border-top: 4px solid #" + group.color)]),
    @view.p([@view.text(group.bio)], attrs=[@view.attr_class("group-about")]),
    @view.h2([@view.text("Members")]),
    @view.div(tiles, attrs=[@view.attr_class("member-grid")]),
  ]
  @views.page(frame, group.name, body)
}

///|
pub fn group_page_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let slug = ctx.param_required("slug")
    let group = match group_by_slug(state, slug) {
      Some(value) => value
      None => raise @controller.NotFound(resource="group")
    }
    let mut is_member = false
    let mut allowed = group.visibility == 0L
    match viewer {
      Some(user) => {
        is_member = group_member(state, group.id, user.id)
        if is_member || user.admin || user.moderator || group.visibility == 0L {
          allowed = true
        }
      }
      None => ()
    }
    if !allowed {
      raise @controller.NotFound(resource="group")
    }
    let members = group_members(state, group.id)
    let frame = frame_for(state, ctx, viewer)
    ctx.html_ok(group_page(frame, group, members, is_member, viewer))
  }
}

///|
pub fn groups_page_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let groups = all_groups(state)
    let visible : Array[@model.Group] = []
    for group in groups {
      let mut show = group.visibility == 0L
      match viewer {
        Some(user) =>
          if user.admin || user.moderator || group_member(state, group.id, user.id) {
            show = true
          }
        None => ()
      }
      if show {
        visible.push(group)
      }
    }
    let frame = frame_for(state, ctx, viewer)
    ctx.html_ok(groups_page(frame, visible))
  }
}

///|
/// Joins a public group (staff may join any group).
pub fn join_group_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let group = match group_by_slug(state, ctx.param_required("slug")) {
      Some(value) => value
      None => raise @controller.NotFound(resource="group")
    }
    if group.visibility != 0L && !user.admin && !user.moderator {
      raise @controller.Forbidden("staff only")
    }
    let repo = state.repo()
    if !group_member(state, group.id, user.id) {
      let row : @model.GroupMember = {
        id: 0L,
        group_id: group.id,
        user_id: user.id,
        created_at: state.now_micros(),
      }
      ignore(repo.insert(@model.group_member_model(), row))
      refresh_group_count(state, group.id)
    }
    ctx.flash().notice("You joined " + group.name + ".")
    ctx.redirect_to("/g/" + group.slug)
  }
}

///|
pub fn leave_group_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let group = match group_by_slug(state, ctx.param_required("slug")) {
      Some(value) => value
      None => raise @controller.NotFound(resource="group")
    }
    ignore(
      state.repo().execute(
        "DELETE FROM group_members WHERE group_id = ? AND user_id = ?",
        [@record.Int64(group.id), @record.Int64(user.id)],
      ),
    )
    refresh_group_count(state, group.id)
    ctx.flash().notice("You left " + group.name + ".")
    ctx.redirect_to("/g/" + group.slug)
  }
}

//! Staff management.

///|
fn admin_group_row(group : @model.Group) -> @view.VNode {
  @view.tr([
    @view.td([
      @view.a(@views.safe_url("/g/" + group.slug), [
        @view.text(group.name),
      ]),
    ]),
    @view.td([@view.text(group.slug)]),
    @view.td([@view.text(group_visibility_label(group.visibility))]),
    @view.td([@view.text(group.member_count.to_string())]),
    @view.td([
      @view.a(@views.safe_url("/admin/groups/" + group.id.to_string()), [
        @view.text("Edit"),
      ]),
    ]),
  ], attrs=[@view.attr_class("admin-row")])
}

///|
pub fn admin_groups_page(
  frame : @views.Frame,
  groups : Array[@model.Group],
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for group in groups {
    rows.push(admin_group_row(group))
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Groups")]),
      @view.a(@views.safe_url("/admin"), [
        @view.text("Back to dashboard"),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div([
      @view.h2([@view.text("Create a group")]),
      @view.form_with_csrf(@views.safe_url("/admin/groups"), frame.csrf_token(), [
        @view.text_field("name", label=Some("Name"), errors~),
        @view.text_field("slug", label=Some("Slug (optional)")),
        @view.text_field("color", label=Some("Color"), value="0088CC"),
        @view.text_field("bio", label=Some("Description")),
        @view.select_field("visibility", [
          ("0", "Public"),
          ("1", "Members only"),
          ("2", "Staff only"),
        ], label=Some("Visibility")),
        @view.button([@view.text("Create group")], attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-primary"),
        ]),
      ], attrs=[@view.attr_class("stacked")]),
    ], attrs=[@view.attr_class("panel")]),
    @view.div([
      @view.h2([@view.text("All groups")]),
      @view.table([
        @view.thead([
          @view.tr([
            @view.th([@view.text("Name")]),
            @view.th([@view.text("Slug")]),
            @view.th([@view.text("Visibility")]),
            @view.th([@view.text("Members")]),
            @view.th([@view.text("")]),
          ]),
        ]),
        @view.tbody(rows),
      ], attrs=[@view.attr_class("table")]),
    ], attrs=[@view.attr_class("panel")]),
  ]
  @views.page(frame, "Groups", body)
}

///|
pub fn admin_groups_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let groups = all_groups(state)
    let frame = frame_for(state, ctx, Some(staff))
    ctx.html_ok(admin_groups_page(frame, groups, Map([])))
  }
}

///|
fn group_form_values(pairs : Array[(String, String)]) -> (String, String, String, String, Int64) {
  let name = form_text(pairs, "name").trim().to_owned()
  let mut slug = form_text(pairs, "slug").trim().to_owned()
  if slug.is_empty() {
    slug = @core.slugify(name)
  }
  let color = {
    let raw = form_text(pairs, "color").trim().replace_all(old="#", new="").to_owned()
    if raw.length() == 6 { raw } else { "0088CC" }
  }
  let bio = form_text(pairs, "bio").trim().to_owned()
  let visibility = match parse_int64(form_text(pairs, "visibility")) {
    Some(value) => if value >= 0L && value <= 2L { value } else { 0L }
    None => 0L
  }
  (name, slug, color, bio, visibility)
}

///|
pub fn create_group_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let pairs = ctx.form_pairs()
    let (name, slug, color, bio, visibility) = group_form_values(pairs)
    let errors : Array[(String, String)] = []
    if name.length() < 2 {
      errors.push(("name", "must be at least 2 characters"))
    }
    if slug.is_empty() {
      errors.push(("name", "must contain a latin letter or digit for the slug"))
    }
    let repo = state.repo()
    let existing = repo.all(
      @model.group_model(),
      conditions=[@record.where_eq("slug", @record.Text(slug))],
      limit=Some(1),
    )
    if !existing.is_empty() {
      errors.push(("slug", "is already taken"))
    }
    if !errors.is_empty() {
      return ctx.html(
        @http.Status::unprocessable_entity(),
        admin_groups_page(
          frame_for(state, ctx, Some(staff)),
          all_groups(state),
          @views.errors_map(errors),
        ),
      )
    }
    let row : @model.Group = {
      id: 0L,
      name,
      slug,
      color,
      bio,
      visibility,
      member_count: 0L,
      created_at: state.now_micros(),
    }
    let id = repo.insert(@model.group_model(), row) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    let created = match id {
      Some(value) => value
      None => 0L
    }
    if created > 0L && !staff.admin {
      ignore(
        repo.insert(
          @model.group_member_model(),
          {
            id: 0L,
            group_id: created,
            user_id: staff.id,
            created_at: state.now_micros(),
          },
        ),
      )
      refresh_group_count(state, created)
    }
    ctx.flash().notice("Group created.")
    ctx.redirect_to("/admin/groups")
  }
}

///|
pub fn admin_group_page_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let id = ctx.param_int("id") catch { _ => raise @controller.NotFound(resource="group") }
    let group = match group_by_id(state, id.to_int64()) {
      Some(value) => value
      None => raise @controller.NotFound(resource="group")
    }
    let members = group_members(state, group.id, limit=100)
    let frame = frame_for(state, ctx, Some(staff))
    ctx.html_ok(admin_group_page(frame, group, members, Map([])))
  }
}

///|
pub fn admin_group_page(
  frame : @views.Frame,
  group : @model.Group,
  members : Array[@model.User],
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let tiles : Array[@view.VNode] = []
  for user in members {
    tiles.push(
      @view.form_with_csrf(
        @views.safe_url("/admin/groups/" + group.id.to_string() + "/members/" + user.id.to_string()),
        frame.csrf_token(),
        [
          @view.a(@views.safe_url("/u/" + user.username), [
            @view.text("@" + user.username),
          ]),
          @view.button([@view.text("Remove")], attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("button button-small"),
          ]),
        ],
        http_method="delete",
        attrs=[@view.attr_class("member-tile")],
      ),
    )
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Edit " + group.name)]),
      @view.a(@views.safe_url("/g/" + group.slug), [
        @view.text("View public page"),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div([
      @view.form_with_csrf(
        @views.safe_url("/admin/groups/" + group.id.to_string()),
        frame.csrf_token(),
        [
          @view.text_field("name", label=Some("Name"), value=group.name, errors~),
          @view.text_field("slug", label=Some("Slug"), value=group.slug),
          @view.text_field("color", label=Some("Color"), value=group.color),
          @view.text_field("bio", label=Some("Description"), value=group.bio),
          @view.select_field("visibility", [
            ("0", "Public"),
            ("1", "Members only"),
            ("2", "Staff only"),
          ], label=Some("Visibility"), selected=Some(group.visibility.to_string())),
          @view.button([@view.text("Save group")], attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("button button-primary"),
          ]),
        ],
        http_method="patch",
        attrs=[@view.attr_class("stacked")],
      ),
    ], attrs=[@view.attr_class("panel")]),
    @view.div([
      @view.h2([@view.text("Add a member")]),
      @view.form_with_csrf(
        @views.safe_url("/admin/groups/" + group.id.to_string() + "/members"),
        frame.csrf_token(),
        [
          @view.text_field("username", label=Some("Username")),
          @view.button([@view.text("Add member")], attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("button"),
          ]),
        ],
        attrs=[@view.attr_class("inline-form")],
      ),
      @view.div(tiles, attrs=[@view.attr_class("member-grid")]),
    ], attrs=[@view.attr_class("panel")]),
    @view.form_with_csrf(
      @views.safe_url("/admin/groups/" + group.id.to_string()),
      frame.csrf_token(),
      [
        @view.button([@view.text("Delete group")], attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-danger"),
        ]),
      ],
      http_method="delete",
    ),
  ]
  @views.page(frame, "Edit group", body)
}

///|
pub fn update_group_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let id = ctx.param_int("id") catch { _ => raise @controller.NotFound(resource="group") }
    let group = match group_by_id(state, id.to_int64()) {
      Some(value) => value
      None => raise @controller.NotFound(resource="group")
    }
    let (name, slug, color, bio, visibility) = group_form_values(ctx.form_pairs())
    let errors : Array[(String, String)] = []
    if name.length() < 2 {
      errors.push(("name", "must be at least 2 characters"))
    }
    if slug.is_empty() {
      errors.push(("slug", "is required"))
    }
    if !errors.is_empty() {
      return ctx.html(
        @http.Status::unprocessable_entity(),
        admin_group_page(
          frame_for(state, ctx, Some(staff)),
          group,
          group_members(state, group.id),
          @views.errors_map(errors),
        ),
      )
    }
    ignore(
      state.repo().execute(
        "UPDATE groups SET name = ?, slug = ?, color = ?, bio = ?, visibility = ? WHERE id = ?",
        [
          @record.Text(name),
          @record.Text(slug),
          @record.Text(color),
          @record.Text(bio),
          @record.Int64(visibility),
          @record.Int64(group.id),
        ],
      ),
    )
    ctx.flash().notice("Group updated.")
    ctx.redirect_to("/admin/groups/" + group.id.to_string())
  }
}

///|
pub fn delete_group_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    ignore(require_staff(state, ctx.request()))
    let id = ctx.param_int("id") catch { _ => raise @controller.NotFound(resource="group") }
    let group_id = id.to_int64()
    ignore(
      state.repo().execute(
        "DELETE FROM group_members WHERE group_id = ?",
        [@record.Int64(group_id)],
      ),
    )
    ignore(
      state.repo().execute(
        "DELETE FROM groups WHERE id = ?",
        [@record.Int64(group_id)],
      ),
    )
    ctx.flash().notice("Group deleted.")
    ctx.redirect_to("/admin/groups")
  }
}

///|
pub fn add_group_member_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    ignore(require_staff(state, ctx.request()))
    let id = ctx.param_int("id") catch { _ => raise @controller.NotFound(resource="group") }
    let group_id = id.to_int64()
    let username = form_text(ctx.form_pairs(), "username").trim().to_owned()
    let user = match user_by_username(state, username) {
      Some(value) => value
      None => {
        ctx.flash().alert("No user named @" + username + ".")
        return ctx.redirect_to("/admin/groups/" + group_id.to_string())
      }
    }
    if !group_member(state, group_id, user.id) {
      ignore(
        state.repo().insert(
          @model.group_member_model(),
          {
            id: 0L,
            group_id,
            user_id: user.id,
            created_at: state.now_micros(),
          },
        ),
      )
      refresh_group_count(state, group_id)
    }
    ctx.flash().notice("Added @" + user.username + ".")
    ctx.redirect_to("/admin/groups/" + group_id.to_string())
  }
}

///|
pub fn remove_group_member_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    ignore(require_staff(state, ctx.request()))
    let id = ctx.param_int("id") catch { _ => raise @controller.NotFound(resource="group") }
    let user_id = ctx.param_int("user_id") catch {
      _ => raise @controller.NotFound(resource="user")
    }
    ignore(
      state.repo().execute(
        "DELETE FROM group_members WHERE group_id = ? AND user_id = ?",
        [@record.Int64(id.to_int64()), @record.Int64(user_id.to_int64())],
      ),
    )
    refresh_group_count(state, id.to_int64())
    ctx.flash().notice("Member removed.")
    ctx.redirect_to("/admin/groups/" + id.to_string())
  }
}
