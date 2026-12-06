//! Server-Sent Events for the notification bell.

///|
pub fn notifications_stream_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let topic = notification_topic(user.id)
    let broadcaster = state.broadcaster()
    let subscription = @cable.Broadcaster::subscribe(broadcaster, topic, 32) catch {
      err =>
        return ctx.json_response(
          @http.Status::service_unavailable(),
          Json::object(Map([
            ("error", Json::string("realtime_unavailable")),
            ("detail", Json::string(@cable.CableError::message(err))),
          ])),
        )
    }
    let stream = @cable.SseStream::new(buffer=32)
    ctx.finish(
      @cable.sse_subscription_response(
        ctx.request(),
        stream,
        subscription,
        event_name="notification",
        keepalive_ms=15000,
      ),
    )
  }
}
