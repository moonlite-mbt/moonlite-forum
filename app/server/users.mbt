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
) -> @gen.User? raise @record.DbError {
  let value = identity.trim().to_lower().to_owned()
  let repo = state.repo()
  let rows = repo.all(
    @gen.user_model(),
    conditions=[@gen.user_username.eq(@record.Text(value))],
    limit=Some(1),
  )
  match rows {
    [user, ..] => Some(user)
    [] => {
      let by_email = repo.all(
        @gen.user_model(),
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
    let settings = load_site_settings(state)
    let frame = frame_for(state, ctx, viewer)
    let values = @views.SignupValues::{
      username: "",
      email: "",
      name: "",
      invite: "",
    }
    ctx.html_ok(
      @views.signup_page(frame, values, Map([]), invite_only=settings.invite_only),
    )
  }
}

///|
pub fn signup_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let settings = load_site_settings(state)
    let pairs = ctx.form_pairs()
    let username = form_text(pairs, "username").trim().to_lower().to_owned()
    let email = form_text(pairs, "email").trim().to_lower().to_owned()
    let name = form_text(pairs, "name").trim().to_owned()
    let password = form_text(pairs, "password")
    let invite_code = form_text(pairs, "invite").trim().to_owned()
    let values = @views.SignupValues::{ username, email, name, invite: invite_code }
    let errors : Array[(String, String)] = []
    let mut invite_ok = true
    if settings.invite_only && invite_code.is_empty() {
      invite_ok = false
      errors.push(("invite", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorInviteRequired)))
    } else if !invite_code.is_empty() {
      let found = state.repo().all(
        @gen.invite_model(),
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
        @views.signup_page(
          frame,
          values,
          @views.errors_map(errors),
          invite_only=settings.invite_only,
        ),
      )
    }
    let now = state.now_micros()
    let hashed = state.hasher().hash(password) catch {
      err => raise @controller.Conflict(@auth.AuthError::message(err))
    }
    let row : @gen.User = {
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
      solutions_count: 0L,
      avatar_upload_id: 0L,
      title: "",
      totp_secret: "",
      totp_enabled: false,
      session_version: 1L,
    }
    let created = try {
      state.repo().insert(@gen.user_model(), row)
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
        sign_in(state, ctx.request(), id, session_version=1L)
        ignore(grant_badge(state, id, "welcome") catch { _ => false })
        dispatch_webhook_event(
          state,
          "user_created",
          Json::object(
            Map([
              ("user_id", Json::number(id.to_double())),
              ("username", Json::string(username)),
              ("name", Json::string(if name.is_empty() { username } else { name })),
            ]),
          ),
        )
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
            invite_only=settings.invite_only,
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
        if user.totp_enabled && !user.totp_secret.is_empty() {
          match @security.current_session(ctx.request()) {
            Some(handle) => {
              handle.remove(session_user_key)
              handle.remove(session_ver_key)
              handle.set("pending_2fa_user_id", user.id.to_string())
              handle.set("pending_2fa_next", next)
            }
            None => ()
          }
          return ctx.redirect_to("/login/2fa")
        }
        sign_in(state, ctx.request(), user.id, session_version=user.session_version)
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
pub fn login_2fa_form_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let pending_id = match @security.current_session(ctx.request()) {
      Some(handle) =>
        match handle.get("pending_2fa_user_id") {
          Some(raw) => parse_int64(raw)
          None => None
        }
      None => None
    }
    if pending_id is None {
      return ctx.redirect_to("/login")
    }
    let frame = frame_for(state, ctx, None)
    ctx.html_ok(@views.login_2fa_page(frame, false))
  }
}

