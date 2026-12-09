//! Request locale resolution and the built in message tables.

///|
fn en_messages() -> Map[String, String] {
  Map([
    ("nav.latest", "Latest"),
    ("nav.top", "Top"),
    ("nav.categories", "Categories"),
    ("nav.tags", "Tags"),
    ("nav.new_topic", "New topic"),
    ("nav.alerts", "Alerts"),
    ("nav.messages", "Messages"),
    ("nav.drafts", "Drafts"),
    ("nav.preferences", "Preferences"),
    ("nav.admin", "Admin"),
    ("nav.logout", "Log out"),
    ("nav.login", "Log in"),
    ("nav.signup", "Sign up"),
    ("auth.login_title", "Log in"),
    ("auth.signup_title", "Sign up"),
    ("auth.signup_button", "Create account"),
    ("auth.login_button", "Log in"),
    ("empty.topics", "No topics here yet."),
  ])
}

///|
fn zh_messages() -> Map[String, String] {
  Map([
    ("nav.latest", "最新"),
    ("nav.top", "热门"),
    ("nav.categories", "分类"),
    ("nav.tags", "标签"),
    ("nav.new_topic", "新建主题"),
    ("nav.alerts", "通知"),
    ("nav.messages", "私信"),
    ("nav.drafts", "草稿"),
    ("nav.preferences", "偏好设置"),
    ("nav.admin", "管理"),
    ("nav.logout", "退出登录"),
    ("nav.login", "登录"),
    ("nav.signup", "注册"),
    ("auth.login_title", "登录"),
    ("auth.signup_title", "注册"),
    ("auth.signup_button", "创建账户"),
    ("auth.login_button", "登录"),
    ("empty.topics", "这里还没有主题。"),
  ])
}

///|
/// Reads the `ml-locale` cookie when present.
fn cookie_locale(req : @http.Request) -> String? {
  match req.header("cookie") {
    Some(value) => {
      for part in value.split(";") {
        let item = part.trim()
        if item.has_prefix("ml-locale=") {
          let lang = item[10:].trim()
          if lang.has_prefix("zh") {
            return Some("zh")
          }
          if lang.has_prefix("en") {
            return Some("en")
          }
        }
      }
      None
    }
    None => None
  }
}

///|
/// Resolves the request locale: `?lang=`, then the cookie, then
/// Accept-Language, then en.
pub fn locale_for(req : @http.Request) -> String {
  match req.query_param("lang") {
    Some(value) =>
      if value.to_lower().has_prefix("zh") {
        "zh"
      } else if value.to_lower().has_prefix("en") {
        "en"
      } else {
        "en"
      }
    None =>
      match cookie_locale(req) {
        Some(value) => value
        None =>
          match req.header("accept-language") {
            Some(value) =>
              if value.to_lower().contains("zh") {
                "zh"
              } else {
                "en"
              }
            None => "en"
          }
      }
  }
}

///|
/// Switches the locale cookie and returns to the latest listing.
pub fn locale_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    ignore(viewer)
    let lang = match ctx.param("lang") {
      Some(value) => value.to_lower()
      None => "en"
    }
    let target = if lang.has_prefix("zh") { "zh" } else { "en" }
    let response = ctx.redirect_to("/latest")
    ignore(
      response.set_header(
        "set-cookie",
        "ml-locale=" + target + "; Path=/; SameSite=Lax; Max-Age=31536000",
      ),
    )
    response
  }
}

///|
/// Builds the request dictionary. Domain catalogs live in the shared views
/// package so view tests render the same English strings as the server.
pub fn i18n_for(locale : String) -> @view.I18n {
  let translator = if locale == "zh" { @views.zh_i18n() } else { @views.en_i18n() }
  translator.load_messages(if locale == "zh" { zh_messages() } else { en_messages() })
  translator
}

/// Translates a server side message for the current request.
pub fn t_req(req : @http.Request, key : String) -> String {
  i18n_for(locale_for(req)).t(key)
}

/// Translates a server side message and substitutes `{name}` placeholders.
pub fn t_args_req(req : @http.Request, key : String, args : Map[String, String]) -> String {
  i18n_for(locale_for(req)).t_args(key, args)
}
