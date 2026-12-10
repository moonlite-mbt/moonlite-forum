//! Persistent site settings center and login-required gate middleware.

///|
pub(all) struct SiteSettings {
  site_name : String
  site_description : String
  login_required : Bool
  invite_only : Bool
  default_locale : String
  min_trust_to_create_topic : Int64
  min_trust_to_edit_wiki : Int64
  max_upload_kb : Int64
}

///|
fn default_site_settings(state : AppState) -> SiteSettings {
  {
    site_name: state.site_name(),
    site_description: "",
    login_required: false,
    invite_only: false,
    default_locale: "en",
    min_trust_to_create_topic: 0L,
    min_trust_to_edit_wiki: 1L,
    max_upload_kb: 1024L,
  }
}

///|
pub async fn load_site_settings(state : AppState) -> SiteSettings noraise {
  let defaults = default_site_settings(state)
  let rows = state.repo().all(@gen.site_setting_model()) catch {
    _ => return defaults
  }
  let mut site_name = defaults.site_name
  let mut site_description = defaults.site_description
  let mut login_required = defaults.login_required
  let mut invite_only = defaults.invite_only
  let mut default_locale = defaults.default_locale
  let mut min_trust_to_create_topic = defaults.min_trust_to_create_topic
  let mut min_trust_to_edit_wiki = defaults.min_trust_to_edit_wiki
  let mut max_upload_kb = defaults.max_upload_kb
  for row in rows {
    match row.setting_key {
      "site_name" => if !row.value.is_empty() { site_name = row.value }
      "site_description" => site_description = row.value
      "login_required" => login_required = row.value == "true" || row.value == "1"
      "invite_only" => invite_only = row.value == "true" || row.value == "1"
      "default_locale" =>
        default_locale = if row.value == "zh" { "zh" } else { "en" }
      "min_trust_to_create_topic" =>
        match parse_int64(row.value) {
          Some(v) =>
            if v >= 0L && v <= 4L {
              min_trust_to_create_topic = v
            }
          None => ()
        }
      "min_trust_to_edit_wiki" =>
        match parse_int64(row.value) {
          Some(v) =>
            if v >= 0L && v <= 4L {
              min_trust_to_edit_wiki = v
            }
          None => ()
        }
      "max_upload_kb" =>
        match parse_int64(row.value) {
          Some(v) =>
            if v >= 64L && v <= 10240L {
              max_upload_kb = v
            }
          None => ()
        }
      _ => ()
    }
  }
  {
    site_name,
    site_description,
    login_required,
    invite_only,
    default_locale,
    min_trust_to_create_topic,
    min_trust_to_edit_wiki,
    max_upload_kb,
  }
}

///|
async fn upsert_site_setting(
  state : AppState,
  setting_key : String,
  value : String,
  now : Int64,
) -> Unit raise @record.DbError {
  ignore(
    state.repo().execute(
      "INSERT INTO site_settings (setting_key, value, updated_at) VALUES (?, ?, ?) ON CONFLICT (setting_key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at",
      [
        @record.Text(setting_key),
        @record.Text(value),
        @record.TimestampUtc(now),
      ],
    ),
  )
}

///|
pub async fn save_site_settings(
  state : AppState,
  settings : SiteSettings,
) -> Unit raise @record.DbError {
  let now = state.now_micros()
  upsert_site_setting(state, "site_name", settings.site_name, now)
  upsert_site_setting(state, "site_description", settings.site_description, now)
  upsert_site_setting(
    state,
    "login_required",
    if settings.login_required { "true" } else { "false" },
    now,
  )
  upsert_site_setting(
    state,
    "invite_only",
    if settings.invite_only { "true" } else { "false" },
    now,
  )
  upsert_site_setting(state, "default_locale", settings.default_locale, now)
  upsert_site_setting(
    state,
    "min_trust_to_create_topic",
    settings.min_trust_to_create_topic.to_string(),
    now,
  )
  upsert_site_setting(
    state,
    "min_trust_to_edit_wiki",
    settings.min_trust_to_edit_wiki.to_string(),
    now,
  )
  upsert_site_setting(
    state,
    "max_upload_kb",
    settings.max_upload_kb.to_string(),
    now,
  )
}

///|
fn settings_to_view(settings : SiteSettings) -> @views.SiteSettingsValues {
  {
    site_name: settings.site_name,
    site_description: settings.site_description,
    login_required: settings.login_required,
    invite_only: settings.invite_only,
    default_locale: settings.default_locale,
    min_trust_to_create_topic: settings.min_trust_to_create_topic.to_string(),
    min_trust_to_edit_wiki: settings.min_trust_to_edit_wiki.to_string(),
    max_upload_kb: settings.max_upload_kb.to_string(),
  }
}

///|
pub fn admin_settings_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let admin = require_admin(state, ctx.request())
    let settings = load_site_settings(state)
    let frame = frame_for(state, ctx, Some(admin))
    ctx.html_ok(
      @views.admin_settings_page(frame, settings_to_view(settings), Map([])),
    )
  }
}

