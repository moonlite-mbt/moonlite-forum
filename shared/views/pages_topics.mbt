//! Topic listing, topic detail and composer pages.

///|
pub(all) struct PostView {
  post : PostRowView
  author : AuthorView
  liked : Bool
  can_edit : Bool
  can_flag : Bool
}

///|
pub(all) struct TopicPageOptions {
  author : AuthorView
  category : CategoryView
  parent_category : CategoryView?
  tags : Array[String]
  posts : Array[PostView]
  participants : Array[AuthorView]
  split_from : (String, String)?
  page : Int32
  page_count : Int32
  bookmarked : Bool
  watching : Bool
  can_moderate : Bool
  can_reply : Bool
  can_whisper : Bool
  timer_close_at : Int64?
  draft : String
  reply_to : Int64
  errors : Map[String, Array[String]]
}

///|
fn listing_tabs(frame : Frame, category : CategoryView?, sort : String) -> @view.VNode {
  let base = match category {
    Some(value) => category_path(value)
    None => "/latest"
  }
  let latest = if sort == "top" { base + "?sort=latest" } else { base }
  let top = if sort == "top" { base + "?sort=top" } else { base + "?sort=top" }
  ui_tabs(
    [
      (frame.t_key(@gen.I18nKey::NavLatest), latest, sort != "top"),
      (frame.t_key(@gen.I18nKey::NavTop), top, sort == "top"),
    ],
    class="tabs",
    tab_class="tab",
    active_class="tab-active",
  )
}

///|
pub fn listing_page(
  frame : Frame,
  title : String,
  description : String,
  cards : Array[TopicCard],
  categories : Array[CategoryView],
  category : CategoryView?,
  sort : String,
  page : Int32,
  has_more : Bool,
  base_path : String,
  next_url : String,
) -> @view.VNode {
  let heading : Array[@view.VNode] = []
  match category {
    Some(value) => {
      let banner_head : Array[@view.VNode] = [
        @view.span([], attrs=[
          @view.attr_class("category-banner-color"),
          @view.attr("style", "background-color: #" + value.color),
        ]),
        @view.h1([@view.text(value.name)], attrs=[
          @view.attr_class("category-banner-title"),
        ]),
        @view.span([@view.text(value.topic_count.to_string() + frame.t_key(@gen.I18nKey::TopicsCategoryTopicCountSuffix))], attrs=[
          @view.attr_class("category-banner-count"),
        ]),
      ]
      let banner : Array[@view.VNode] = [
        @view.div(banner_head, attrs=[@view.attr_class("category-banner-head")]),
      ]
      if !value.description.is_empty() {
        banner.push(@view.p([@view.text(value.description)], attrs=[
          @view.attr_class("category-banner-description"),
        ]))
      }
      heading.push(@view.div(banner, attrs=[
        @view.attr_class("category-banner"),
        @view.attr("style", "border-top: 3px solid #" + value.color),
      ]))
    }
    None => {
      heading.push(@view.h1([@view.text(title)]))
      if !description.is_empty() {
        heading.push(@view.p([@view.text(description)], attrs=[
          @view.attr_class("page-description"),
        ]))
      }
    }
  }
  let content : Array[@view.VNode] = [
    @view.div(heading, attrs=[@view.attr_class("page-header")]),
  ]
  match category {
    Some(_) => content.push(listing_tabs(frame, category, sort))
    None => ()
  }
  content.push(
    @view.div(topic_list(frame, cards, frame.t_key(@gen.I18nKey::EmptyTopics)), attrs=[
      @view.attr_id("topic-list"),
      @view.attr("data-next-url", next_url),
    ]),
  )
  content.push(pagination(frame, base_path, page, has_more))
  let sidebar : Array[@view.VNode] = []
  for node in category_sidebar(frame, categories) {
    sidebar.push(node)
  }
  sidebar.push(about_sidebar(frame))
  page_with_sidebar(frame, title, content, sidebar)
}