///|
pub fn login_2fa_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let session = match @security.current_session(ctx.request()) {
      Some(handle) => handle
      None => return ctx.redirect_to("/login")
    }
    let pending_uid = match session.get("pending_2fa_user_id") {
      Some(raw) =>
        match parse_int64(raw) {
          Some(id) => id
          None => return ctx.redirect_to("/login")
        }
      None => return ctx.redirect_to("/login")
    }
    let next = safe_next(session.get("pending_2fa_next").unwrap_or("/latest"))
    let user = match (state.repo().find(@gen.user_model(), pending_uid) catch { _ => None }) {
      Some(u) => u
      None => {
        session.remove("pending_2fa_user_id")
        session.remove("pending_2fa_next")
        return ctx.redirect_to("/login")
      }
    }
    let pairs = ctx.form_pairs()
    let code = form_text(pairs, "code")
    let now_secs = state.now_micros() / 1000000L
    if !verify_totp(user.totp_secret, code, now_secs, window=1) {
      let frame = frame_for(state, ctx, None)
      return ctx.html(@http.Status::unauthorized(), @views.login_2fa_page(frame, true))
    }
    session.remove("pending_2fa_user_id")
    session.remove("pending_2fa_next")
    sign_in(state, ctx.request(), user.id, session_version=user.session_version)
    ignore(refresh_trust_level(state, user) catch { _ => user.trust_level })
    ctx.flash().notice(t_args_req_key(ctx.request(), @gen.I18nKey::ServerFlashSignedIn, Map([("username", user.username)])))
    ctx.redirect_to(next)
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
) -> @gen.User? raise @record.DbError {
  let rows = state.repo().all(
    @gen.user_model(),
    conditions=[@gen.user_username.eq(@record.Text(username.to_lower()))],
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
      @gen.topic_model(),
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
      @gen.post_model(),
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
    let topics_by_id : Map[Int64, @gen.Topic] = Map([])
    if !topic_ids.is_empty() {
      let related = state.repo().all(
        @gen.topic_model(),
        conditions=[@record.where_in("id", topic_ids)],
      )
      for topic in related {
        titles[topic.id] = topic.title
        topics_by_id[topic.id] = topic
      }
    }
    ignore(refresh_trust_level(state, user))
    let refreshed = match state.repo().find(@gen.user_model(), user.id) {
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
async fn allowed_title_options(
  state : AppState,
  req : @http.Request,
  user : @gen.User,
) -> (Array[(String, String)], Array[String]) {
  let settings = load_site_settings(state)
  let loc = locale_for(req, default_locale=settings.default_locale)
  let none_label = i18n_for(loc).t_msg(@gen.I18nKey::UsersPrefsTitleNone)
  let options : Array[(String, String)] = [("", none_label)]
  let allowed : Array[String] = [""]
  let groups = groups_for_user(state, user) catch { _ => [] }
  for g in groups {
    if !g.name.is_empty() && !allowed.contains(g.name) {
      allowed.push(g.name)
      options.push((g.name, g.name))
    }
  }
  let badges = badges_for_user(state, user) catch { _ => [] }
  for b in badges {
    if !b.name.is_empty() && !allowed.contains(b.name) {
      allowed.push(b.name)
      options.push((b.name, b.name))
    }
  }
  (options, allowed)
}

///|
pub fn preferences_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let viewer = Some(user)
    let (title_options, _) = allowed_title_options(state, ctx.request(), user)
    let frame = frame_for(state, ctx, viewer)
    let values = @views.PreferenceValues::{
      name: user.name,
      bio: user.bio,
      location: user.location,
      website: user.website,
      title: user.title,
    }
    ctx.html_ok(
      @views.preferences_page(
        frame,
        values,
        Map([]),
        avatar_upload_id=user.avatar_upload_id,
        title_options~,
      ),
    )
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
    let title = form_text(pairs, "title").trim().to_owned()
    let mut website = form_text(pairs, "website").trim().to_owned()
    if !website.is_empty() && !website.has_prefix("http://") &&
      !website.has_prefix("https://") {
      website = "https://" + website
    }
    let (title_options, allowed_titles) = allowed_title_options(state, ctx.request(), user)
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
    let is_staff = user.admin || user.moderator
    if !title.is_empty() {
      if title.length() > 60 {
        errors.push(("title", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorInvalidTitle)))
      } else if !is_staff && !allowed_titles.contains(title) {
        errors.push(("title", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorInvalidTitle)))
      }
    }
    let values = @views.PreferenceValues::{ name, bio, location, website, title }
    if !errors.is_empty() {
      return ctx.html(
        @http.Status::unprocessable_entity(),
        @views.preferences_page(
          frame_for(state, ctx, viewer),
          values,
          @views.errors_map(errors),
          avatar_upload_id=user.avatar_upload_id,
          title_options~,
        ),
      )
    }
    ignore(
      state.repo().execute(
        "UPDATE users SET name = ?, bio = ?, location = ?, website = ?, title = ? WHERE id = ?",
        [
          @record.Text(if name.is_empty() { user.username } else { name }),
          @record.Text(bio),
          @record.Text(location),
          @record.Text(website),
          @record.Text(title),
          @record.Int64(user.id),
        ],
      ),
    )
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashPreferencesSaved))
    ctx.redirect_to("/u/" + user.username)
  }
}

