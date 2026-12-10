//! Request locale resolution, backed by the generated locale catalogs.

///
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

///
/// Resolves the request locale: `?lang=`, then the cookie, then
/// Accept-Language, then `default_locale`.
pub fn locale_for(
  req : @http.Request,
  default_locale~ : String = "en",
) -> String {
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
            None => if default_locale == "zh" { "zh" } else { "en" }
          }
      }
  }
}

///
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

///
/// Request dictionary assembled from `moonlite generate` output.
pub fn i18n_for(locale : String) -> @view.I18n {
  if locale == "zh" {
    @view.I18n::from_messages(@gen.zh_cn_messages(), locale~)
  } else {
    @view.I18n::from_messages(@gen.en_messages(), locale~)
  }
}

///
/// Translates a generated key for the current request.
pub fn t_req_key(req : @http.Request, key : @gen.I18nKey) -> String {
  i18n_for(locale_for(req)).t_msg(key)
}

///
/// Translates a generated key and substitutes `{name}` placeholders.
pub fn t_args_req_key(
  req : @http.Request,
  key : @gen.I18nKey,
  args : Map[String, String],
) -> String {
  i18n_for(locale_for(req)).t_args(key.key(), args)
}