///|
fn post_meta(frame : Frame, view : PostView) -> Array[@view.VNode] {
  let post = view.post
  let nodes = [
    ui_badge("#" + post.post_number.to_string(), attrs=[@view.attr_class("post-number")]),
    @view.span([
      @view.a(safe_url(author_path(view.author)), [
        @view.text(view.author.username),
      ], attrs=[@view.attr("data-user-card", view.author.username)]),
    ], attrs=[@view.attr_class("post-author")]),
    ui_badge(time_ago_long(frame.now(), post.created_at), attrs=[@view.attr_class("post-age")]),
  ]
  if post.wiki {
    nodes.push(ui_badge(frame.t_key(@gen.I18nKey::TopicsPostWikiBadge), attrs=[
      @view.attr_class("post-wiki-badge"),
    ]))
  }
  if post.whisper {
    nodes.push(ui_badge(frame.t_key(@gen.I18nKey::TopicsPostWhisperBadge), attrs=[
      @view.attr_class("post-whisper-badge"),
    ]))
  }
  nodes
}

///|
fn post_action_forms(frame : Frame, topic : TopicView, view : PostView) -> @view.VNode {
  let post = view.post
  let nodes : Array[@view.VNode] = []
  match frame.viewer {
    Some(_) => {
      let label = if view.liked {
        frame.t_key(@gen.I18nKey::TopicsPostUnlike) + post.like_count.to_string()
      } else {
        frame.t_key(@gen.I18nKey::TopicsPostLike) + post.like_count.to_string()
      }
      nodes.push(
        @view.form_with_csrf(
          safe_url(topic_path_view(topic) + "/posts/" + post.id.to_string() + "/like"),
          frame.csrf_token,
          [
            ui_button(label, attrs=[
              @view.attr("type", "submit"),
              @view.attr_class(if view.liked { "action-button liked" } else { "action-button" }),
            ]),
          ],
          attrs=[@view.attr_class("inline-form")],
        ),
      )
      nodes.push(
        ui_link_button(
          frame.t_key(@gen.I18nKey::TopicsPostQuote),
          topic_path_view(topic) + "?quote=" + post.post_number.to_string() + "#reply",
          attrs=[@view.attr_class("action-button")],
        ),
      )
      if view.can_edit {
        nodes.push(
          ui_link_button(
            frame.t_key(@gen.I18nKey::TopicsPostEdit),
            "/posts/" + post.id.to_string() + "/edit",
            attrs=[@view.attr_class("action-button")],
          ),
        )
      }
      if frame.staff() {
        nodes.push(
          @view.form_with_csrf(
            safe_url("/posts/" + post.id.to_string() + "/move"),
            frame.csrf_token,
            [
              ui_input(
                name="target_topic_id",
                input_type="number",
                attrs=[
                  @view.attr("min", "1"),
                  @view.attr("placeholder", frame.t_key(@gen.I18nKey::TopicsPostTopicIdPlaceholder)),
                  @view.attr_class("slow-mode-input topic-id-input"),
                  @view.attr("aria-label", frame.t_key(@gen.I18nKey::TopicsPostMoveToTopicId)),
                ],
              ),
              ui_button(frame.t_key(@gen.I18nKey::TopicsPostMove), attrs=[
                @view.attr("type", "submit"),
                @view.attr_class("action-button"),
              ]),
            ],
            attrs=[@view.attr_class("inline-form")],
          ),
        )
        nodes.push(
          @view.form_with_csrf(
            safe_url("/posts/" + post.id.to_string() + "/wiki"),
            frame.csrf_token,
            [
              ui_button(frame.t_key(@gen.I18nKey::TopicsPostWikiToggle), attrs=[
                @view.attr("type", "submit"),
                @view.attr_class("action-button"),
              ]),
            ],
            attrs=[@view.attr_class("inline-form")],
          ),
        )
      }
      if view.can_flag {
        nodes.push(
          @view.form_with_csrf(
            safe_url("/posts/" + post.id.to_string() + "/flag"),
            frame.csrf_token,
            [
              select_field("reason", [
                ("inappropriate", frame.t_key(@gen.I18nKey::TopicsFlagInappropriate)),
                ("off_topic", frame.t_key(@gen.I18nKey::TopicsFlagOffTopic)),
                ("spam", frame.t_key(@gen.I18nKey::TopicsFlagSpam)),
              ], attrs=[@view.attr_class("flag-reason")]),
              ui_button(frame.t_key(@gen.I18nKey::TopicsFlag), attrs=[
                @view.attr("type", "submit"),
                @view.attr_class("action-button danger"),
              ]),
            ],
            attrs=[@view.attr_class("inline-form flag-form")],
          ),
        )
      }
    }
    None => ()
  }
  @view.div(nodes, attrs=[@view.attr_class("post-actions")])
}

