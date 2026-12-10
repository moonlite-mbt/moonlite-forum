//! Password reset: request a one hour token by email, then choose a new
//! password. Tokens live in `email_tokens` and are single use.

///|
pub fn reset_password_path(token : String) -> String {
  "/reset-password/" + token
}

///|
async fn find_reset_token(
  state : AppState,
  token : String,
) -> @gen.EmailToken? {
  let rows = state.repo().all(
    @gen.email_token_model(),
    conditions=[
      @record.where_eq("token", @record.Text(token)),
      @record.where_eq("kind", @record.Text("reset")),
      @record.where_eq("used_at", @record.TimestampUtc(0L)),
    ],
    limit=Some(1),
  ) catch {
    _ => []
  }
  match rows {
    [row, ..] if row.expires_at > state.now_micros() => Some(row)
    _ => None
  }
}

///|
pub fn forgot_password_form_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let frame = frame_for(
      state,
      ctx,
      current_viewer(state, ctx.request()) catch { _ => None },
    )
    ctx.html_ok(@views.forgot_password_page(frame, None, ""))
  }
}

///|
pub fn forgot_password_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let pairs = ctx.form_pairs()
    let email = form_text(pairs, "email").trim().to_owned()
    let rows = if email.is_empty() {
      []
    } else {
      state.repo().all(
        @gen.user_model(),
        conditions=[@record.where_eq("email", @record.Text(email))],
        limit=Some(1),
      ) catch {
        _ => []
      }
    }
    match rows {
      [user, ..] => {
        let token = @core.uuid_v4(state.rng()) catch {
          _ => "reset-" + state.now_micros().to_string()
        }
        let now = state.now_micros()
        ignore(
          state.repo().insert(
            @gen.email_token_model(),
            {
              id: 0L,
              user_id: user.id,
              token,
              kind: "reset",
              expires_at: now + 3600L * 1000000L,
              used_at: 0L,
              created_at: now,
            },
          ) catch {
            _ => None
          },
        )
        ignore(
          send_email(
            state,
            user.id,
            user.email,
            "password_reset",
            "Reset your MoonLite password",
            "Use this link within one hour to choose a new password:\n\n" +
            reset_password_path(token) +
            "\n\nIf you did not ask for it, you can ignore this message.\n",
          ),
        )
      }
      _ => ()
    }
    let frame = frame_for(state, ctx, None)
    ctx.html_ok(
      @views.forgot_password_page(
        frame,
        Some("If that address belongs to an account, a reset link is on its way."),
        "",
      ),
    )
  }
}

///|
pub fn reset_password_form_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let token = match ctx.param("token") {
      Some(value) => value
      None => ""
    }
    match find_reset_token(state, token) {
      Some(_) => {
        let frame = frame_for(
          state,
          ctx,
          current_viewer(state, ctx.request()) catch { _ => None },
        )
        ctx.html_ok(@views.reset_password_page(frame, token, ""))
      }
      None => raise @controller.NotFound(resource="token")
    }
  }
}

///|
pub fn reset_password_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let token = match ctx.param("token") {
      Some(value) => value
      None => ""
    }
    let row = match find_reset_token(state, token) {
      Some(value) => value
      None => raise @controller.NotFound(resource="token")
    }
    let pairs = ctx.form_pairs()
    let password = form_text(pairs, "password")
    if password.length() < 8 {
      let frame = frame_for(
        state,
        ctx,
        current_viewer(state, ctx.request()) catch { _ => None },
      )
      return ctx.html_ok(
        @views.reset_password_page(
          frame,
          token,
          "Password must be at least 8 characters.",
        ),
      )
    }
    let hashed = state.hasher().hash(password) catch {
      err => raise @controller.Conflict(@auth.AuthError::message(err))
    }
    ignore(
      state.repo().execute(
        "UPDATE users SET password_hash = ? WHERE id = ?",
        [@record.Text(hashed), @record.Int64(row.user_id)],
      ),
    )
    ignore(
      state.repo().execute(
        "UPDATE email_tokens SET used_at = ? WHERE id = ?",
        [@record.TimestampUtc(state.now_micros()), @record.Int64(row.id)],
      ),
    )
    let reset_user = state.repo().find(@gen.user_model(), row.user_id) catch {
      _ => None
    }
    let session_version = match reset_user {
      Some(value) => value.session_version
      None => 1L
    }
    sign_in(state, ctx.request(), row.user_id, session_version~)
    ctx.redirect_to("/latest")
  }
}
