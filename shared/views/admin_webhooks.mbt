//! Admin Outgoing Webhooks management and delivery log views (`/admin/webhooks`).

///|
fn webhook_event_label(frame : Frame, ev : String) -> String {
  match ev {
    "topic_created" => frame.t_key(@gen.I18nKey::AdminWebhooksEventTopicCreated)
    "topic_updated" => frame.t_key(@gen.I18nKey::AdminWebhooksEventTopicUpdated)
    "topic_deleted" => frame.t_key(@gen.I18nKey::AdminWebhooksEventTopicDeleted)
    "post_created" => frame.t_key(@gen.I18nKey::AdminWebhooksEventPostCreated)
    "post_updated" => frame.t_key(@gen.I18nKey::AdminWebhooksEventPostUpdated)
    "post_deleted" => frame.t_key(@gen.I18nKey::AdminWebhooksEventPostDeleted)
    "user_created" => frame.t_key(@gen.I18nKey::AdminWebhooksEventUserCreated)
    "flag_created" => frame.t_key(@gen.I18nKey::AdminWebhooksEventFlagCreated)
    _ => ev
  }
}

///|
fn webhook_event_checkboxes(
  frame : Frame,
  all_events : Array[String],
  selected : Array[String],
  id_prefix : String,
) -> @view.VNode {
  let boxes : Array[@view.VNode] = []
  for ev in all_events {
    let checked = selected.contains(ev)
    let input_attrs : Array[@view.Attr] = [
      @view.attr("type", "checkbox"),
      @view.attr("name", "events"),
      @view.attr("value", ev),
      @view.attr("id", id_prefix + "_" + ev),
    ]
    if checked {
      input_attrs.push(@view.attr("checked", ""))
    }
    boxes.push(
      @view.label([
        @view.input(attrs=input_attrs),
        @view.span([@view.text(webhook_event_label(frame, ev))]),
      ], attrs=[@view.attr_class("webhook-event-item")]),
    )
  }
  @view.div(boxes, attrs=[@view.attr_class("webhook-events-grid")])
}