///|
fn reply_notice(frame : Frame, view : PostView) -> Array[@view.VNode] {
  if view.post.reply_to_post_number <= 0L {
    []
  } else {
    [
      @view.div([
        @view.a(
          safe_url("#" + post_anchor(view.post.reply_to_post_number)),
          [@view.text(frame.t_key(@gen.I18nKey::TopicsPostReplyingTo) + view.post.reply_to_post_number.to_string())],
        ),
      ], attrs=[@view.attr_class("reply-notice")]),
    ]
  }
}

///|
fn post_card(
  frame : Frame,
  topic : TopicView,
  view : PostView,
  quoted_by~ : Array[Int64] = [],
) -> @view.VNode {
  let body : Array[@view.VNode] = [
    @view.div([
      @view.a(safe_url(author_path(view.author)), [avatar(view.author)], attrs=[
        @view.attr_class("avatar-link"),
      ]),
      @view.div(post_meta(frame, view), attrs=[@view.attr_class("post-header")]),
      @view.div([post_action_forms(frame, topic, view)], attrs=[
        @view.attr_class("post-header-actions"),
      ]),
    ], attrs=[@view.attr_class("post-head")]),
  ]
  for node in reply_notice(frame, view) {
    body.push(node)
  }
  body.push(@view.div([@view.raw(@view.SafeHtml::trusted(view.post.cooked))], attrs=[
    @view.attr_class("post-body"),
  ]))
  if view.post.version > 1L {
    body.push(
      @view.div([
        @view.text(
          frame.t_key(@gen.I18nKey::TopicsPostEditedPrefix) + time_ago(frame.now(), view.post.updated_at, i18n=Some(frame.i18n)) + frame.t_key(@gen.I18nKey::TopicsPostEditedSuffix),
        ),
        @view.text(" · "),
        @view.a(
          safe_url("/posts/" + view.post.id.to_string() + "/revisions"),
          [@view.text(frame.t_key(@gen.I18nKey::TopicsPostHistory))],
        ),
      ], attrs=[@view.attr_class("post-edited")]),
    )
  }
  if !quoted_by.is_empty() {
    let links : Array[@view.VNode] = []
    for number in quoted_by {
      links.push(
        @view.a(safe_url("#" + post_anchor(number)), [
          @view.text("#" + number.to_string()),
        ], attrs=[@view.attr_class("post-quoted-link")]),
      )
    }
    body.push(
      @view.div([
        @view.span([@view.text(frame.t_key(@gen.I18nKey::TopicsPostQuotedBy))], attrs=[
          @view.attr_class("post-quoted-label"),
        ]),
        @view.span(links, attrs=[@view.attr_class("post-quoted-links")]),
      ], attrs=[@view.attr_class("post-quoted-by")]),
    )
  }
  @view.article(body, attrs=[
    @view.attr_id(post_anchor(view.post.post_number)),
    @view.attr_class("post"),
    @view.attr("data-wiki", if view.post.wiki { "true" } else { "false" }),
    @view.attr("data-whisper", if view.post.whisper { "true" } else { "false" }),
  ])
}

