//! Signup, login, logout and profile actions.

///|
fn valid_username(value : String) -> Bool {
  if value.length() < 3 || value.length() > 20 {
    return false
  }
  let mut ok = true
  for ch in value {
    match ch {
      'a'..<='z' | '0'..<='9' | '_' | '-' => ()
      _ => ok = false
    }
  }
  ok
}

///|
fn valid_email(value : String) -> Bool {
  let at = value.find("@")
  match at {
    Some(index) =>
      index.to_int() > 0 &&
      value.contains(".") &&
      index.to_int() < value.length() - 1
    None => false
  }
}

///|
/// Only same site paths are accepted as a post login target.
fn safe_next(value : String) -> String {
  if value.has_prefix("/") && !value.has_prefix("//") && !value.contains("\\") {
    value
  } else {
    "/latest"
  }
}

///|
async fn lookup_login(
  state : AppState,
  identity : String,
) -> @model.User? raise @record.DbError {
  let value = identity.trim().to_lower().to_owned()
  let repo = state.repo()
  let rows = repo.all(
    @model.user_model(),
    conditions=[@model.user_username.eq(@record.Text(value))],
    limit=Some(1),
  )
  match rows {
    [user, ..] => Some(user)
    [] => {
      let by_email = repo.all(
        @model.user_model(),
        conditions=[@record.where_eq("email", @record.Text(value))],
        limit=Some(1),
      )
      match by_email {
        [user, ..] => Some(user)
        [] => None
      }
    }
  }
}

///|
pub fn signup_form_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let frame = frame_for(state, ctx, viewer)
    let values = @views.SignupValues::{
      username: "",
      email: "",
      name: "",
      invite: "",
    }
    ctx.html_ok(@views.signup_page(frame, values, Map([])))
  }
}

///|
pub fn signup_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let pairs = ctx.form_pairs()
    let username = form_text(pairs, "username").trim().to_lower().to_owned()
    let email = form_text(pairs, "email").trim().to_lower().to_owned()
    let name = form_text(pairs, "name").trim().to_owned()
    let password = form_text(pairs, "password")
    let invite_code = form_text(pairs, "invite").trim().to_owned()
    let values = @views.SignupValues::{ username, email, name, invite: invite_code }
    let errors : Array[(String, String)] = []
    let mut invite_ok = true
    if !invite_code.is_empty() {
      let found = state.repo().all(
        @model.invite_model(),
        conditions=[@record.where_eq("code", @record.Text(invite_code))],
        limit=Some(1),
      ) catch {
        _ => []
      }
      invite_ok = match found {
        [invite, ..] => invite.uses_left > 0L
        [] => false
      }
      if !invite_ok {
        errors.push(("invite", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorInviteInvalid)))
      }
    }
    if !valid_username(username) {
      errors.push(("username", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorUsernameInvalid)))
    }
    if !valid_email(email) {
      errors.push(("email", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorEmailInvalid)))
    }
    if password.length() < 8 {
      errors.push(("password", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorPasswordTooShort)))
    }
    if !errors.is_empty() {
      let frame = frame_for(state, ctx, viewer)
      return ctx.html(
        @http.Status::unprocessable_entity(),
        @views.signup_page(frame, values, @views.errors_map(errors)),
      )
    }
    let now = state.now_micros()
    let hashed = state.hasher().hash(password) catch {
      err => raise @controller.Conflict(@auth.AuthError::message(err))
    }
    let row : @model.User = {
      id: 0L,
      username,
      email,
      name: if name.is_empty() { username } else { name },
      password_hash: hashed,
      bio: "",
      location: "",
      website: "",
      admin: false,
      moderator: false,
      trust_level: 0L,
      topic_count: 0L,
      post_count: 0L,
      likes_given: 0L,
      likes_received: 0L,
      email_level: 1L,
      notification_prefs: "",
      created_at: now,
      last_seen_at: now,
      silenced_until: 0L,
      suspended_until: 0L,
      warnings: 0L,
      approved: 1L,
    }
    let created = try {
      state.repo().insert(@model.user_model(), row)
    } catch {
      @record.UniqueViolation(_) =>
        raise @controller.UnprocessableEntity(errors=@views.errors_map([
          ("username", "is already taken"),
        ]))
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    match created {
      Some(id) => {
        ignore(
          state.repo().execute("UPDATE users SET approved = FALSE WHERE id = ?", [
            @record.Int64(id),
          ]),
        )
        if !invite_code.is_empty() && invite_ok {
          ignore(
            state.repo().execute(
              "UPDATE invites SET uses_left = uses_left - 1 WHERE code = ?",
              [@record.Text(invite_code)],
            ),
          )
        }
        sign_in(state, ctx.request(), id)
        ignore(grant_badge(state, id, "welcome") catch { _ => false })
        ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashWelcome))
        ctx.redirect_to("/latest")
      }
      None =>
        ctx.html(
          @http.Status::unprocessable_entity(),
          @views.signup_page(
            frame_for(state, ctx, viewer),
            values,
            @views.errors_map([("username", "could not be stored")]),
          ),
        )
    }
  }
}

