//! Outgoing webhooks management, HMAC-SHA256 delivery and retry handling.

///|
pub fn all_webhook_events() -> Array[String] {
  [
    "topic_created",
    "topic_updated",
    "topic_deleted",
    "post_created",
    "post_updated",
    "post_deleted",
    "user_created",
    "flag_created",
  ]
}

///|
fn parse_webhook_events_from_pairs(pairs : Array[(String, String)]) -> Array[String] {
  let supported = all_webhook_events()
  let chosen : Array[String] = []
  for pair in pairs {
    let (k, v) = pair
    if k == "events" || k == "events_csv" {
      for part in v.split(",") {
        let ev = part.trim().to_lower().to_owned()
        if supported.contains(ev) && !chosen.contains(ev) {
          chosen.push(ev)
        }
      }
    }
  }
  chosen
}

///|
fn split_webhook_events(raw : String) -> Array[String] {
  let items : Array[String] = []
  for part in raw.split(",") {
    let ev = part.trim().to_owned()
    if !ev.is_empty() && !items.contains(ev) {
      items.push(ev)
    }
  }
  items
}

///|
fn valid_webhook_url(raw : String) -> Bool {
  let trimmed = raw.trim().to_owned()
  if trimmed.length() < 10 || trimmed.length() > 500 {
    return false
  }
  let rest = if trimmed.has_prefix("https://") {
    trimmed[8:].to_owned()
  } else if trimmed.has_prefix("http://") {
    trimmed[7:].to_owned()
  } else {
    return false
  }
  if rest.is_empty() {
    return false
  }
  let host = match rest.find("/") {
    Some(i) => rest[:i.to_int()].to_owned()
    None => rest
  }
  !host.is_empty() && !host.contains(" ")
}

///|
pub async fn deliver_webhook_record(
  state : AppState,
  hook : @gen.Webhook,
  event_name : String,
  delivery_id : String,
  payload_str : String,
  existing_delivery_id~ : Int64? = None,
) -> @gen.WebhookDelivery noraise {
  let now = state.now_micros()
  let headers : Map[@async_http.CaseInsensitiveString, String] = Map([
    (@async_http.CaseInsensitiveString("content-type"), "application/json; charset=utf-8"),
    (@async_http.CaseInsensitiveString("user-agent"), "MoonLite-Forum-Webhook/1.0"),
    (@async_http.CaseInsensitiveString("x-moonlite-event"), event_name),
    (@async_http.CaseInsensitiveString("x-moonlite-delivery"), delivery_id),
  ])
  if !hook.secret.is_empty() {
    let sig = webhook_signature_header(hook.secret, payload_str)
    headers[@async_http.CaseInsensitiveString("x-moonlite-signature-256")] = sig
  }
  let mut status_code = 0L
  let mut response_body = ""
  let mut success = false
  let mut error_message = ""
  try {
    let res_opt = @async.with_timeout_opt(5000, async fn() {
      @async_http.post(hook.payload_url, payload_str, headers=headers)
    })
    match res_opt {
      Some((resp, body)) => {
        status_code = resp.code.to_int64()
        success = status_code >= 200L && status_code < 300L
        let raw_body = body.text() catch { _ => "" }
        response_body = @core.truncate(raw_body, 1000)
        if !success {
          error_message = "HTTP " + status_code.to_string()
        }
      }
      None => {
        error_message = "delivery timed out after 5000ms"
      }
    }
  } catch {
    err => {
      error_message = @core.truncate(@core.error_message(err), 300)
    }
  }
  let delivered_at = state.now_micros()
  match existing_delivery_id {
    Some(id) => {
      let existing = state.repo().find(@gen.webhook_delivery_model(), id) catch { _ => None }
      let next_attempts = match existing {
        Some(prev) => prev.attempt_count + 1L
        None => 2L
      }
      try {
        ignore(
          state.repo().execute(
            "UPDATE webhook_deliveries SET status_code = ?, response_body = ?, success = ?, attempt_count = ?, error_message = ?, delivered_at = ? WHERE id = ?",
            [
              @record.Int64(status_code),
              @record.Text(response_body),
              @record.Bool(success),
              @record.Int64(next_attempts),
              @record.Text(error_message),
              @record.TimestampUtc(delivered_at),
              @record.Int64(id),
            ],
          ),
        )
      } catch {
        _ => ()
      }
      {
        id,
        webhook_id: hook.id,
        event_name,
        delivery_id,
        payload: payload_str,
        status_code,
        response_body,
        success,
        attempt_count: next_attempts,
        error_message,
        created_at: match existing {
          Some(prev) => prev.created_at
          None => now
        },
        delivered_at,
      }
    }
    None => {
      let row : @gen.WebhookDelivery = {
        id: 0L,
        webhook_id: hook.id,
        event_name,
        delivery_id,
        payload: payload_str,
        status_code,
        response_body,
        success,
        attempt_count: 1L,
        error_message,
        created_at: now,
        delivered_at,
      }
      let new_id = (state.repo().insert(@gen.webhook_delivery_model(), row) catch {
        _ => None
      }).unwrap_or(0L)
      { ..row, id: new_id }
    }
  }
}