///|
fn topic_admin_bar(frame : Frame, topic : TopicView, options : TopicPageOptions) -> @view.VNode {
  if !options.can_moderate {
    return @view.VNode::Empty
  }
  let path = topic_path_view(topic) + "/moderate"
  let toggle = fn(action : String, label : String) {
    @view.form_with_csrf(safe_url(path), frame.csrf_token, [
      @view.input(attrs=[
        @view.attr("type", "hidden"),
        @view.attr("name", "action"),
        @view.attr("value", action),
      ]),
      ui_button(label, attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("action-button"),
      ]),
    ], attrs=[@view.attr_class("inline-form")])
  }
  let slow_mode = @view.form_with_csrf(safe_url(path), frame.csrf_token, [
    ui_input(
      name="seconds",
      value=topic.slow_mode_seconds.to_string(),
      input_type="number",
      attrs=[
        @view.attr("min", "0"),
        @view.attr("max", "3600"),
        @view.attr_class("slow-mode-input"),
        @view.attr("aria-label", frame.t_key(@gen.I18nKey::TopicsAdminSlowModeSeconds)),
      ],
    ),
    ui_button(frame.t_key(@gen.I18nKey::TopicsAdminSlowMode), attrs=[
      @view.attr("type", "submit"),
      @view.attr_class("action-button"),
    ]),
  ], attrs=[@view.attr_class("inline-form slow-mode-form")])
  let timer_form = @view.form_with_csrf(
    safe_url(topic_path_view(topic) + "/timer"),
    frame.csrf_token,
    [
      @view.input(attrs=[
        @view.attr("type", "hidden"),
        @view.attr("name", "action"),
        @view.attr("value", "schedule"),
      ]),
      ui_input(
        name="hours",
        value="24",
        input_type="number",
        attrs=[
          @view.attr("min", "1"),
          @view.attr("max", "8760"),
          @view.attr("aria-label", frame.t_key(@gen.I18nKey::TopicsAdminAutoHours)),
          @view.attr_class("slow-mode-input topic-id-input"),
        ],
      ),
      ui_button(frame.t_key(@gen.I18nKey::TopicsAdminAutoSchedule), attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("action-button"),
      ]),
    ],
    attrs=[@view.attr_class("inline-form")],
  )
  let timer_cancel = match options.timer_close_at {
    Some(_) =>
      @view.form_with_csrf(
        safe_url(topic_path_view(topic) + "/timer"),
        frame.csrf_token,
        [
          @view.input(attrs=[
            @view.attr("type", "hidden"),
            @view.attr("name", "action"),
            @view.attr("value", "cancel"),
          ]),
          ui_button(frame.t_key(@gen.I18nKey::TopicsAdminAutoCancel), attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("action-button"),
          ]),
        ],
        attrs=[@view.attr_class("inline-form")],
      )
    None => @view.VNode::Empty
  }
  let merge = @view.form_with_csrf(
    safe_url(topic_path_view(topic) + "/merge"),
    frame.csrf_token,
    [
      ui_input(
        name="into_topic_id",
        input_type="number",
        attrs=[
          @view.attr("min", "1"),
          @view.attr("placeholder", frame.t_key(@gen.I18nKey::TopicsPostTopicIdPlaceholder)),
          @view.attr_class("slow-mode-input topic-id-input"),
          @view.attr("aria-label", frame.t_key(@gen.I18nKey::TopicsAdminMergeIntoTopicId)),
        ],
      ),
      ui_button(frame.t_key(@gen.I18nKey::TopicsAdminMerge), attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("action-button"),
      ]),
    ],
    attrs=[@view.attr_class("inline-form")],
  )
  let split = @view.form_with_csrf(
    safe_url(topic_path_view(topic) + "/split"),
    frame.csrf_token,
    [
      ui_input(
        name="title",
        attrs=[
          @view.attr("minlength", "3"),
          @view.attr("maxlength", "200"),
          @view.attr("placeholder", frame.t_key(@gen.I18nKey::TopicsAdminSplitTitle)),
          @view.attr("aria-label", frame.t_key(@gen.I18nKey::TopicsAdminSplitTitle)),
          @view.attr_class("split-title-input"),
        ],
      ),
      ui_input(
        name="from_post_number",
        value="2",
        input_type="number",
        attrs=[
          @view.attr("min", "2"),
          @view.attr("max", topic.highest_post_number.to_string()),
          @view.attr("aria-label", frame.t_key(@gen.I18nKey::TopicsAdminSplitFromPost)),
          @view.attr_class("slow-mode-input topic-id-input"),
        ],
      ),
      ui_button(frame.t_key(@gen.I18nKey::TopicsAdminSplit), attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("action-button"),
      ]),
    ],
    attrs=[@view.attr_class("inline-form split-form")],
  )
  @view.div([
    toggle("pin", if topic.pinned { frame.t_key(@gen.I18nKey::TopicsAdminUnpin) } else { frame.t_key(@gen.I18nKey::TopicsAdminPin) }),
    toggle("close", if topic.closed { frame.t_key(@gen.I18nKey::TopicsAdminOpen) } else { frame.t_key(@gen.I18nKey::TopicsAdminClose) }),
    toggle("archive", if topic.archived { frame.t_key(@gen.I18nKey::TopicsAdminUnarchive) } else { frame.t_key(@gen.I18nKey::TopicsAdminArchive) }),
    toggle("restore", frame.t_key(@gen.I18nKey::TopicsAdminRestore)),
    toggle("delete", frame.t_key(@gen.I18nKey::TopicsAdminDelete)),
    slow_mode,
    timer_form,
    timer_cancel,
    merge,
    split,
  ], attrs=[@view.attr_class("moderation-bar")])
}

