//! Badges: the public badge directory, automatic grants and staff tools.

///|
pub async fn all_badges(state : AppState) -> Array[@model.Badge] raise @record.DbError {
  state.repo().all(@model.badge_model(), order=Some("badge_type"))
}

///|
pub async fn badge_by_slug(
  state : AppState,
  slug : String,
) -> @model.Badge? raise @record.DbError {
  let rows = state.repo().all(
    @model.badge_model(),
    conditions=[@record.where_eq("slug", @record.Text(slug))],
    limit=Some(1),
  )
  match rows {
    [badge, ..] => Some(badge)
    [] => None
  }
}

///|
pub async fn badge_by_id(
  state : AppState,
  id : Int64,
) -> @model.Badge? raise @record.DbError {
  state.repo().find(@model.badge_model(), id)
}

///|
pub async fn grant_badge(
  state : AppState,
  user_id : Int64,
  slug : String,
) -> Bool raise @record.DbError {
  let badge = match badge_by_slug(state, slug) {
    Some(value) => value
    None => return false
  }
  let existing = state.repo().all(
    @model.user_badge_model(),
    conditions=[
      @record.where_eq("badge_id", @record.Int64(badge.id)),
      @record.where_eq("user_id", @record.Int64(user_id)),
    ],
    limit=Some(1),
  )
  if !existing.is_empty() {
    return false
  }
  ignore(
    state.repo().insert(
      @model.user_badge_model(),
      {
        id: 0L,
        badge_id: badge.id,
        user_id,
        granted_at: state.now_micros(),
      },
    ),
  )
  true
}

///|
pub async fn badges_for_user(
  state : AppState,
  user : @model.User,
) -> Array[@model.Badge] raise @record.DbError {
  let loaded = state.repo().preload_many_to_many([user], @model.user_badges_many())
  loaded.get(user)
}

///|
/// Holder map for every badge, loaded in two queries.
pub async fn badge_holders(
  state : AppState,
) -> Map[Int64, Array[@model.User]] raise @record.DbError {
  let repo = state.repo()
  let grants = repo.all(@model.user_badge_model())
  let ids : Array[@record.SqlValue] = []
  for grant in grants {
    if !ids.contains(@record.Int64(grant.user_id)) {
      ids.push(@record.Int64(grant.user_id))
    }
  }
  let users : Map[Int64, @model.User] = Map([])
  if !ids.is_empty() {
    for user in repo.all(
      @model.user_model(),
      conditions=[@record.where_in("id", ids)],
    ) {
      users[user.id] = user
    }
  }
  let holders : Map[Int64, Array[@model.User]] = Map([])
  for grant in grants {
    match users.get(grant.user_id) {
      Some(user) => {
        let current = holders.get(grant.badge_id).unwrap_or([])
        let next : Array[@model.User] = []
        for item in current {
          next.push(item)
        }
        next.push(user)
        holders[grant.badge_id] = next
      }
      None => ()
    }
  }
  holders
}

///|
pub fn badge_type_label(badge_type : Int64) -> String {
  match badge_type {
    1 => "Gold"
    2 => "Silver"
    _ => "Bronze"
  }
}

///|
pub fn badge_type_class(badge_type : Int64) -> String {
  match badge_type {
    1 => "badge-gold"
    2 => "badge-silver"
    _ => "badge-bronze"
  }
}

///|
pub fn badge_chip(badge : @model.Badge) -> @view.VNode {
  @view.span([
    @view.text(badge.name),
  ], attrs=[
    @view.attr_class("badge-chip " + badge_type_class(badge.badge_type)),
    @view.attr("title", badge.description),
  ])
}

///|
fn badge_card(
  _frame : @views.Frame,
  badge : @model.Badge,
  holders : Array[@model.User],
) -> @view.VNode {
  let faces : Array[@view.VNode] = []
  let mut shown = 0
  for user in holders {
    if shown >= 8 {
      break
    }
    faces.push(@views.avatar(user, size="xs"))
    shown = shown + 1
  }
  @view.div([
    @view.div([
      @view.span([@view.text(badge.icon)], attrs=[
        @view.attr_class("badge-icon " + badge_type_class(badge.badge_type)),
      ]),
      @view.div([
        @view.h3([@view.text(badge.name)]),
        @view.span([@view.text(badge_type_label(badge.badge_type))], attrs=[
          @view.attr_class("badge-tier"),
        ]),
      ]),
    ], attrs=[@view.attr_class("badge-card-head")]),
    @view.p([@view.text(badge.description)], attrs=[@view.attr_class("badge-description")]),
    @view.div(faces, attrs=[@view.attr_class("badge-faces")]),
    @view.p([
      @view.text(holders.length().to_string() + " awarded"),
    ], attrs=[@view.attr_class("badge-awarded")]),
  ], attrs=[@view.attr_class("badge-card")])
}