///|
pub async fn dispatch_webhook_event(
  state : AppState,
  event_name : String,
  data : Json,
) -> Unit noraise {
  let hooks = state.repo().all(
    @gen.webhook_model(),
    conditions=[@record.where_eq("active", @record.Bool(true))],
    order=Some("id"),
    limit=Some(100),
  ) catch {
    _ => []
  }
  if hooks.is_empty() {
    return
  }
  let now = state.now_micros()
  for hook in hooks {
    let subs = split_webhook_events(hook.events)
    if !subs.contains(event_name) && !subs.contains("*") {
      continue
    }
    let delivery_id = @core.uuid_v4(state.rng()) catch {
      _ => "wh-" + hook.id.to_string() + "-" + now.to_string()
    }
    let envelope = Json::object(
      Map([
        ("event", Json::string(event_name)),
        ("delivery_id", Json::string(delivery_id)),
        ("occurred_at", Json::string(@core.format_utc_timestamp(now))),
        ("data", data),
      ]),
    )
    ignore(
      deliver_webhook_record(
        state,
        hook,
        event_name,
        delivery_id,
        envelope.stringify(),
      ),
    )
  }
}

///|
async fn load_webhooks_view_data(
  state : AppState,
) -> (Array[@views.WebhookEntry], Array[@views.WebhookDeliveryEntry]) {
  let hooks = state.repo().all(
    @gen.webhook_model(),
    order=Some("id"),
    direction=@record.Desc,
    limit=Some(50),
  ) catch {
    _ => []
  }
  let hook_names : Map[Int64, String] = Map([])
  let hook_entries : Array[@views.WebhookEntry] = []
  for h in hooks {
    let label = if h.name.is_empty() { h.payload_url } else { h.name }
    hook_names[h.id] = label
    hook_entries.push({
      id: h.id,
      name: h.name,
      payload_url: h.payload_url,
      has_signing_key: !h.secret.is_empty(),
      events: split_webhook_events(h.events),
      active: h.active,
      created_at: h.created_at,
    })
  }
  let deliveries = state.repo().all(
    @gen.webhook_delivery_model(),
    order=Some("id"),
    direction=@record.Desc,
    limit=Some(50),
  ) catch {
    _ => []
  }
  let delivery_entries : Array[@views.WebhookDeliveryEntry] = []
  for d in deliveries {
    delivery_entries.push({
      id: d.id,
      webhook_id: d.webhook_id,
      webhook_name: hook_names.get(d.webhook_id).unwrap_or("#" + d.webhook_id.to_string()),
      event_name: d.event_name,
      delivery_id: d.delivery_id,
      status_code: d.status_code,
      response_body: d.response_body,
      success: d.success,
      attempt_count: d.attempt_count,
      error_message: d.error_message,
      delivered_at: d.delivered_at,
    })
  }
  (hook_entries, delivery_entries)
}