///|
pub fn admin_webhooks_page(
  frame : Frame,
  hooks : Array[WebhookEntry],
  deliveries : Array[WebhookDeliveryEntry],
  all_events : Array[String],
  errors : Map[String, Array[String]],
  draft_name~ : String = "",
  draft_url~ : String = "",
  draft_events~ : Array[String] = [],
) -> @view.VNode {
  let initial_events = if draft_events.is_empty() {
    ["topic_created", "post_created", "flag_created"]
  } else {
    draft_events
  }
  let create_form = @view.form_with_csrf(
    safe_url("/admin/webhooks"),
    frame.csrf_token,
    [
      ui_field(
        frame.t_key(@gen.I18nKey::AdminWebhooksName),
        [
          ui_input(
            name="name",
            value=draft_name,
            errors~,
            attrs=[@view.attr("id", "wh_name"), @view.attr("maxlength", "80")],
          ),
        ],
        name="name",
        errors~,
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::AdminWebhooksPayloadUrl),
        [
          ui_input(
            name="payload_url",
            value=draft_url,
            input_type="url",
            placeholder="https://hooks.example.com/forum",
            errors~,
            attrs=[@view.attr("id", "wh_url"), @view.attr("required", "")],
          ),
        ],
        name="payload_url",
        errors~,
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::AdminWebhooksSecret),
        [
          ui_input(
            name="secret",
            input_type="text",
            placeholder=frame.t_key(@gen.I18nKey::AdminWebhooksSecretHint),
            errors~,
            attrs=[@view.attr("id", "wh_key"), @view.attr("autocomplete", "off")],
          ),
        ],
        name="secret",
        errors~,
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::AdminWebhooksEvents),
        [webhook_event_checkboxes(frame, all_events, initial_events, "new_wh")],
        name="events",
        errors~,
      ),
      @view.checkbox_field(
        "active",
        frame.t_key(@gen.I18nKey::AdminWebhooksActive),
        checked=true,
        errors~,
      ),
      ui_button(frame.t_key(@gen.I18nKey::AdminWebhooksSave), variant="primary", attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary"),
      ]),
    ],
    attrs=[@view.attr_class("stacked")],
  )
  let hook_nodes : Array[@view.VNode] = []
  for hook in hooks {
    let status_badge = if hook.active {
      ui_badge(frame.t_key(@gen.I18nKey::AdminWebhooksActive), attrs=[
        @view.attr_class("badge badge-solved"),
      ])
    } else {
      ui_badge(frame.t_key(@gen.I18nKey::AdminWebhooksInactive), attrs=[
        @view.attr_class("badge"),
      ])
    }
    let event_badges : Array[@view.VNode] = []
    for ev in hook.events {
      event_badges.push(
        ui_badge(webhook_event_label(frame, ev), attrs=[@view.attr_class("tag")]),
      )
    }
    let title_text = if hook.name.is_empty() { hook.payload_url } else { hook.name }
    let edit_form = @view.form_with_csrf(
      safe_url("/admin/webhooks/" + hook.id.to_string()),
      frame.csrf_token,
      [
        ui_field(
          frame.t_key(@gen.I18nKey::AdminWebhooksName),
          [ui_input(name="name", value=hook.name)],
          name="name",
        ),
        ui_field(
          frame.t_key(@gen.I18nKey::AdminWebhooksPayloadUrl),
          [ui_input(name="payload_url", value=hook.payload_url, input_type="url", attrs=[@view.attr("required", "")])],
          name="payload_url",
        ),
        ui_field(
          frame.t_key(@gen.I18nKey::AdminWebhooksSecret),
          [ui_input(name="secret", placeholder=frame.t_key(@gen.I18nKey::AdminWebhooksSecretHint), attrs=[@view.attr("autocomplete", "off")])],
          name="secret",
        ),
        ui_field(
          frame.t_key(@gen.I18nKey::AdminWebhooksEvents),
          [webhook_event_checkboxes(frame, all_events, hook.events, "wh_" + hook.id.to_string())],
          name="events",
        ),
        @view.checkbox_field(
          "active",
          frame.t_key(@gen.I18nKey::AdminWebhooksActive),
          checked=hook.active,
        ),
        ui_button(frame.t_key(@gen.I18nKey::AdminWebhooksUpdate), attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-small button-primary"),
        ]),
      ],
      attrs=[@view.attr_class("stacked webhook-edit-form")],
    )
    let action_bar = @view.div([
      @view.form_with_csrf(
        safe_url("/admin/webhooks/" + hook.id.to_string() + "/ping"),
        frame.csrf_token,
        [
          ui_button(frame.t_key(@gen.I18nKey::AdminWebhooksPing), attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("button button-small"),
          ]),
        ],
        attrs=[@view.attr_class("inline-form")],
      ),
      @view.form_with_csrf(
        safe_url("/admin/webhooks/" + hook.id.to_string() + "/delete"),
        frame.csrf_token,
        [
          ui_button(frame.t_key(@gen.I18nKey::AdminWebhooksDelete), variant="danger", attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("button button-small danger"),
          ]),
        ],
        attrs=[@view.attr_class("inline-form")],
      ),
    ], attrs=[@view.attr_class("webhook-actions")])
    hook_nodes.push(
      ui_card([
        ui_card_header(
          title_text,
          description=Some(hook.payload_url),
        ),
        ui_card_content([
          @view.div([status_badge].iter().concat(event_badges.iter()).collect(), attrs=[
            @view.attr_class("webhook-badges"),
          ]),
          action_bar,
          edit_form,
        ]),
      ], attrs=[@view.attr_class("webhook-card"), @view.attr_id("webhook-" + hook.id.to_string())]),
    )
  }
  let delivery_rows : Array[@view.VNode] = []
  for d in deliveries {
    let status_text = if d.status_code > 0L {
      d.status_code.to_string()
    } else if !d.error_message.is_empty() {
      d.error_message
    } else {
      "0"
    }
    let status_node = if d.success {
      ui_badge(frame.t_key(@gen.I18nKey::AdminWebhooksSuccessBadge) + " · " + status_text, attrs=[
        @view.attr_class("badge badge-solved"),
      ])
    } else {
      ui_badge(frame.t_key(@gen.I18nKey::AdminWebhooksFailedBadge) + " · " + status_text, attrs=[
        @view.attr_class("topic-flag danger-flag"),
      ])
    }
    delivery_rows.push(
      @view.tr([
        @view.td([
          @view.span([@view.text(d.webhook_name)], attrs=[@view.attr_class("meta")]),
          @view.text(" "),
          @view.code([@view.text(d.event_name)]),
        ]),
        @view.td([status_node]),
        @view.td([@view.text(d.attempt_count.to_string())]),
        @view.td([@view.text(time_ago(frame.now(), d.delivered_at))]),
        @view.td([
          @view.form_with_csrf(
            safe_url("/admin/webhooks/deliveries/" + d.id.to_string() + "/retry"),
            frame.csrf_token,
            [
              ui_button(frame.t_key(@gen.I18nKey::AdminWebhooksRetry), attrs=[
                @view.attr("type", "submit"),
                @view.attr_class("button button-small"),
              ]),
            ],
            attrs=[@view.attr_class("inline-form")],
          ),
        ]),
      ]),
    )
  }
  let deliveries_block = if delivery_rows.is_empty() {
    @view.p([@view.text(frame.t_key(@gen.I18nKey::AdminWebhooksNoDeliveries))], attrs=[
      @view.attr_class("meta"),
    ])
  } else {
    @view.div([
      @view.table([
        @view.thead([
          @view.tr([
            @view.th([@view.text(frame.t_key(@gen.I18nKey::AdminWebhooksColEvent))]),
            @view.th([@view.text(frame.t_key(@gen.I18nKey::AdminWebhooksColStatus))]),
            @view.th([@view.text(frame.t_key(@gen.I18nKey::AdminWebhooksColAttempts))]),
            @view.th([@view.text(frame.t_key(@gen.I18nKey::AdminWebhooksColTime))]),
            @view.th([@view.text(frame.t_key(@gen.I18nKey::AdminWebhooksColActions))]),
          ]),
        ]),
        @view.tbody(delivery_rows),
      ], attrs=[@view.attr_class("webhook-table")]),
    ], attrs=[@view.attr_class("table-scroll")])
  }
  let content : Array[@view.VNode] = [
    @view.p([@view.text(frame.t_key(@gen.I18nKey::AdminWebhooksDescription))], attrs=[
      @view.attr_class("meta"),
    ]),
    ui_card([
      ui_card_header(frame.t_key(@gen.I18nKey::AdminWebhooksNewHeading)),
      ui_card_content([create_form]),
    ]),
    @view.h2([@view.text(frame.t_key(@gen.I18nKey::AdminWebhooksConfigured))]),
  ]
  if hook_nodes.is_empty() {
    content.push(
      @view.p([@view.text(frame.t_key(@gen.I18nKey::AdminWebhooksEmpty))], attrs=[
        @view.attr_class("meta"),
      ]),
    )
  } else {
    for node in hook_nodes {
      content.push(node)
    }
  }
  content.push(
    ui_card([
      ui_card_header(frame.t_key(@gen.I18nKey::AdminWebhooksDeliveriesHeading)),
      ui_card_content([deliveries_block]),
    ]),
  )
  admin_page(frame, "webhooks", frame.t_key(@gen.I18nKey::AdminWebhooksTitle), content)
}