///|
pub fn upload_avatar_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let content_type = ctx.request().header("content-type").unwrap_or("").to_lower()
    let upload_id = if content_type.has_prefix("multipart/form-data") {
      let (id, _, _, _) = parse_and_store_upload_image(state, user, ctx.request())
      id
    } else {
      let pairs = ctx.form_pairs()
      let raw_id = form_int(pairs, "avatar_upload_id").unwrap_or(0L)
      if raw_id <= 0L {
        raise @controller.InvalidParam(
          field="avatar_upload_id",
          message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNoFileUploaded),
        )
      }
      let found = state.repo().find(@gen.upload_model(), raw_id) catch {
        _ => None
      }
      match found {
        Some(upload) =>
          if upload.user_id != user.id && !user.admin {
            raise @controller.Forbidden("cannot use another user's upload")
          } else {
            upload.id
          }
        None => raise @controller.NotFound(resource="upload")
      }
    }
    ignore(
      state.repo().execute(
        "UPDATE users SET avatar_upload_id = ? WHERE id = ?",
        [@record.Int64(upload_id), @record.Int64(user.id)],
      ),
    )
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashAvatarUpdated))
    ctx.redirect_to("/preferences")
  }
}

///|
pub fn delete_avatar_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    ignore(
      state.repo().execute(
        "UPDATE users SET avatar_upload_id = 0 WHERE id = ?",
        [@record.Int64(user.id)],
      ),
    )
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashAvatarRemoved))
    ctx.redirect_to("/preferences")
  }
}