///|
pub fn admin_webhooks_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let admin = require_admin(state, ctx.request())
    let (hooks, deliveries) = load_webhooks_view_data(state)
    let frame = frame_for(state, ctx, Some(admin))
    ctx.html_ok(
      @views.admin_webhooks_page(
        frame,
        hooks,
        deliveries,
        all_webhook_events(),
        Map([]),
      ),
    )
  }
}

///|
pub fn create_webhook_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let admin = require_admin(state, ctx.request())
    let pairs = ctx.form_pairs()
    let name = @core.truncate(form_text(pairs, "name").trim().to_owned(), 80)
    let payload_url = form_text(pairs, "payload_url").trim().to_owned()
    let signing_key = form_text(pairs, "secret").trim().to_owned()
    let active = form_checkbox(pairs, "active")
    let chosen_events = parse_webhook_events_from_pairs(pairs)
    let errors : Array[(String, String)] = []
    if !valid_webhook_url(payload_url) {
      errors.push((
        "payload_url",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorWebhookUrlInvalid),
      ))
    }
    if chosen_events.is_empty() {
      errors.push((
        "events",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorWebhookEventsRequired),
      ))
    }
    if !errors.is_empty() {
      let (hooks, deliveries) = load_webhooks_view_data(state)
      let frame = frame_for(state, ctx, Some(admin))
      return ctx.html(
        @http.Status::unprocessable_entity(),
        @views.admin_webhooks_page(
          frame,
          hooks,
          deliveries,
          all_webhook_events(),
          @views.errors_map(errors),
          draft_name=name,
          draft_url=payload_url,
          draft_events=chosen_events,
        ),
      )
    }
    let now = state.now_micros()
    let events_csv = chosen_events.join(",")
    let row : @gen.Webhook = {
      id: 0L,
      name,
      payload_url,
      secret: signing_key,
      events: events_csv,
      active,
      created_by_id: admin.id,
      created_at: now,
      updated_at: now,
    }
    let hook_id = (state.repo().insert(@gen.webhook_model(), row) catch {
      err => raise @controller.Conflict(@record.DbError::message(err))
    }).unwrap_or(0L)
    log_staff(state, admin, "create_webhook", "webhook", hook_id, payload_url)
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashWebhookCreated))
    ctx.redirect_to("/admin/webhooks")
  }
}

///|
pub fn update_webhook_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let admin = require_admin(state, ctx.request())
    let id = ctx.param_int("id").to_int64()
    let hook = match (state.repo().find(@gen.webhook_model(), id) catch { _ => None }) {
      Some(h) => h
      None => raise @controller.NotFound(resource="webhook")
    }
    let pairs = ctx.form_pairs()
    let name = @core.truncate(form_text(pairs, "name").trim().to_owned(), 80)
    let payload_url = form_text(pairs, "payload_url").trim().to_owned()
    let submitted_key = form_text(pairs, "secret").trim().to_owned()
    let next_key = if submitted_key.is_empty() { hook.secret } else { submitted_key }
    let active = form_checkbox(pairs, "active")
    let chosen_events = parse_webhook_events_from_pairs(pairs)
    let errors : Array[(String, String)] = []
    if !valid_webhook_url(payload_url) {
      errors.push((
        "payload_url",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorWebhookUrlInvalid),
      ))
    }
    if chosen_events.is_empty() {
      errors.push((
        "events",
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorWebhookEventsRequired),
      ))
    }
    if !errors.is_empty() {
      let (hooks, deliveries) = load_webhooks_view_data(state)
      let frame = frame_for(state, ctx, Some(admin))
      return ctx.html(
        @http.Status::unprocessable_entity(),
        @views.admin_webhooks_page(
          frame,
          hooks,
          deliveries,
          all_webhook_events(),
          @views.errors_map(errors),
        ),
      )
    }
    let now = state.now_micros()
    ignore(
      state.repo().execute(
        "UPDATE webhooks SET name = ?, payload_url = ?, secret = ?, events = ?, active = ?, updated_at = ? WHERE id = ?",
        [
          @record.Text(name),
          @record.Text(payload_url),
          @record.Text(next_key),
          @record.Text(chosen_events.join(",")),
          @record.Bool(active),
          @record.TimestampUtc(now),
          @record.Int64(id),
        ],
      ),
    )
    log_staff(state, admin, "update_webhook", "webhook", id, payload_url)
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashWebhookUpdated))
    ctx.redirect_to("/admin/webhooks")
  }
}

