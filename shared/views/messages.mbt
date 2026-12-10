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
        ui_badge(user.username, attrs=[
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
              ui_badge(frame.t_key(@gen.I18nKey::PagesMessagesNewBadge), attrs=[
                @view.attr_class("unread-badge"),
              ])
            } else {
              @view.VNode::Empty
            },
          ], attrs=[@view.attr_class("message-title")]),
          @view.div([
            @view.span([@view.text(pluralize(topic.reply_count, frame.t_key(@gen.I18nKey::PagesMessagesReply), frame.t_key(@gen.I18nKey::PagesMessagesReplies)))]),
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
      @view.h1([@view.text(frame.t_key(@gen.I18nKey::PagesMessagesTitle))]),
      ui_link_button(
        frame.t_key(@gen.I18nKey::PagesMessagesNew),
        "/my/messages/new",
        attrs=[@view.attr_class("button button-primary")],
      ),
    ], attrs=[@view.attr_class("page-header page-header-actions")]),
  ]
  if rows.is_empty() {
    body.push(@view.p([@view.text(frame.t_key(@gen.I18nKey::PagesMessagesEmpty))], attrs=[
      @view.attr_class("empty-state"),
    ]))
  }
  for row in rows {
    body.push(row)
  }
  page(frame, frame.t_key(@gen.I18nKey::PagesMessagesTitle), body)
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
      @view.h1([@view.text(frame.t_key(@gen.I18nKey::PagesMessagesNew))]),
      ui_link_button(
        frame.t_key(@gen.I18nKey::PagesMessagesBack),
        "/my/messages",
        attrs=[@view.attr_class("muted-link")],
      ),
    ], attrs=[@view.attr_class("page-header")]),
    @view.form_with_csrf(safe_url("/my/messages"), frame.csrf_token, [
      ui_field(
        frame.t_key(@gen.I18nKey::PagesMessagesRecipients),
        [ui_input(name="recipients", value=recipients, errors~, attrs=[@view.attr("id", "recipients")])],
        name="recipients",
        errors~,
        attrs=[@view.attr_class("field field-recipients")],
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::PagesMessagesTitleField),
        [ui_input(name="title", value=title, errors~, attrs=[@view.attr("id", "title")])],
        name="title",
        errors~,
        attrs=[@view.attr_class("field field-title")],
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::PagesMessagesMessageField),
        [
          ui_textarea(
            name="raw",
            value=raw,
            errors~,
            attrs=[
              @view.attr_class("composer-input tall"),
              @view.attr("id", "raw"),
              @view.attr("data-draft-key", "new_message"),
            ],
          ),
        ],
        name="raw",
        errors~,
        attrs=[@view.attr_class("field field-raw")],
      ),
      ui_button(frame.t_key(@gen.I18nKey::PagesMessagesSend), attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary"),
      ]),
    ], attrs=[@view.attr_class("stacked composer-page")]),
  ]
  page(frame, frame.t_key(@gen.I18nKey::PagesMessagesNew), body)
}