///|
pub fn badges_page(
  frame : @views.Frame,
  badges : Array[@model.Badge],
  holders : Map[Int64, Array[@model.User]],
) -> @view.VNode {
  let cards : Array[@view.VNode] = []
  for badge in badges {
    cards.push(badge_card(frame, badge, holders.get(badge.id).unwrap_or([])))
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Badges")]),
      @view.p([
        @view.text(
          "Badges recognise contributions. Some are granted automatically " +
          "as you take part, others are awarded by staff.",
        ),
      ], attrs=[@view.attr_class("page-description")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div(cards, attrs=[@view.attr_class("badge-grid")]),
  ]
  if frame.staff() {
    body.push(
      @view.p([
        @view.a(@views.safe_url("/admin/badges"), [@view.text("Manage badges")]),
      ], attrs=[@view.attr_class("admin-shortcut")]),
    )
  }
  @views.page(frame, "Badges", body)
}

///|
pub fn badges_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let badges = all_badges(state)
    let holders = badge_holders(state)
    let frame = frame_for(state, ctx, viewer)
    ctx.html_ok(badges_page(frame, badges, holders))
  }
}

//! Staff management.

///|
fn admin_badge_row(
  frame : @views.Frame,
  badge : @model.Badge,
  holders : Array[@model.User],
) -> @view.VNode {
  let grants : Array[@view.VNode] = []
  for user in holders {
    grants.push(
      @view.form_with_csrf(
        @views.safe_url(
          "/admin/badges/" + badge.id.to_string() + "/users/" + user.id.to_string(),
        ),
        frame.csrf_token,
        [
          @view.span([@view.text("@" + user.username)], attrs=[
            @view.attr_class("grant-name"),
          ]),
          @view.button([@view.text("Revoke")], attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("button button-small"),
          ]),
        ],
        http_method="delete",
        attrs=[@view.attr_class("grant-row")],
      ),
    )
  }
  @view.tr([
    @view.td([@view.text(badge.name)]),
    @view.td([@view.text(badge_type_label(badge.badge_type))]),
    @view.td([@view.text(badge.description)]),
    @view.td(grants),
  ], attrs=[@view.attr_class("admin-row")])
}

///|
pub fn admin_badges_page(
  frame : @views.Frame,
  badges : Array[@model.Badge],
  holders : Map[Int64, Array[@model.User]],
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  let options : Array[(String, String)] = []
  for badge in badges {
    rows.push(admin_badge_row(frame, badge, holders.get(badge.id).unwrap_or([])))
    options.push((badge.id.to_string(), badge.name))
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Badges")]),
      @view.a(@views.safe_url("/admin"), [
        @view.text("Back to dashboard"),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div([
      @view.h2([@view.text("Create a badge")]),
      @view.form_with_csrf(@views.safe_url("/admin/badges"), frame.csrf_token, [
        @view.text_field("name", label=Some("Name"), errors~),
        @view.text_field("slug", label=Some("Slug (optional)")),
        @view.text_field("icon", label=Some("Icon (short text)"), value="award"),
        @view.text_field("color", label=Some("Color"), value="E45735"),
        @view.text_field("description", label=Some("Description")),
        @view.select_field("badge_type", [
          ("1", "Gold"),
          ("2", "Silver"),
          ("3", "Bronze"),
        ], label=Some("Tier")),
        @view.button([@view.text("Create badge")], attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-primary"),
        ]),
      ], attrs=[@view.attr_class("stacked")]),
    ], attrs=[@view.attr_class("panel")]),
    @view.div([
      @view.h2([@view.text("Grant a badge")]),
      @view.form_with_csrf(@views.safe_url("/admin/badges/grant"), frame.csrf_token, [
        @view.select_field("badge_id", options, label=Some("Badge")),
        @view.text_field("username", label=Some("Username")),
        @view.button([@view.text("Grant")], attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button"),
        ]),
      ], attrs=[@view.attr_class("inline-form")]),
    ], attrs=[@view.attr_class("panel")]),
    @view.div([
      @view.h2([@view.text("All badges")]),
      @view.table([
        @view.thead([
          @view.tr([
            @view.th([@view.text("Name")]),
            @view.th([@view.text("Tier")]),
            @view.th([@view.text("Description")]),
            @view.th([@view.text("Awarded")]),
          ]),
        ]),
        @view.tbody(rows),
      ], attrs=[@view.attr_class("table")]),
    ], attrs=[@view.attr_class("panel")]),
  ]
  @views.page(frame, "Badges", body)
}