///|
pub fn login_form_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let next = safe_next(ctx.query_param("next").unwrap_or("/latest"))
    let frame = frame_for(state, ctx, viewer)
    ctx.html_ok(@views.login_page(frame, "", next, false))
  }
}

///|
pub fn login_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let pairs = ctx.form_pairs()
    let identity = form_text(pairs, "identity").trim().to_owned()
    let password = form_text(pairs, "password")
    let next = safe_next(form_text(pairs, "next"))
    let found = lookup_login(state, identity) catch { _ => None }
    let matched = match found {
      Some(user) =>
        if state.hasher().verify_or_dummy(password, Some(user.password_hash)) {
          Some(user)
        } else {
          None
        }
      None => {
        ignore(state.hasher().verify_or_dummy(password, None))
        None
      }
    }
    match matched {
      Some(user) => {
        if user.suspended_until > state.now_micros() {
          raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorSuspendedLogin))
        }
        sign_in(state, ctx.request(), user.id)
        ignore(refresh_trust_level(state, user) catch { _ => user.trust_level })
        ctx.flash().notice(t_args_req_key(ctx.request(), @gen.I18nKey::ServerFlashSignedIn, Map([("username", user.username)])))
        ctx.redirect_to(next)
      }
      None => {
        let frame = frame_for(state, ctx, viewer)
        ctx.html(
          @http.Status::unauthorized(),
          @views.login_page(frame, identity, next, true),
        )
      }
    }
  }
}

///|
pub fn logout_action() -> @controller.Action[AppState] {
  fn(ctx) {
    let state = ctx.state()
    sign_out(ctx.request())
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashSignedOut))
    ignore(state)
    ctx.redirect_to("/latest")
  }
}

///|
pub async fn user_by_username(
  state : AppState,
  username : String,
) -> @model.User? raise @record.DbError {
  let rows = state.repo().all(
    @model.user_model(),
    conditions=[@model.user_username.eq(@record.Text(username.to_lower()))],
    limit=Some(1),
  )
  match rows {
    [user, ..] => Some(user)
    [] => None
  }
}

///|
pub fn profile_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let username = ctx.param_required("username") catch {
      _ => raise @controller.InvalidParam(field="username", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorIsRequired))
    }
    let user = user_by_username(state, username) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    let user = match user {
      Some(value) => value
      None => raise @controller.NotFound(resource="user")
    }
    let topics = state.repo().all(
      @model.topic_model(),
      conditions=[
        @record.where_eq("user_id", @record.Int64(user.id)),
        @record.where_eq("deleted", @record.Bool(false)),
        @record.where_ne("archetype", @record.Text("private_message")),
      ],
      order=Some("created_at"),
      direction=@record.Desc,
      limit=Some(5),
    )
    let posts = state.repo().all(
      @model.post_model(),
      conditions=[
        @record.where_eq("user_id", @record.Int64(user.id)),
        @record.where_eq("deleted", @record.Bool(false)),
      ],
      order=Some("created_at"),
      direction=@record.Desc,
      limit=Some(8),
    )
    let topic_ids : Array[@record.SqlValue] = []
    for post in posts {
      if !topic_ids.contains(@record.Int64(post.topic_id)) {
        topic_ids.push(@record.Int64(post.topic_id))
      }
    }
    let titles : Map[Int64, String] = Map([])
    let topics_by_id : Map[Int64, @model.Topic] = Map([])
    if !topic_ids.is_empty() {
      let related = state.repo().all(
        @model.topic_model(),
        conditions=[@record.where_in("id", topic_ids)],
      )
      for topic in related {
        titles[topic.id] = topic.title
        topics_by_id[topic.id] = topic
      }
    }
    ignore(refresh_trust_level(state, user))
    let refreshed = match state.repo().find(@model.user_model(), user.id) {
      Some(value) => value
      None => user
    }
    let groups = groups_for_user(state, refreshed)
    let badges = badges_for_user(state, refreshed)
    let progress = @views.trust_progress(view_author(refreshed), state.now_micros())
    let muted = match viewer {
      Some(value) => muted_between(state, value.id, refreshed.id)
      None => false
    }
    let frame = frame_for(state, ctx, viewer)
    let activity = @views.ProfileActivity::{
      topics: view_topics(topics),
      posts: view_posts(posts),
      topic_titles: titles,
      topics_by_id: view_topic_map(topics_by_id),
    }
    ctx.html_ok(@views.profile_page(
      frame,
      view_author(refreshed),
      activity,
      view_groups(groups),
      view_badges(badges),
      progress,
      muted~,
    ))
  }
}