///|
pub fn update_admin_settings_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let admin = require_admin(state, ctx.request())
    let pairs = ctx.form_pairs()
    let site_name = form_text(pairs, "site_name").trim().to_owned()
    let site_description = @core.truncate(
      form_text(pairs, "site_description").trim().to_owned(),
      400,
    )
    let login_required = form_checkbox(pairs, "login_required")
    let invite_only = form_checkbox(pairs, "invite_only")
    let raw_locale = form_text(pairs, "default_locale").trim().to_lower().to_owned()
    let default_locale = if raw_locale == "zh" { "zh" } else { "en" }
    let topic_trust_raw = form_text(pairs, "min_trust_to_create_topic").trim().to_owned()
    let wiki_trust_raw = form_text(pairs, "min_trust_to_edit_wiki").trim().to_owned()
    let upload_kb_raw = form_text(pairs, "max_upload_kb").trim().to_owned()
    let topic_trust = parse_int64(topic_trust_raw)
    let wiki_trust = parse_int64(wiki_trust_raw)
    let upload_kb = parse_int64(upload_kb_raw)
    let errors : Array[(String, String)] = []
    if site_name.length() < 2 {
      errors.push((
        "site_name",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorSettingsSiteName),
      ))
    }
    let valid_topic_trust = match topic_trust {
      Some(v) => v >= 0L && v <= 4L
      None => false
    }
    if !valid_topic_trust {
      errors.push((
        "min_trust_to_create_topic",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorSettingsTrustRange),
      ))
    }
    let valid_wiki_trust = match wiki_trust {
      Some(v) => v >= 0L && v <= 4L
      None => false
    }
    if !valid_wiki_trust {
      errors.push((
        "min_trust_to_edit_wiki",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorSettingsTrustRange),
      ))
    }
    let valid_upload_kb = match upload_kb {
      Some(v) => v >= 64L && v <= 10240L
      None => false
    }
    if !valid_upload_kb {
      errors.push((
        "max_upload_kb",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorSettingsUploadKb),
      ))
    }
    let values : @views.SiteSettingsValues = {
      site_name,
      site_description,
      login_required,
      invite_only,
      default_locale,
      min_trust_to_create_topic: topic_trust_raw,
      min_trust_to_edit_wiki: wiki_trust_raw,
      max_upload_kb: upload_kb_raw,
    }
    if !errors.is_empty() {
      let frame = frame_for(state, ctx, Some(admin))
      return ctx.html(
        @http.Status::unprocessable_entity(),
        @views.admin_settings_page(frame, values, @views.errors_map(errors)),
      )
    }
    let next_settings : SiteSettings = {
      site_name,
      site_description,
      login_required,
      invite_only,
      default_locale,
      min_trust_to_create_topic: topic_trust.unwrap_or(0L),
      min_trust_to_edit_wiki: wiki_trust.unwrap_or(1L),
      max_upload_kb: upload_kb.unwrap_or(1024L),
    }
    save_site_settings(state, next_settings) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    log_staff(
      state,
      admin,
      "update_site_settings",
      "site",
      0L,
      "login_required=" + login_required.to_string() + ",invite_only=" + invite_only.to_string() + ",locale=" + default_locale,
    )
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashSettingsSaved))
    ctx.redirect_to("/admin/settings")
  }
}

///|
pub struct LoginRequiredMiddleware {
  state : AppState
}

///|
pub fn LoginRequiredMiddleware::new(state : AppState) -> LoginRequiredMiddleware {
  { state, }
}

///|
fn is_public_when_login_required(path : String) -> Bool {
  if path == "/login" ||
    path == "/login/2fa" ||
    path == "/logout" ||
    path == "/signup" ||
    path == "/users" ||
    path == "/forgot-password" ||
    path == "/health" ||
    path == "/robots.txt" ||
    path == "/favicon.ico" {
    return true
  }
  path.has_prefix("/reset-password/") ||
  path.has_prefix("/invites/") ||
  path.has_prefix("/locale/") ||
  path.has_prefix("/assets/") ||
  path.has_prefix("/api/")
}

///|
pub impl @http.Middleware for LoginRequiredMiddleware with fn handle(self, req, next) {
  let path = req.path()
  if !is_public_when_login_required(path) {
    let settings = load_site_settings(self.state)
    if settings.login_required {
      let user = current_user(self.state, req) catch { _ => None }
      if user is None {
        if path == "/search/autocomplete" || path.has_suffix(".json") {
          return @http.Response::json(
            @http.Status::unauthorized(),
            Json::object(Map([
              ("error", Json::string("sign in required")),
            ])),
          )
        }
        let target = if path.has_prefix("/") && !path.has_prefix("//") {
          path
        } else {
          "/latest"
        }
        let res = @http.Response::new(@http.Status::see_other())
        ignore(res.set_header("location", "/login?next=" + @core.truncate(target, 200)))
        return res
      }
    }
  }
  next(req)
}