///|
pub fn delete_webhook_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let admin = require_admin(state, ctx.request())
    let id = ctx.param_int("id").to_int64()
    ignore(
      state.repo().execute("DELETE FROM webhook_deliveries WHERE webhook_id = ?", [
        @record.Int64(id),
      ]),
    )
    ignore(
      state.repo().execute("DELETE FROM webhooks WHERE id = ?", [
        @record.Int64(id),
      ]),
    )
    log_staff(state, admin, "delete_webhook", "webhook", id, "")
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashWebhookDeleted))
    ctx.redirect_to("/admin/webhooks")
  }
}

///|
pub fn ping_webhook_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let admin = require_admin(state, ctx.request())
    let id = ctx.param_int("id").to_int64()
    let hook = match (state.repo().find(@gen.webhook_model(), id) catch { _ => None }) {
      Some(h) => h
      None => raise @controller.NotFound(resource="webhook")
    }
    let now = state.now_micros()
    let delivery_id = @core.uuid_v4(state.rng()) catch {
      _ => "ping-" + id.to_string() + "-" + now.to_string()
    }
    let payload_json = Json::object(
      Map([
        ("event", Json::string("ping")),
        ("delivery_id", Json::string(delivery_id)),
        ("occurred_at", Json::string(@core.format_utc_timestamp(now))),
        (
          "data",
          Json::object(
            Map([
              ("webhook_id", Json::number(id.to_double())),
              ("triggered_by", Json::string(admin.username)),
            ]),
          ),
        ),
      ]),
    )
    let result = deliver_webhook_record(
      state,
      hook,
      "ping",
      delivery_id,
      payload_json.stringify(),
    )
    log_staff(state, admin, "ping_webhook", "webhook", id, result.status_code.to_string())
    ctx.flash().notice(
      t_args_req_key(
        ctx.request(),
        @gen.I18nKey::ServerFlashWebhookPingSent,
        Map([("status", result.status_code.to_string())]),
      ),
    )
    ctx.redirect_to("/admin/webhooks")
  }
}

///|
pub fn retry_webhook_delivery_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let admin = require_admin(state, ctx.request())
    let delivery_id = ctx.param_int("id").to_int64()
    let delivery = match (
      state.repo().find(@gen.webhook_delivery_model(), delivery_id) catch {
        _ => None
      }
    ) {
      Some(d) => d
      None => raise @controller.NotFound(resource="webhook delivery")
    }
    let hook = match (
      state.repo().find(@gen.webhook_model(), delivery.webhook_id) catch {
        _ => None
      }
    ) {
      Some(h) => h
      None => raise @controller.NotFound(resource="webhook")
    }
    let result = deliver_webhook_record(
      state,
      hook,
      delivery.event_name,
      delivery.delivery_id,
      delivery.payload,
      existing_delivery_id=Some(delivery.id),
    )
    log_staff(
      state,
      admin,
      "retry_webhook",
      "webhook_delivery",
      delivery.id,
      result.status_code.to_string(),
    )
    ctx.flash().notice(
      t_args_req_key(
        ctx.request(),
        @gen.I18nKey::ServerFlashWebhookRetried,
        Map([("status", result.status_code.to_string())]),
      ),
    )
    ctx.redirect_to("/admin/webhooks")
  }
}