///|
pub fn admin_badges_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let badges = all_badges(state)
    let holders = badge_holders(state)
    let frame = frame_for(state, ctx, Some(staff))
    ctx.html_ok(admin_badges_page(frame, badges, holders, Map([])))
  }
}

///|
pub fn create_badge_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let pairs = ctx.form_pairs()
    let name = form_text(pairs, "name").trim().to_owned()
    let mut slug = form_text(pairs, "slug").trim().to_owned()
    if slug.is_empty() {
      slug = @core.slugify(name)
    }
    let icon = {
      let value = form_text(pairs, "icon").trim()
      if value.is_empty() { "award" } else { value.to_owned() }
    }
    let color = {
      let value = form_text(pairs, "color").trim().replace_all(old="#", new="").to_owned()
      if value.length() == 6 { value } else { "E45735" }
    }
    let description = form_text(pairs, "description").trim().to_owned()
    let badge_type = match parse_int64(form_text(pairs, "badge_type")) {
      Some(value) => if value >= 1L && value <= 3L { value } else { 3L }
      None => 3L
    }
    let errors : Array[(String, String)] = []
    if name.length() < 2 {
      errors.push(("name", "must be at least 2 characters"))
    }
    if slug.is_empty() {
      errors.push(("name", "must contain a latin letter or digit for the slug"))
    }
    if !errors.is_empty() {
      return ctx.html(
        @http.Status::unprocessable_entity(),
        admin_badges_page(
          frame_for(state, ctx, Some(staff)),
          all_badges(state),
          badge_holders(state),
          @views.errors_map(errors),
        ),
      )
    }
    ignore(
      state.repo().insert(
        @model.badge_model(),
        {
          id: 0L,
          name,
          slug,
          description,
          icon,
          color,
          badge_type,
          created_at: state.now_micros(),
        },
      ),
    )
    ctx.flash().notice("Badge created.")
    ctx.redirect_to("/admin/badges")
  }
}

///|
pub fn grant_badge_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    ignore(require_staff(state, ctx.request()))
    let pairs = ctx.form_pairs()
    let badge_id = match parse_int64(form_text(pairs, "badge_id")) {
      Some(value) => value
      None => 0L
    }
    let username = form_text(pairs, "username").trim().to_owned()
    let user = match user_by_username(state, username) {
      Some(value) => value
      None => {
        ctx.flash().alert("No user named @" + username + ".")
        return ctx.redirect_to("/admin/badges")
      }
    }
    let badge = match badge_by_id(state, badge_id) {
      Some(value) => value
      None => {
        ctx.flash().alert("Pick a badge first.")
        return ctx.redirect_to("/admin/badges")
      }
    }
    if grant_badge(state, user.id, badge.slug) {
      ctx.flash().notice("Awarded " + badge.name + " to @" + user.username + ".")
    } else {
      ctx.flash().notice("@" + user.username + " already has that badge.")
    }
    ctx.redirect_to("/admin/badges")
  }
}

///|
pub fn revoke_badge_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    ignore(require_staff(state, ctx.request()))
    let badge_id = ctx.param_int("id") catch {
      _ => raise @controller.NotFound(resource="badge")
    }
    let user_id = ctx.param_int("user_id") catch {
      _ => raise @controller.NotFound(resource="user")
    }
    ignore(
      state.repo().execute(
        "DELETE FROM user_badges WHERE badge_id = ? AND user_id = ?",
        [
          @record.Int64(badge_id.to_int64()),
          @record.Int64(user_id.to_int64()),
        ],
      ),
    )
    ctx.flash().notice("Badge revoked.")
    ctx.redirect_to("/admin/badges")
  }
}