///|
pub fn preferences_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let viewer = Some(user)
    let frame = frame_for(state, ctx, viewer)
    let values = @views.PreferenceValues::{
      name: user.name,
      bio: user.bio,
      location: user.location,
      website: user.website,
    }
    ctx.html_ok(@views.preferences_page(frame, values, Map([])))
  }
}

///|
pub fn update_preferences_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let viewer = Some(user)
    let pairs = ctx.form_pairs()
    let name = form_text(pairs, "name").trim().to_owned()
    let bio = form_text(pairs, "bio").trim().to_owned()
    let location = form_text(pairs, "location").trim().to_owned()
    let mut website = form_text(pairs, "website").trim().to_owned()
    if !website.is_empty() && !website.has_prefix("http://") &&
      !website.has_prefix("https://") {
      website = "https://" + website
    }
    let errors : Array[(String, String)] = []
    if website.length() > 300 {
      errors.push(("website", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorWebsiteTooLong)))
    }
    if bio.length() > 2000 {
      errors.push(("bio", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorBioTooLong)))
    }
    if name.length() > 80 {
      errors.push(("name", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNameTooLong)))
    }
    let values = @views.PreferenceValues::{ name, bio, location, website }
    if !errors.is_empty() {
      return ctx.html(
        @http.Status::unprocessable_entity(),
        @views.preferences_page(
          frame_for(state, ctx, viewer),
          values,
          @views.errors_map(errors),
        ),
      )
    }
    ignore(
      state.repo().execute(
        "UPDATE users SET name = ?, bio = ?, location = ?, website = ? WHERE id = ?",
        [
          @record.Text(if name.is_empty() { user.username } else { name }),
          @record.Text(bio),
          @record.Text(location),
          @record.Text(website),
          @record.Int64(user.id),
        ],
      ),
    )
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashPreferencesSaved))
    ctx.redirect_to("/u/" + user.username)
  }
}

///|
pub async fn target_user_by_username(
  state : AppState,
  ctx : @controller.Context[AppState],
) -> @model.User raise @controller.ControllerError {
  let username = match ctx.param("username") {
    Some(value) => value
    None => raise @controller.NotFound(resource="user")
  }
  let rows = state.repo().all(
    @model.user_model(),
    conditions=[@record.where_eq("username", @record.Text(username))],
    limit=Some(1),
  ) catch {
    err => raise @controller.Conflict(@record.DbError::message(err))
  }
  match rows {
    [user, ..] => user
    [] => raise @controller.NotFound(resource="user")
  }
}

///|
pub fn mute_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = require_user(state, ctx.request())
    let target = target_user_by_username(state, ctx)
    if target.id == viewer.id {
      raise @controller.InvalidParam(
        field="username",
        message="you cannot mute yourself",
      )
    }
    let existing = muted_between(state, viewer.id, target.id)
    if !existing {
      let row : @model.MutedUser = {
        id: 0L,
        user_id: viewer.id,
        muted_user_id: target.id,
        created_at: state.now_micros(),
      }
      let _inserted = state.repo().insert(@model.muted_user_model(), row) catch {
        _ => None
      }
    }
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashUserMuted))
    ctx.redirect_to("/u/" + target.username)
  }
}

///|
pub fn unmute_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = require_user(state, ctx.request())
    let target = target_user_by_username(state, ctx)
    ignore(
      state.repo().execute(
        "DELETE FROM muted_users WHERE user_id = ? AND muted_user_id = ?",
        [@record.Int64(viewer.id), @record.Int64(target.id)],
      ),
    )
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashUserUnmuted))
    ctx.redirect_to("/u/" + target.username)
  }
}