///|
fn post_pager(frame : Frame, topic : TopicView, page : Int32, page_count : Int32) -> @view.VNode {
  if page_count <= 1 {
    return @view.VNode::Empty
  }
  let nodes : Array[@view.VNode] = []
  if page > 1 {
    nodes.push(
      ui_link_button(
        frame.t_key(@gen.I18nKey::TopicsPagerPrevious),
        topic_path_view(topic) + "?page=" + (page - 1).to_string(),
        attrs=[@view.attr_class("button")],
      ),
    )
  }
  nodes.push(
    ui_badge(
      frame.t_key(@gen.I18nKey::TopicsPagerPagePrefix) + page.to_string() + frame.t_key(@gen.I18nKey::TopicsPagerPageOf) + page_count.to_string(),
      attrs=[@view.attr_class("page-indicator")],
    ),
  )
  if page < page_count {
    nodes.push(
      ui_link_button(
        frame.t_key(@gen.I18nKey::TopicsPagerNext),
        topic_path_view(topic) + "?page=" + (page + 1).to_string(),
        attrs=[@view.attr_class("button")],
      ),
    )
  }
  @view.nav(nodes, attrs=[@view.attr_class("pagination")])
}

///|
fn composer(frame : Frame, topic : TopicView, options : TopicPageOptions) -> @view.VNode {
  if !options.can_reply {
    return @view.div([
      @view.text(frame.t_key(@gen.I18nKey::TopicsComposerClosedNotice)),
    ], attrs=[@view.attr_class("closed-notice")])
  }
  match frame.viewer {
    None =>
      @view.div([
        @view.text(frame.t_key(@gen.I18nKey::TopicsComposerJoinPrefix)),
        @view.a(safe_url("/login?next=" + topic_path_view(topic)), [@view.text(frame.t_key(@gen.I18nKey::TopicsComposerLogIn))]),
        @view.text(frame.t_key(@gen.I18nKey::TopicsComposerOr)),
        @view.a(safe_url("/signup"), [@view.text(frame.t_key(@gen.I18nKey::TopicsComposerSignUp))]),
        @view.text(frame.t_key(@gen.I18nKey::TopicsComposerToReply)),
      ], attrs=[@view.attr_class("join-notice")])
    Some(user) => {
      let children : Array[@view.VNode] = [
        avatar_viewer(user, size="sm"),
        @view.div([
          markdown_editor(
            value=options.draft,
            draft_key="topic_" + topic.id.to_string(),
            errors=options.errors,
            rows="8",
            upload_url="/uploads",
            editor_script=frame.editor_script(), i18n=Some(frame.i18n),
          ),
        ], attrs=[@view.attr_class("composer-main")]),
        @view.div([
          @view.input(attrs=[
            @view.attr("type", "hidden"),
            @view.attr("name", "reply_to"),
            @view.attr("value", options.reply_to.to_string()),
          ]),
          if options.can_whisper {
            @view.label([
              @view.input(attrs=[
                @view.attr("type", "checkbox"),
                @view.attr("name", "whisper"),
                @view.attr("value", "1"),
              ]),
              @view.text(frame.t_key(@gen.I18nKey::TopicsComposerWhisper)),
            ], attrs=[@view.attr_class("whisper-toggle")])
          } else {
            @view.VNode::Empty
          },
          ui_button(frame.t_key(@gen.I18nKey::TopicsReply), attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("button button-primary"),
          ]),
        ], attrs=[@view.attr_class("composer-actions")]),
      ]
      @view.div([
        @view.form_with_csrf(
          safe_url(topic_path_view(topic) + "/posts"),
          frame.csrf_token,
          children,
          attrs=[@view.attr_id("reply"), @view.attr_class("composer")],
        ),
      ])
    }
  }
}

