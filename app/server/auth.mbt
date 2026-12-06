//! Session based sign in and the access checks actions share.

///|
pub let session_user_key : String = "user_id"

///|
pub fn session_user_id(req : @http.Request) -> Int64? {
  match @security.current_session(req) {
    Some(handle) =>
      match handle.get(session_user_key) {
        Some(value) => parse_int64(value)
        None => None
      }
    None => None
  }
}

///|
/// Resolves the signed in user. Unknown or deleted accounts resolve to `None`.
pub async fn current_user(
  state : AppState,
  req : @http.Request,
) -> @model.User? raise @record.DbError {
  match session_user_id(req) {
    Some(id) => state.repo().find(@model.user_model(), id)
    None => None
  }
}

///|
pub async fn require_user(
  state : AppState,
  req : @http.Request,
) -> @model.User raise @controller.ControllerError {
  let user = current_user(state, req) catch {
    err => raise @controller.Unauthorized(@record.DbError::message(err))
  }
  match user {
    Some(value) => value
    None => raise @controller.Unauthorized("sign in to continue")
  }
}

///|
pub async fn require_staff(
  state : AppState,
  req : @http.Request,
) -> @model.User raise @controller.ControllerError {
  let user = require_user(state, req)
  if !user.admin && !user.moderator {
    raise @controller.Forbidden("staff only")
  }
  user
}

///|
pub async fn require_admin(
  state : AppState,
  req : @http.Request,
) -> @model.User raise @controller.ControllerError {
  let user = require_user(state, req)
  if !user.admin {
    raise @controller.Forbidden("administrators only")
  }
  user
}

///|
pub fn sign_in(state : AppState, req : @http.Request, user_id : Int64) -> Unit {
  match @security.current_session(req) {
    Some(handle) => {
      handle.rotate_id(state.rng()) catch { _ => () }
      handle.set(session_user_key, user_id.to_string())
    }
    None => ()
  }
}

///|
pub fn sign_out(req : @http.Request) -> Unit {
  match @security.current_session(req) {
    Some(handle) => handle.destroy()
    None => ()
  }
}

///|
/// Throttled presence update: at most one write per minute and user.
pub async fn touch_presence(state : AppState, user : @model.User) -> Unit {
  let now = state.now_micros()
  if now - user.last_seen_at < 60000000L {
    return
  }
  let _ = state.repo().execute("UPDATE users SET last_seen_at = ? WHERE id = ?", [
    @record.TimestampUtc(now),
    @record.Int64(user.id),
  ]) catch {
    _ => @record.ExecResult::new(0)
  }
}

///|
/// `current_user` plus the throttled presence write list pages perform.
pub async fn current_viewer(
  state : AppState,
  req : @http.Request,
) -> @model.User? {
  let user = current_user(state, req)
  match user {
    Some(value) => {
      touch_presence(state, value)
      Some(value)
    }
    None => None
  }
}
