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
pub fn badges_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let badges = all_badges(state)
    let holders = badge_holders(state)
    let frame = frame_for(state, ctx, viewer)
    ctx.html_ok(@views.badges_page(frame, view_badges(badges), view_holder_map(holders)))
  }
}

//! Staff management.

///|
pub fn admin_badges_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let badges = all_badges(state)
    let holders = badge_holders(state)
    let frame = frame_for(state, ctx, Some(staff))
    ctx.html_ok(@views.admin_badges_page(frame, view_badges(badges), view_holder_map(holders), Map([])))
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
        @views.admin_badges_page(
          frame_for(state, ctx, Some(staff)),
          view_badges(all_badges(state)),
          view_holder_map(badge_holders(state)),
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
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashBadgeCreated))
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
        ctx.flash().alert(t_args_req_key(ctx.request(), @gen.I18nKey::ServerFlashNoUserNamed, Map([("username", username)])))
        return ctx.redirect_to("/admin/badges")
      }
    }
    let badge = match badge_by_id(state, badge_id) {
      Some(value) => value
      None => {
        ctx.flash().alert(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashPickBadge))
        return ctx.redirect_to("/admin/badges")
      }
    }
    if grant_badge(state, user.id, badge.slug) {
      ctx.flash().notice(t_args_req_key(ctx.request(), @gen.I18nKey::ServerFlashBadgeAwarded, Map([("badge", badge.name), ("username", user.username)])))
    } else {
      ctx.flash().notice(t_args_req_key(ctx.request(), @gen.I18nKey::ServerFlashBadgeAlreadyOwned, Map([("username", user.username)])))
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
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashBadgeRevoked))
    ctx.redirect_to("/admin/badges")
  }
}