///|
pub fn topic_page(
  frame : Frame,
  topic : TopicView,
  options : TopicPageOptions,
) -> @view.VNode {
  let heading : Array[@view.VNode] = []
  if topic.archetype == "private_message" {
    heading.push(ui_badge(frame.t_key(@gen.I18nKey::TopicsPrivateMessage), attrs=[
      @view.attr_class("topic-flag"),
    ]))
  }
  if topic.archetype != "private_message" {
    match options.parent_category {
      Some(parent) => {
        heading.push(
          @view.a(safe_url(category_path(parent)), [@view.text(parent.name)], attrs=[
            @view.attr_class("breadcrumb-link"),
          ]),
        )
        heading.push(@view.span([@view.text(" / ")], attrs=[
          @view.attr_class("breadcrumb-sep"),
        ]))
      }
      None => ()
    }
    heading.push(category_pill(options.category))
  }
  heading.push(@view.h1([@view.text(topic.title)], attrs=[@view.attr_class("topic-title")]))
  match options.split_from {
    Some((title, path)) =>
      heading.push(
        @view.a(safe_url(path), [
          @view.text(frame.t_key(@gen.I18nKey::TopicsSplitFromPrefix) + title),
        ], attrs=[@view.attr_class("breadcrumb-link split-from")]),
      )
    None => ()
  }
  match options.timer_close_at {
    Some(_) =>
      heading.push(ui_badge(frame.t_key(@gen.I18nKey::LayoutTopicAutoClose), attrs=[
        @view.attr_class("topic-flag"),
      ]))
    None => ()
  }
  let tag_nodes : Array[@view.VNode] = []
  for tag in options.tags {
    tag_nodes.push(tag_pill(tag))
  }
  let subscribe : Array[@view.VNode] = []
  match frame.viewer {
    Some(viewer) => {
      subscribe.push(
        @view.form_with_csrf(
          safe_url(topic_path_view(topic) + "/bookmark"),
          frame.csrf_token,
          [
            ui_button(
              if options.bookmarked { frame.t_key(@gen.I18nKey::TopicsBookmarked) } else { frame.t_key(@gen.I18nKey::TopicsBookmark) },
              attrs=[
                @view.attr("type", "submit"),
                @view.attr_class(if options.bookmarked { "action-button liked" } else { "action-button" }),
              ],
            ),
          ],
          attrs=[@view.attr_class("inline-form")],
        ),
      )
      subscribe.push(
        @view.form_with_csrf(
          safe_url(topic_path_view(topic) + "/watch"),
          frame.csrf_token,
          [
            ui_button(
              if options.watching { frame.t_key(@gen.I18nKey::TopicsWatching) } else { frame.t_key(@gen.I18nKey::TopicsWatch) },
              attrs=[
                @view.attr("type", "submit"),
                @view.attr_class(if options.watching { "action-button liked" } else { "action-button" }),
              ],
            ),
          ],
          attrs=[@view.attr_class("inline-form")],
        ),
      )
      if viewer.id != topic.user_id {
        subscribe.push(
          @view.form_with_csrf(
            safe_url(topic_path_view(topic) + "/flag"),
            frame.csrf_token,
            [
              select_field(
                "reason",
                [
                  ("inappropriate", frame.t_key(@gen.I18nKey::TopicsFlagInappropriate)),
                  ("off_topic", frame.t_key(@gen.I18nKey::TopicsFlagOffTopic)),
                  ("spam", frame.t_key(@gen.I18nKey::TopicsFlagSpam)),
                ],
                label=Some(frame.t_key(@gen.I18nKey::TopicsFlagTopic)),
                attrs=[@view.attr_class("flag-reason topic-header-select")],
              ),
              ui_button(frame.t_key(@gen.I18nKey::TopicsFlag), attrs=[
                @view.attr("type", "submit"),
                @view.attr_class("action-button"),
              ]),
            ],
            attrs=[@view.attr_class("inline-form topic-flag-form")],
          ),
        )
      }
    }
    None => ()
  }
  let content : Array[@view.VNode] = [
    @view.div([
      @view.div(heading, attrs=[@view.attr_class("topic-header-main")]),
      @view.div([
        @view.div(tag_nodes, attrs=[@view.attr_class("topic-tags")]),
        @view.div(subscribe, attrs=[@view.attr_class("topic-subscribe")]),
      ], attrs=[@view.attr_class("topic-header-side")]),
    ], attrs=[@view.attr_class("topic-header")]),
    @view.div([
      @view.span([@view.text(frame.t_key(@gen.I18nKey::TopicsStartedBy))]),
      @view.a(safe_url(author_path(options.author)), [
        @view.text(options.author.username),
      ]),
      @view.span([@view.text(" · " + pluralize(topic.posts_count, frame.t_key(@gen.I18nKey::TopicsPostSingular), frame.t_key(@gen.I18nKey::TopicsPostPlural)))]),
      @view.span([@view.text(" · " + topic.views.to_string() + frame.t_key(@gen.I18nKey::TopicsViewsSuffix))]),
    ], attrs=[@view.attr_class("topic-submeta")]),
    topic_admin_bar(frame, topic, options),
  ]
  let quoted_by : Map[Int64, Array[Int64]] = Map([])
  for view in options.posts {
    if view.post.reply_to_post_number > 0L {
      let key = view.post.reply_to_post_number
      let existing : Array[Int64] = match quoted_by.get(key) {
        Some(list) => list
        None => []
      }
      existing.push(view.post.post_number)
      quoted_by[key] = existing
    }
  }
  let posts : Array[@view.VNode] = []
  for view in options.posts {
    let quoted : Array[Int64] = match quoted_by.get(view.post.post_number) {
      Some(list) => list
      None => []
    }
    posts.push(post_card(frame, topic, view, quoted_by=quoted))
  }
  let posts_column : Array[@view.VNode] = [
    @view.div(posts, attrs=[@view.attr_id("topic-posts")]),
    post_pager(frame, topic, options.page, options.page_count),
  ]
  let participants : Array[@view.VNode] = []
  for participant in options.participants {
    participants.push(
      @view.a(safe_url(author_path(participant)), [
        avatar(participant, size="sm"),
      ], attrs=[
        @view.attr("data-user-card", participant.username),
        @view.attr("title", participant.username),
        @view.attr_class("timeline-participant"),
      ]),
    )
  }
  let timeline : Array[@view.VNode] = [
    @view.div([
      @view.strong([@view.text(topic.posts_count.to_string())]),
      @view.text(frame.t_key(@gen.I18nKey::TopicsTimelinePosts)),
    ], attrs=[@view.attr_class("timeline-count")]),
    ui_progress(options.posts.length().to_int64(), max=topic.posts_count),
    @view.div([
      @view.span([@view.text(frame.t_key(@gen.I18nKey::TopicsTimelineParticipants))], attrs=[
        @view.attr_class("timeline-participants-label"),
      ]),
      @view.div(participants, attrs=[@view.attr_class("timeline-participants")]),
    ], attrs=[@view.attr_class("timeline-section")]),
    @view.a(safe_url("#reply"), [@view.text(frame.t_key(@gen.I18nKey::TopicsReply))], attrs=[
      @view.attr_class("timeline-reply"),
    ]),
    @view.a(safe_url("#topic-posts"), [@view.text(frame.t_key(@gen.I18nKey::TopicsBackToTop))], attrs=[
      @view.attr_class("timeline-top"),
    ]),
  ]
  content.push(@view.div([
    @view.div(posts_column, attrs=[@view.attr_class("topic-main-col")]),
    @view.div(timeline, attrs=[@view.attr_class("topic-timeline")]),
  ], attrs=[@view.attr_class("topic-layout")]))
  if options.can_reply {
    content.push(composer(frame, topic, options))
  }
  page(frame, topic.title, content)
}

