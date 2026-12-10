//! Staff API key management and bearer authentication for /api/v1.

///|
async fn load_api_key_entries(state : AppState) -> Array[@views.ApiKeyEntry] {
  let rows = state.repo().all(
    @model.api_key_model(),
    order=Some("id"),
    direction=@record.Desc,
    limit=Some(100),
  ) catch {
    _ => []
  }
  let entries : Array[@views.ApiKeyEntry] = []
  for key in rows {
    let owner = state.repo().find(@model.user_model(), key.user_id) catch {
      _ => None
    }
    entries.push({
      id: key.id,
      prefix: key.prefix,
      name: key.name,
      scopes: key.scopes,
      created_at: key.created_at,
      last_used_at: key.last_used_at,
      revoked: key.revoked,
      owner: match owner {
        Some(user) => Some(view_author(user))
        None => None
      },
    })
  }
  entries
}

///|
pub fn api_keys_page_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let frame = frame_for(state, ctx, Some(staff))
    let entries = load_api_key_entries(state)
    ctx.html_ok(@views.admin_api_keys_page(frame, entries, None, Map([])))
  }
}

///|
pub fn create_api_key_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let pairs = ctx.form_pairs()
    let username = form_text(pairs, "username").trim().to_lower().to_owned()
    let name = form_text(pairs, "name").trim().to_owned()
    let scopes = form_text(pairs, "scopes").trim().to_lower().to_owned()
    let frame = frame_for(state, ctx, Some(staff))
    let errors : Array[(String, String)] = []
    if username.is_empty() {
      errors.push(("username", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorIsRequired)))
    }
    if name.is_empty() {
      errors.push(("name", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorIsRequired)))
    }
    if scopes != "read" && scopes != "write" {
      errors.push(("scopes", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorScopesInvalid)))
    }
    let owners = if username.is_empty() {
      []
    } else {
      state.repo().all(
        @model.user_model(),
        conditions=[@record.where_eq("username", @record.Text(username))],
        limit=Some(1),
      ) catch {
        _ => []
      }
    }
    let owner = match owners {
      [user, ..] => Some(user)
      [] => None
    }
    if !username.is_empty() && owner is None {
      errors.push(("username", t_req_key(ctx.request(), @gen.I18nKey::ServerErrorDoesNotExist)))
    }
    if !errors.is_empty() {
      let entries = load_api_key_entries(state)
      return ctx.html(
        @http.Status::unprocessable_entity(),
        @views.admin_api_keys_page(
          frame,
          entries,
          None,
          @views.errors_map(errors),
        ),
      )
    }
    let owner_user = match owner {
      Some(user) => user
      None => staff
    }
    let generated = @core.uuid_v4(state.rng()) catch {
      _ => "key-" + state.now_micros().to_string()
    }
    let key = "ml_" + generated
    let hashed = state.hasher().hash(key) catch {
      err => raise @controller.Conflict(@auth.AuthError::message(err))
    }
    let row : @model.ApiKey = {
      id: 0L,
      key_hash: hashed,
      prefix: @core.truncate(key, 8),
      user_id: owner_user.id,
      name,
      scopes,
      created_at: state.now_micros(),
      last_used_at: 0L,
      revoked: false,
    }
    ignore(
      state.repo().insert(@model.api_key_model(), row) catch {
        err => raise @controller.Conflict(@record.DbError::message(err))
      },
    )
    let entries = load_api_key_entries(state)
    ctx.html_ok(@views.admin_api_keys_page(frame, entries, Some(key), Map([])))
  }
}

///|
pub fn revoke_api_key_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    ignore(staff)
    let id = ctx.param_int("id").to_int64()
    ignore(
      state.repo().execute("UPDATE api_keys SET revoked = TRUE WHERE id = ?", [
        @record.Int64(id),
      ]),
    )
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashApiKeyRevoked))
    ctx.redirect_to("/admin/api-keys")
  }
}

///|
fn bearer_token(req : @http.Request) -> String? {
  match req.header("authorization") {
    Some(value) =>
      if value.has_prefix("Bearer ") {
        Some(value[7:].trim().to_owned())
      } else {
        None
      }
    None => None
  }
}

///|
pub async fn authenticate_api_key(
  state : AppState,
  req : @http.Request,
) -> @model.ApiKey? {
  let token = match bearer_token(req) {
    Some(value) => value
    None => return None
  }
  let rows = state.repo().all(
    @model.api_key_model(),
    conditions=[@record.where_eq("revoked", @record.Bool(false))],
    limit=Some(200),
  ) catch {
    _ => []
  }
  for key in rows {
    if state.hasher().verify(token, key.key_hash) {
      return Some(key)
    }
  }
  None
}

///|
pub fn api_me_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let authenticated = authenticate_api_key(state, ctx.request()) catch {
      _ => None
    }
    let key = match authenticated {
      Some(value) => value
      None =>
        return ctx.json_response(
          @http.Status::unauthorized(),
          Json::object(Map([("error", Json::string("invalid api key"))])),
        )
    }
    ignore(
      state.repo().execute("UPDATE api_keys SET last_used_at = ? WHERE id = ?", [
        @record.TimestampUtc(state.now_micros()),
        @record.Int64(key.id),
      ]),
    )
    let owner = state.repo().find(@model.user_model(), key.user_id) catch {
      _ => None
    }
    let username = match owner {
      Some(user) => user.username
      None => ""
    }
    ctx.json_response(@http.Status::ok(), Json::object(Map([
      ("username", Json::string(username)),
      ("scopes", Json::string(key.scopes)),
      ("prefix", Json::string(key.prefix)),
    ])))
  }
}
