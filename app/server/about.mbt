//! Controller for the views package example.

///|
pub fn about_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request())
    let projected = match viewer {
      Some(user) =>
        Some(
          @view.Viewer::new(
            user.username,
            name=Some(user.name),
            admin=user.admin,
            moderator=user.moderator,
          ),
        )
      None => None
    }
    let token = state.csrf().token(ctx.request()) catch { _ => "" }
    let context = @view.PageContext::new(
      now=state.now_micros(),
      path=ctx.request().path(),
      csrf_token=token,
      viewer=projected,
      unread=unread_notification_count(state, viewer),
      notice=ctx.flash().notice_message(),
      alert=ctx.flash().alert_message(),
    )
    let head = theme_stylesheets(state, ctx.request().path())
    head.push(@views.ml_theme_bootstrap(nonce=@security.csp_nonce(ctx.request())))
    ctx.page(
      @views.about(
        context,
        site_name=state.site_name(),
        head=head,
        i18n=Some(i18n_for(locale_for(ctx.request()))),
      ),
    )
  }
}