///|
pub(all) struct ComposerValues {
  title : String
  raw : String
  category_id : Int64
  tags : String
}

///|
pub fn new_topic_page(
  frame : Frame,
  categories : Array[CategoryView],
  values : ComposerValues,
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let options : Array[(String, String)] = []
  for category in categories {
    options.push((category.id.to_string(), category.name))
  }
  let content : Array[@view.VNode] = [
    @view.h1([@view.text(frame.t_key(@gen.I18nKey::TopicsCreateTopic))]),
    @view.form_with_csrf(safe_url("/t"), frame.csrf_token, [
      @view.text_field(
        "title",
        label=Some(frame.t_key(@gen.I18nKey::TopicsNewTopicTitleLabel)),
        value=values.title,
        errors~,
        required=true,
        attrs=[@view.attr_class("title-input")],
      ),
      select_field(
        "category_id",
        options,
        label=Some(frame.t_key(@gen.I18nKey::TopicsNewTopicCategoryLabel)),
        selected=Some(values.category_id.to_string()),
        errors~,
      ),
      @view.text_field(
        "tags",
        label=Some(frame.t_key(@gen.I18nKey::TopicsNewTopicTagsLabel)),
        value=values.tags,
        errors~,
      ),
      markdown_editor(
        value=values.raw,
        draft_key="new_topic",
        errors~,
        rows="12",
        upload_url="/uploads",
        editor_script=frame.editor_script(), i18n=Some(frame.i18n),
      ),
      ui_button(frame.t_key(@gen.I18nKey::TopicsNewTopicSubmit), attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary"),
      ]),
    ], attrs=[@view.attr_class("stacked composer-page")]),
  ]
  page(frame, frame.t_key(@gen.I18nKey::TopicsCreateTopic), content)
}

///|
pub fn edit_post_page(
  frame : Frame,
  topic : TopicView,
  view : PostView,
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let content : Array[@view.VNode] = [
    @view.h1([@view.text(frame.t_key(@gen.I18nKey::TopicsEditPostTitlePrefix) + view.post.post_number.to_string())]),
    @view.p([
      @view.a(safe_url(topic_path_view(topic)), [@view.text(frame.t_key(@gen.I18nKey::TopicsBackTo) + topic.title)]),
    ], attrs=[@view.attr_class("breadcrumb")]),
    @view.form_with_csrf(
      safe_url("/posts/" + view.post.id.to_string()),
      frame.csrf_token,
      [
        markdown_editor(
          value=view.post.raw,
          errors~,
          rows="12",
          upload_url="/uploads",
          editor_script=frame.editor_script(), i18n=Some(frame.i18n),
        ),
        ui_button(frame.t_key(@gen.I18nKey::TopicsEditPostSave), attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-primary"),
        ]),
      ],
      http_method="patch",
      attrs=[@view.attr_class("stacked")],
    ),
  ]
  page(frame, frame.t_key(@gen.I18nKey::TopicsEditPostTitle), content)
}
