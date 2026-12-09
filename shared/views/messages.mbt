//! messages views.

///|
pub fn messages_page(
  frame : Frame,
  entries : Array[(TopicView, Array[AuthorView], Bool)],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for entry in entries {
    let (topic, participants, unread) = entry
    let names : Array[@view.VNode] = []
    for user in participants {
      names.push(
        @view.span([@view.text(user.username)], attrs=[
          @view.attr_class("participant-chip"),
        ]),
      )
    }
    rows.push(
      @view.a(safe_url(topic_path_view(topic)), [
        @view.div([
          @view.div([
            @view.text(topic.title),
            if unread {
              @view.span([@view.text(frame.t("pages.messages.new_badge"))], attrs=[
                @view.attr_class("unread-badge"),
              ])
            } else {
              @view.VNode::Empty
            },
          ], attrs=[@view.attr_class("message-title")]),
          @view.div([
            @view.span([@view.text(pluralize(topic.reply_count, frame.t("pages.messages.reply"), frame.t("pages.messages.replies")))]),
            @view.text(" · "),
            @view.text(time_ago(frame.now(), topic.last_posted_at, i18n=Some(frame.i18n))),
            @view.text(" · "),
          ], attrs=[@view.attr_class("topic-meta")]),
        ], attrs=[@view.attr_class("message-main")]),
        @view.div(names, attrs=[@view.attr_class("participants")]),
      ], attrs=[@view.attr_class("message-row")]),
    )
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(frame.t("pages.messages.title"))]),
      @view.a(safe_url("/my/messages/new"), [
        @view.text(frame.t("pages.messages.new")),
      ], attrs=[@view.attr_class("button button-primary")]),
    ], attrs=[@view.attr_class("page-header page-header-actions")]),
  ]
  if rows.is_empty() {
    body.push(@view.p([@view.text(frame.t("pages.messages.empty"))], attrs=[
      @view.attr_class("empty-state"),
    ]))
  }
  for row in rows {
    body.push(row)
  }
  page(frame, frame.t("pages.messages.title"), body)
}

///|
pub fn new_message_page(
  frame : Frame,
  errors : Map[String, Array[String]],
  recipients : String,
  title : String,
  raw : String,
) -> @view.VNode {
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(frame.t("pages.messages.new"))]),
      @view.a(safe_url("/my/messages"), [
        @view.text(frame.t("pages.messages.back")),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.form_with_csrf(safe_url("/my/messages"), frame.csrf_token, [
      @view.text_field(
        "recipients",
        label=Some(frame.t("pages.messages.recipients")),
        value=recipients,
        errors~,
      ),
      @view.text_field("title", label=Some(frame.t("pages.messages.title_field")), value=title, errors~),
      @view.textarea_field(
        "raw",
        label=Some(frame.t("pages.messages.message_field")),
        value=raw,
        errors~,
        attrs=[
          @view.attr_class("composer-input tall"),
          @view.attr("data-draft-key", "new_message"),
        ],
      ),
      @view.button([@view.text(frame.t("pages.messages.send"))], attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary"),
      ]),
    ], attrs=[@view.attr_class("stacked composer-page")]),
  ]
  page(frame, frame.t("pages.messages.new"), body)
}
