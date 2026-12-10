//! Staff invite management: create codes and list their usage.

///|
pub fn invites_page_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let frame = frame_for(state, ctx, Some(staff))
    let rows = state.repo().all(
      @model.invite_model(),
      order=Some("id"),
      direction=@record.Desc,
      limit=Some(100),
    ) catch {
      _ => []
    }
    let entries : Array[@views.InviteEntry] = []
    for invite in rows {
      let creator = state.repo().find(@model.user_model(), invite.created_by) catch {
        _ => None
      }
      entries.push({
        code: invite.code,
        email: invite.email,
        uses_left: invite.uses_left,
        created_at: invite.created_at,
        creator: match creator {
          Some(user) => Some(view_author(user))
          None => None
        },
      })
    }
    ctx.html_ok(@views.admin_invites_page(frame, entries, Map([])))
  }
}

///|
pub fn create_invite_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let pairs = ctx.form_pairs()
    let email = form_text(pairs, "email").trim().to_owned()
    let uses = form_int(pairs, "uses").unwrap_or(1L)
    if uses < 1L || uses > 100L {
      raise @controller.InvalidParam(
        field="uses",
        message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorInviteUsesRange),
      )
    }
    let generated = @core.uuid_v4(state.rng()) catch {
      _ => "invite-" + state.now_micros().to_string()
    }
    let code = @core.truncate(generated, 12)
    let row : @model.Invite = {
      id: 0L,
      code,
      created_by: staff.id,
      email,
      uses_left: uses,
      created_at: state.now_micros(),
    }
    let _inserted = state.repo().insert(@model.invite_model(), row) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashInviteCreated))
    ctx.redirect_to("/admin/invites")
  }
}

///|
/// Public invite landing page: a valid code pre-fills the signup form.
pub fn invite_accept_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let code = match ctx.param("code") {
      Some(value) => value
      None => ""
    }
    let found = state.repo().all(
      @model.invite_model(),
      conditions=[@record.where_eq("code", @record.Text(code))],
      limit=Some(1),
    ) catch {
      _ => []
    }
    let invite = match found {
      [value, ..] if value.uses_left > 0L => value
      _ => raise @controller.NotFound(resource="invite")
    }
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let frame = frame_for(state, ctx, viewer)
    let values = @views.SignupValues::{
      username: "",
      email: invite.email,
      name: "",
      invite: code,
    }
    ctx.html_ok(@views.signup_page(frame, values, Map([])))
  }
}