///|
pub fn user_summary_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let target = target_user_by_username(state, ctx)
    let hidden = hidden_category_ids(state, viewer)
    let viewer_is_staff = match viewer {
      Some(v) => v.admin || v.moderator
      None => false
    }
    let repo = state.repo()
    let all_cats = all_categories(state)
    let cat_by_id : Map[Int64, @gen.Category] = Map([])
    for cat in all_cats {
      if !hidden.contains(cat.id) {
        cat_by_id[cat.id] = cat
      }
    }
    // Load visible topics authored by target user.
    let raw_topics = repo.all(
      @gen.topic_model(),
      conditions=[
        @record.where_eq("user_id", @record.Int64(target.id)),
        @record.where_eq("deleted", @record.Bool(false)),
        @record.where_ne("archetype", @record.Text("private_message")),
      ],
      order=Some("like_count"),
      direction=@record.Desc,
      limit=Some(200),
    )
    let top_topics : Array[@views.SummaryTopicMetric] = []
    for t in raw_topics {
      if hidden.contains(t.category_id) {
        continue
      }
      top_topics.push({
        topic: view_topic(t),
        like_count: t.like_count,
        views: t.views,
        created_at: t.created_at,
      })
    }
    top_topics.sort_by(fn(a, b) {
      let by_likes = b.like_count.compare(a.like_count)
      if by_likes != 0 { by_likes } else { b.views.compare(a.views) }
    })
    let capped_topics = if top_topics.length() > 5 {
      top_topics[:5].to_owned()
    } else {
      top_topics
    }

    // Load visible posts authored by target user (excluding PMs, hidden categories, and whispers unless staff).
    let raw_posts = repo.all(
      @gen.post_model(),
      conditions=[
        @record.where_eq("user_id", @record.Int64(target.id)),
        @record.where_eq("deleted", @record.Bool(false)),
      ],
      order=Some("id"),
      direction=@record.Desc,
      limit=Some(400),
    )
    let topic_ids : Array[@record.SqlValue] = []
    for p in raw_posts {
      if !topic_ids.contains(@record.Int64(p.topic_id)) {
        topic_ids.push(@record.Int64(p.topic_id))
      }
    }
    let post_topics : Map[Int64, @gen.Topic] = Map([])
    if !topic_ids.is_empty() {
      for t in repo.all(
        @gen.topic_model(),
        conditions=[
          @record.where_in("id", topic_ids),
          @record.where_eq("deleted", @record.Bool(false)),
          @record.where_ne("archetype", @record.Text("private_message")),
        ],
      ) {
        if !hidden.contains(t.category_id) {
          post_topics[t.id] = t
        }
      }
    }
    let visible_posts : Array[@gen.Post] = []
    let cat_counts : Map[Int64, Int64] = Map([])
    let top_replies : Array[@views.SummaryPostMetric] = []
    let user_post_ids : Array[@record.SqlValue] = []
    for p in raw_posts {
      if !viewer_is_staff && p.post_type == 4L {
        continue
      }
      let topic = match post_topics.get(p.topic_id) {
        Some(t) => t
        None => continue
      }
      visible_posts.push(p)
      user_post_ids.push(@record.Int64(p.id))
      cat_counts[topic.category_id] = cat_counts.get(topic.category_id).unwrap_or(0L) + 1L
      if p.post_number > 1L {
        let href = topic_path(topic) + "?post=" + p.post_number.to_string() + "#" + @views.post_anchor(p.post_number)
        top_replies.push({
          topic_title: topic.title,
          href,
          excerpt: @core.truncate(@markdown.plain_text(p.raw), 140),
          like_count: p.like_count,
          created_at: p.created_at,
        })
      }
    }
    top_replies.sort_by(fn(a, b) {
      let by_likes = b.like_count.compare(a.like_count)
      if by_likes != 0 { by_likes } else { b.created_at.compare(a.created_at) }
    })
    let capped_replies = if top_replies.length() > 5 {
      top_replies[:5].to_owned()
    } else {
      top_replies
    }

    let top_categories : Array[@views.SummaryCategoryMetric] = []
    for cid, cnt in cat_counts {
      match cat_by_id.get(cid) {
        Some(cat) => top_categories.push({ category: view_category(cat), post_count: cnt })
        None => ()
      }
    }
    top_categories.sort_by(fn(a, b) { b.post_count.compare(a.post_count) })
    let capped_cats = if top_categories.length() > 5 {
      top_categories[:5].to_owned()
    } else {
      top_categories
    }

    // Interactions: replies written by target to others + replies from others to target's posts + likes received.
    let interaction_counts : Map[Int64, Int64] = Map([])
    let parent_topic_ids : Array[@record.SqlValue] = []
    for p in visible_posts {
      if p.reply_to_post_number > 0L && !parent_topic_ids.contains(@record.Int64(p.topic_id)) {
        parent_topic_ids.push(@record.Int64(p.topic_id))
      }
    }
    if !parent_topic_ids.is_empty() {
      let topic_posts = repo.all(
        @gen.post_model(),
        conditions=[
          @record.where_in("topic_id", parent_topic_ids),
          @record.where_eq("deleted", @record.Bool(false)),
        ],
      )
      for p in visible_posts {
        if p.reply_to_post_number > 0L {
          for candidate in topic_posts {
            if candidate.topic_id == p.topic_id &&
              candidate.post_number == p.reply_to_post_number &&
              candidate.user_id != target.id &&
              (viewer_is_staff || candidate.post_type != 4L) {
              interaction_counts[candidate.user_id] = interaction_counts.get(candidate.user_id).unwrap_or(0L) + 1L
            }
          }
        }
      }
    }
    if !user_post_ids.is_empty() {
      let likes = repo.all(
        @gen.post_action_model(),
        conditions=[
          @record.where_in("post_id", user_post_ids),
          @record.where_eq("action_type", @record.Text("like")),
        ],
      ) catch {
        _ => []
      }
      for act in likes {
        if act.user_id != target.id {
          interaction_counts[act.user_id] = interaction_counts.get(act.user_id).unwrap_or(0L) + 1L
        }
      }
    }
    let interacted_users : Array[@views.SummaryUserMetric] = []
    let uids : Array[@record.SqlValue] = []
    for uid, _ in interaction_counts {
      uids.push(@record.Int64(uid))
    }
    if !uids.is_empty() {
      let related_users = repo.all(
        @gen.user_model(),
        conditions=[@record.where_in("id", uids)],
      ) catch {
        _ => []
      }
      for u in related_users {
        let cnt = interaction_counts.get(u.id).unwrap_or(0L)
        if cnt > 0L {
          interacted_users.push({ user: view_author(u), count: cnt })
        }
      }
    }
    interacted_users.sort_by(fn(a, b) { b.count.compare(a.count) })
    let capped_users = if interacted_users.length() > 5 {
      interacted_users[:5].to_owned()
    } else {
      interacted_users
    }

    let progress = @views.trust_progress(view_author(target), state.now_micros())
    let muted = match viewer {
      Some(v) => muted_between(state, v.id, target.id)
      None => false
    }
    let frame = frame_for(state, ctx, viewer)
    let summary : @views.UserSummaryData = {
      top_replies: capped_replies,
      top_topics: capped_topics,
      interacted_users: capped_users,
      top_categories: capped_cats,
    }
    ctx.html_ok(
      @views.profile_summary_page(
        frame,
        view_author(target),
        summary,
        progress,
        muted~,
      ),
    )
  }
}

