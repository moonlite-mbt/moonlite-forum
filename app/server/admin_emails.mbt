//! Staff view of the email log. The log records every notification email,
//! whether it was delivered or only queued in a developer environment.

///|
pub fn admin_emails_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let logs = state.repo().all(
      @model.email_log_model(),
      order=Some("id"),
      direction=@record.Desc,
      limit=Some(100),
    )
    let frame = frame_for(state, ctx, Some(staff))
    ctx.html_ok(@views.admin_emails_page(frame, view_email_logs(logs)))
  }
}

///|
pub fn admin_email_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let staff = require_staff(state, ctx.request())
    let id = ctx.param_int("id") catch {
      _ => raise @controller.NotFound(resource="email")
    }
    let log = match state.repo().find(@model.email_log_model(), id.to_int64()) {
      Some(value) => value
      None => raise @controller.NotFound(resource="email")
    }
    let frame = frame_for(state, ctx, Some(staff))
    ctx.html_ok(@views.admin_email_page(frame, view_email_log(log)))
  }
}