///|
pub fn security_preferences_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let pending_secret = match @security.current_session(ctx.request()) {
      Some(handle) => handle.get("pending_totp_secret").unwrap_or("")
      None => ""
    }
    let settings = load_site_settings(state)
    let pending_uri = if pending_secret.is_empty() {
      ""
    } else {
      totp_otpauth_uri(settings.site_name, user.username, pending_secret)
    }
    let frame = frame_for(state, ctx, Some(user))
    ctx.html_ok(
      @views.security_preferences_page(
        frame,
        user.totp_enabled,
        pending_secret,
        pending_uri,
        Map([]),
      ),
    )
  }
}

///|
pub fn setup_2fa_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    ignore(user)
    let secret = generate_totp_secret(state.rng())
    match @security.current_session(ctx.request()) {
      Some(handle) => handle.set("pending_totp_secret", secret)
      None => ()
    }
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashTotpSetupReady))
    ctx.redirect_to("/preferences/security")
  }
}

///|
pub fn enable_2fa_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let session = match @security.current_session(ctx.request()) {
      Some(handle) => handle
      None => return ctx.redirect_to("/preferences/security")
    }
    let pending_secret = session.get("pending_totp_secret").unwrap_or("")
    if pending_secret.is_empty() {
      return ctx.redirect_to("/preferences/security")
    }
    let pairs = ctx.form_pairs()
    let code = form_text(pairs, "code")
    let now_secs = state.now_micros() / 1000000L
    if !verify_totp(pending_secret, code, now_secs, window=1) {
      let settings = load_site_settings(state)
      let uri = totp_otpauth_uri(settings.site_name, user.username, pending_secret)
      return ctx.html(
        @http.Status::unprocessable_entity(),
        @views.security_preferences_page(
          frame_for(state, ctx, Some(user)),
          false,
          pending_secret,
          uri,
          @views.errors_map([
            ("code", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorTotpInvalidCode)),
          ]),
        ),
      )
    }
    ignore(
      state.repo().execute(
        "UPDATE users SET totp_secret = ?, totp_enabled = TRUE WHERE id = ?",
        [@record.Text(pending_secret), @record.Int64(user.id)],
      ),
    )
    session.remove("pending_totp_secret")
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashTotpEnabled))
    ctx.redirect_to("/preferences/security")
  }
}

///|
pub fn disable_2fa_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let pairs = ctx.form_pairs()
    let password = form_text(pairs, "password")
    let code = form_text(pairs, "code")
    let errors : Array[(String, String)] = []
    if !state.hasher().verify_or_dummy(password, Some(user.password_hash)) {
      errors.push((
        "password",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorTotpInvalidPassword),
      ))
    }
    let now_secs = state.now_micros() / 1000000L
    if !verify_totp(user.totp_secret, code, now_secs, window=1) {
      errors.push((
        "code",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorTotpInvalidCode),
      ))
    }
    if !errors.is_empty() {
      return ctx.html(
        @http.Status::unprocessable_entity(),
        @views.security_preferences_page(
          frame_for(state, ctx, Some(user)),
          user.totp_enabled,
          "",
          "",
          @views.errors_map(errors),
        ),
      )
    }
    ignore(
      state.repo().execute(
        "UPDATE users SET totp_secret = '', totp_enabled = FALSE WHERE id = ?",
        [@record.Int64(user.id)],
      ),
    )
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashTotpDisabled))
    ctx.redirect_to("/preferences/security")
  }
}

///|
pub fn logout_all_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    ignore(
      state.repo().execute(
        "UPDATE users SET session_version = session_version + 1 WHERE id = ?",
        [@record.Int64(user.id)],
      ),
    )
    sign_out(ctx.request())
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashLoggedOutAll))
    ctx.redirect_to("/login")
  }
}

///|
pub async fn target_user_by_username(
  state : AppState,
  ctx : @controller.Context[AppState],
) -> @gen.User raise @controller.ControllerError {
  let username = match ctx.param("username") {
    Some(value) => value
    None => raise @controller.NotFound(resource="user")
  }
  let rows = state.repo().all(
    @gen.user_model(),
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
      let row : @gen.MutedUser = {
        id: 0L,
        user_id: viewer.id,
        muted_user_id: target.id,
        created_at: state.now_micros(),
      }
      let _inserted = state.repo().insert(@gen.muted_user_model(), row) catch {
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
