//! Topic listing, topic detail and composer pages.

///|
pub(all) struct PostView {
  post : PostRowView
  author : AuthorView
  liked : Bool
  can_edit : Bool
  can_flag : Bool
  is_accepted : Bool
  can_accept : Bool
  reactions : Array[ReactionSummary]
  polls : Array[PollView]
  direct_reply_count : Int64
  reply_to_author : String
  reply_to_excerpt : String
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
  bookmark_name : String
  bookmark_reminder_at : Int64
  watching : Bool
  can_moderate : Bool
  can_reply : Bool
  can_whisper : Bool
  timer_close_at : Int64?
  accepted_solution : AcceptedSolutionView?
  draft : String
  reply_to : Int64
  errors : Map[String, Array[String]]
}

///|
fn listing_tabs(
  frame : Frame,
  category : CategoryView?,
  sort : String,
  status_filter : String,
) -> @view.VNode {
  let base = match category {
    Some(value) => category_path(value)
    None => "/latest"
  }
  let suffix = if status_filter == "solved" || status_filter == "unsolved" {
    "status=" + status_filter
  } else {
    ""
  }
  let latest = if suffix.is_empty() {
    if sort == "top" { base + "?sort=latest" } else { base }
  } else if sort == "top" {
    base + "?sort=latest&" + suffix
  } else {
    base + "?" + suffix
  }
  let top = if suffix.is_empty() {
    base + "?sort=top"
  } else {
    base + "?sort=top&" + suffix
  }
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
fn listing_status_tabs(
  frame : Frame,
  base_path : String,
  sort : String,
  status_filter : String,
) -> @view.VNode {
  let mk = fn(status : String) -> String {
    let parts : Array[String] = []
    if sort == "top" && base_path.has_prefix("/c/") {
      parts.push("sort=top")
    }
    if !status.is_empty() {
      parts.push("status=" + status)
    }
    if parts.is_empty() {
      base_path
    } else {
      base_path + "?" + parts.join("&")
    }
  }
  ui_tabs(
    [
      (frame.t_key(@gen.I18nKey::TopicsFilterAll), mk(""), status_filter != "solved" && status_filter != "unsolved"),
      (frame.t_key(@gen.I18nKey::TopicsFilterSolved), mk("solved"), status_filter == "solved"),
      (frame.t_key(@gen.I18nKey::TopicsFilterUnsolved), mk("unsolved"), status_filter == "unsolved"),
    ],
    class="tabs status-filter-tabs",
    tab_class="tab",
    active_class="tab-active",
  )
}

///|
pub fn watch_level_form(
  frame : Frame,
  action : String,
  label : String,
  current_level : Int64,
) -> @view.VNode {
  let options : Array[(String, String)] = [
    ("3", frame.t_key(@gen.I18nKey::WatchLevelWatching)),
    ("2", frame.t_key(@gen.I18nKey::WatchLevelTracking)),
    ("1", frame.t_key(@gen.I18nKey::WatchLevelNormal)),
    ("0", frame.t_key(@gen.I18nKey::WatchLevelMuted)),
  ]
  @view.form_with_csrf(
    safe_url(action),
    frame.csrf_token,
    [
      select_field(
        "notification_level",
        options,
        label=Some(label),
        selected=Some(current_level.to_string()),
      ),
      ui_button(frame.t_key(@gen.I18nKey::WatchUpdate), attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("action-button"),
      ]),
    ],
    attrs=[@view.attr_class("inline-form watch-level-form")],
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
  status_filter~ : String = "",
  category_watch_level~ : Int64 = 1L,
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
      if frame.viewer is Some(_) {
        banner.push(
          watch_level_form(
            frame,
            category_path(value) + "/watch",
            frame.t_key(@gen.I18nKey::WatchCategoryLabel),
            category_watch_level,
          ),
        )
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
    Some(_) => content.push(listing_tabs(frame, category, sort, status_filter))
    None => ()
  }
  if base_path == "/latest" || base_path == "/top" || base_path.has_prefix("/c/") {
    content.push(listing_status_tabs(frame, base_path, sort, status_filter))
  }
  let extra_parts : Array[String] = []
  if sort == "top" && category is Some(_) {
    extra_parts.push("sort=top")
  }
  if status_filter == "solved" || status_filter == "unsolved" {
    extra_parts.push("status=" + status_filter)
  }
  let extra_query = extra_parts.join("&")
  content.push(
    @view.div(topic_list(frame, cards, frame.t_key(@gen.I18nKey::EmptyTopics)), attrs=[
      @view.attr_id("topic-list"),
      @view.attr("data-next-url", next_url),
    ]),
  )
  content.push(pagination(frame, base_path, page, has_more, extra=extra_query))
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
  ]
  if !view.author.title.is_empty() {
    nodes.push(ui_badge(view.author.title, attrs=[@view.attr_class("user-title-badge")]))
  }
  nodes.push(
    ui_badge(time_ago_long(frame.now(), post.created_at), attrs=[@view.attr_class("post-age")]),
  )
  if view.is_accepted {
    nodes.push(ui_badge(frame.t_key(@gen.I18nKey::TopicsSolvedAcceptedBadge), attrs=[
      @view.attr_class("post-solved-badge"),
    ]))
  }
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
  let share_url = topic_path_view(topic) + "?post=" + post.post_number.to_string() + "#" + post_anchor(post.post_number)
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
      if view.can_accept {
        let accept_url = topic_path_view(topic) + "/posts/" + post.id.to_string() + "/accept"
        if view.is_accepted {
          nodes.push(
            @view.form_with_csrf(
              safe_url(accept_url),
              frame.csrf_token,
              [
                ui_button(frame.t_key(@gen.I18nKey::TopicsSolvedUnmark), attrs=[
                  @view.attr("type", "submit"),
                  @view.attr_class("action-button solved-active"),
                ]),
              ],
              http_method="delete",
              attrs=[@view.attr_class("inline-form")],
            ),
          )
        } else {
          nodes.push(
            @view.form_with_csrf(
              safe_url(accept_url),
              frame.csrf_token,
              [
                ui_button(frame.t_key(@gen.I18nKey::TopicsSolvedMark), attrs=[
                  @view.attr("type", "submit"),
                  @view.attr_class("action-button"),
                ]),
              ],
              attrs=[@view.attr_class("inline-form")],
            ),
          )
        }
      }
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
  nodes.push(
    ui_button(frame.t_key(@gen.I18nKey::TopicsPostShare), attrs=[
      @view.attr("type", "button"),
      @view.attr_class("action-button share-trigger"),
      @view.attr("data-share-post", post.post_number.to_string()),
      @view.attr("data-share-url", share_url),
    ]),
  )
  @view.div(nodes, attrs=[@view.attr_class("post-actions")])
}

///|
fn reply_notice(frame : Frame, topic : TopicView, view : PostView) -> Array[@view.VNode] {
  if view.post.reply_to_post_number <= 0L {
    []
  } else {
    let summary_url = topic_path_view(topic) + "/posts/" + view.post.reply_to_post_number.to_string() + "/summary.json"
    let children : Array[@view.VNode] = [
      @view.a(
        safe_url("#" + post_anchor(view.post.reply_to_post_number)),
        [@view.text(frame.t_key(@gen.I18nKey::TopicsPostReplyingTo) + view.post.reply_to_post_number.to_string())],
      ),
    ]
    if !view.reply_to_author.is_empty() {
      children.push(@view.span([@view.text(" (@" + view.reply_to_author + ")")], attrs=[
        @view.attr_class("reply-parent-author"),
      ]))
    }
    children.push(
      ui_button(frame.t_key(@gen.I18nKey::TopicsPostViewParent), attrs=[
        @view.attr("type", "button"),
        @view.attr_class("link-button reply-parent-toggle"),
        @view.attr("data-reply-parent-toggle", ""),
        @view.attr("data-summary-url", summary_url),
        @view.attr("aria-expanded", "false"),
      ]),
    )
    let preview_nodes : Array[@view.VNode] = []
    if !view.reply_to_excerpt.is_empty() {
      preview_nodes.push(@view.p([@view.text(view.reply_to_excerpt)], attrs=[
        @view.attr_class("reply-parent-excerpt"),
      ]))
    }
    [
      @view.div([
        @view.div(children, attrs=[@view.attr_class("reply-notice-bar")]),
        @view.div(preview_nodes, attrs=[
          @view.attr_class("reply-parent-preview hidden"),
          @view.attr("data-reply-parent-preview", ""),
        ]),
      ], attrs=[@view.attr_class("reply-notice")]),
    ]
  }
}

///|
fn post_reactions_bar(frame : Frame, topic : TopicView, view : PostView) -> @view.VNode {
  let post = view.post
  let react_url = topic_path_view(topic) + "/posts/" + post.id.to_string() + "/react"
  let palette : Array[(String, String)] = [
    ("heart", "❤️"),
    ("thumbs_up", "👍"),
    ("tada", "🎉"),
    ("smile", "😄"),
    ("thinking", "🤔"),
    ("rocket", "🚀"),
  ]
  let chips : Array[@view.VNode] = []
  for item in view.reactions {
    let title = item.users.join(", ")
    let label = item.emoji + " " + item.count.to_string()
    match frame.viewer {
      Some(_) =>
        chips.push(
          @view.form_with_csrf(
            safe_url(react_url),
            frame.csrf_token,
            [
              @view.input(attrs=[
                @view.attr("type", "hidden"),
                @view.attr("name", "reaction"),
                @view.attr("value", item.key),
              ]),
              ui_button(label, attrs=[
                @view.attr("type", "submit"),
                @view.attr("title", title),
                @view.attr_class(if item.reacted_by_me {
                  "reaction-chip reaction-chip-active"
                } else {
                  "reaction-chip"
                }),
              ]),
            ],
            attrs=[
              @view.attr_class("inline-form reaction-form"),
              @view.attr("data-reaction-form", post.id.to_string()),
            ],
          ),
        )
      None =>
        chips.push(
          ui_badge(label, attrs=[
            @view.attr_class("reaction-chip"),
            @view.attr("title", title),
          ]),
        )
    }
  }
  match frame.viewer {
    Some(_) => {
      let options : Array[@view.VNode] = []
      for entry in palette {
        let (key, emoji) = entry
        options.push(
          @view.form_with_csrf(
            safe_url(react_url),
            frame.csrf_token,
            [
              @view.input(attrs=[
                @view.attr("type", "hidden"),
                @view.attr("name", "reaction"),
                @view.attr("value", key),
              ]),
              ui_button(emoji, attrs=[
                @view.attr("type", "submit"),
                @view.attr("aria-label", key),
                @view.attr_class("reaction-option"),
              ]),
            ],
            attrs=[
              @view.attr_class("inline-form reaction-form"),
              @view.attr("data-reaction-form", post.id.to_string()),
            ],
          ),
        )
      }
      chips.push(
        @view.VNode::element("details", [
          @view.VNode::element("summary", [
            @view.text("+ " + frame.t_key(@gen.I18nKey::TopicsPostReact)),
          ], attrs=[
            @view.attr_class("action-button reaction-add-btn"),
            @view.attr("aria-label", frame.t_key(@gen.I18nKey::TopicsPostReactAria)),
          ]),
          @view.div(options, attrs=[@view.attr_class("reaction-palette")]),
        ], attrs=[@view.attr_class("reaction-picker")]),
      )
    }
    None => ()
  }
  if chips.is_empty() {
    return @view.VNode::Empty
  }
  @view.div(chips, attrs=[
    @view.attr_class("post-reactions-bar"),
    @view.attr("data-reactions-post", post.id.to_string()),
  ])
}

///|
fn post_card(
  frame : Frame,
  topic : TopicView,
  view : PostView,
  quoted_by~ : Array[Int64] = [],
) -> @view.VNode {
  let share_url = topic_path_view(topic) + "?post=" + view.post.post_number.to_string() + "#" + post_anchor(view.post.post_number)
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
    @view.div([
      @view.p([@view.text(frame.t_key(@gen.I18nKey::TopicsPostShareTitle))], attrs=[
        @view.attr_class("share-popover-title"),
      ]),
      @view.div([
        ui_input(name="share_url", value=share_url, attrs=[
          @view.attr("readonly", ""),
          @view.attr_class("share-url-input"),
          @view.attr("data-share-input", ""),
        ]),
        ui_button(frame.t_key(@gen.I18nKey::TopicsPostCopyLink), attrs=[
          @view.attr("type", "button"),
          @view.attr_class("button button-primary share-copy-btn"),
          @view.attr("data-share-copy", ""),
          @view.attr("data-label-copy", frame.t_key(@gen.I18nKey::TopicsPostCopyLink)),
          @view.attr("data-label-copied", frame.t_key(@gen.I18nKey::TopicsPostCopied)),
        ]),
      ], attrs=[@view.attr_class("share-popover-row")]),
    ], attrs=[
      @view.attr_class("post-share-popover hidden"),
      @view.attr("data-share-popover", view.post.post_number.to_string()),
    ]),
  ]
  for node in reply_notice(frame, topic, view) {
    body.push(node)
  }
  body.push(@view.div([@view.raw(@view.SafeHtml::trusted(view.post.cooked))], attrs=[
    @view.attr_class("post-body"),
  ]))
  body.push(post_polls_section(frame, view.polls))
  body.push(post_reactions_bar(frame, topic, view))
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
  if view.direct_reply_count > 0L || !quoted_by.is_empty() {
    let footer_items : Array[@view.VNode] = []
    if view.direct_reply_count > 0L {
      let suffix = if view.direct_reply_count == 1L {
        frame.t_key(@gen.I18nKey::TopicsPostReplySingularSuffix)
      } else {
        frame.t_key(@gen.I18nKey::TopicsPostRepliesCountSuffix)
      }
      let replies_url = topic_path_view(topic) + "/posts/" + view.post.post_number.to_string() + "/replies.json"
      footer_items.push(
        ui_button(view.direct_reply_count.to_string() + suffix + " ▾", attrs=[
          @view.attr("type", "button"),
          @view.attr_class("action-button post-replies-toggle"),
          @view.attr("data-post-replies-toggle", view.post.post_number.to_string()),
          @view.attr("data-replies-url", replies_url),
          @view.attr("aria-expanded", "false"),
        ]),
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
      footer_items.push(
        @view.span([@view.text(frame.t_key(@gen.I18nKey::TopicsPostQuotedBy))], attrs=[
          @view.attr_class("post-quoted-label"),
        ]),
      )
      footer_items.push(@view.span(links, attrs=[@view.attr_class("post-quoted-links")]))
    }
    body.push(@view.div(footer_items, attrs=[@view.attr_class("post-quoted-by")]))
    if view.direct_reply_count > 0L {
      body.push(@view.div([], attrs=[
        @view.attr_class("post-replies-drawer hidden"),
        @view.attr("data-post-replies-drawer", view.post.post_number.to_string()),
      ]))
    }
  }
  @view.article(body, attrs=[
    @view.attr_id(post_anchor(view.post.post_number)),
    @view.attr_class(if view.is_accepted { "post post-solved" } else { "post" }),
    @view.attr("data-post-number", view.post.post_number.to_string()),
    @view.attr("data-created-at", time_ago(frame.now(), view.post.created_at, i18n=Some(frame.i18n))),
    @view.attr("data-wiki", if view.post.wiki { "true" } else { "false" }),
    @view.attr("data-whisper", if view.post.whisper { "true" } else { "false" }),
    @view.attr("data-accepted", if view.is_accepted { "true" } else { "false" }),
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
  let pin_buttons : Array[@view.VNode] = []
  if !topic.pinned {
    pin_buttons.push(toggle("pin_globally", frame.t_key(@gen.I18nKey::TopicsModPinGlobally)))
    pin_buttons.push(toggle("pin_category", frame.t_key(@gen.I18nKey::TopicsModPinCategory)))
  } else {
    pin_buttons.push(toggle("unpin", frame.t_key(@gen.I18nKey::TopicsModUnpin)))
    if topic.pinned_globally {
      pin_buttons.push(toggle("pin_category", frame.t_key(@gen.I18nKey::TopicsModPinCategory)))
    } else {
      pin_buttons.push(toggle("pin_globally", frame.t_key(@gen.I18nKey::TopicsModPinGlobally)))
    }
  }
  let bar_items : Array[@view.VNode] = []
  for btn in pin_buttons {
    bar_items.push(btn)
  }
  bar_items.push(
    toggle("close", if topic.closed { frame.t_key(@gen.I18nKey::TopicsAdminOpen) } else { frame.t_key(@gen.I18nKey::TopicsAdminClose) }),
  )
  bar_items.push(
    toggle("archive", if topic.archived { frame.t_key(@gen.I18nKey::TopicsAdminUnarchive) } else { frame.t_key(@gen.I18nKey::TopicsAdminArchive) }),
  )
  bar_items.push(toggle("restore", frame.t_key(@gen.I18nKey::TopicsAdminRestore)))
  bar_items.push(toggle("delete", frame.t_key(@gen.I18nKey::TopicsAdminDelete)))
  bar_items.push(slow_mode)
  bar_items.push(timer_form)
  bar_items.push(timer_cancel)
  bar_items.push(merge)
  bar_items.push(split)
  @view.div(bar_items, attrs=[@view.attr_class("moderation-bar")])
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

fn accepted_solution_card(
  frame : Frame,
  topic : TopicView,
  solution : AcceptedSolutionView,
) -> @view.VNode {
  let target = topic_path_view(topic) + "?post=" + solution.post_number.to_string() + "#" + post_anchor(solution.post_number)
  @view.div([
    @view.div([
      ui_badge(frame.t_key(@gen.I18nKey::TopicsSolvedAcceptedBadge), attrs=[
        @view.attr_class("post-solved-badge"),
      ]),
      @view.span([
        @view.text(frame.t_key(@gen.I18nKey::TopicsSolvedAcceptedBy)),
        @view.a(safe_url(author_path(solution.author)), [
          @view.text("@" + solution.author.username),
        ], attrs=[@view.attr("data-user-card", solution.author.username)]),
        @view.text(frame.t_key(@gen.I18nKey::TopicsSolvedAcceptedIn) + solution.post_number.to_string()),
      ], attrs=[@view.attr_class("accepted-solution-meta")]),
      ui_link_button(
        frame.t_key(@gen.I18nKey::TopicsSolvedJumpTo),
        target,
        variant="secondary",
        size="sm",
        attrs=[@view.attr_class("accepted-solution-jump")],
      ),
    ], attrs=[@view.attr_class("accepted-solution-head")]),
    if !solution.excerpt.is_empty() {
      @view.p([@view.text(solution.excerpt)], attrs=[
        @view.attr_class("accepted-solution-excerpt"),
      ])
    } else {
      @view.VNode::Empty
    },
  ], attrs=[@view.attr_class("accepted-solution-card")])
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
  if topic.pinned_globally {
    heading.push(ui_badge(frame.t_key(@gen.I18nKey::LayoutTopicPinnedGlobally), attrs=[
      @view.attr_class("topic-flag topic-pin-global"),
    ]))
  } else if topic.pinned {
    heading.push(ui_badge(frame.t_key(@gen.I18nKey::LayoutTopicPinnedCategory), attrs=[
      @view.attr_class("topic-flag topic-pin-category"),
    ]))
  }
  if topic.accepted_post_id > 0L {
    heading.push(ui_badge(frame.t_key(@gen.I18nKey::LayoutTopicSolved), attrs=[
      @view.attr_class("topic-solved-badge"),
    ]))
  }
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
      let bookmark_panel_children : Array[@view.VNode] = [
        @view.input(attrs=[
          @view.attr("type", "hidden"),
          @view.attr("name", "mode"),
          @view.attr("value", "save"),
        ]),
        ui_field(
          frame.t_key(@gen.I18nKey::TopicsBookmarkNoteLabel),
          [
            ui_input(
              name="bookmark_name",
              value=options.bookmark_name,
              placeholder=frame.t_key(@gen.I18nKey::TopicsBookmarkNotePlaceholder),
              attrs=[@view.attr("maxlength", "140")],
            ),
          ],
          name="bookmark_name",
        ),
        select_field(
          "reminder_hours",
          [
            ("0", frame.t_key(@gen.I18nKey::TopicsBookmarkReminderNone)),
            ("1", frame.t_key(@gen.I18nKey::TopicsBookmarkReminder1h)),
            ("24", frame.t_key(@gen.I18nKey::TopicsBookmarkReminder24h)),
            ("168", frame.t_key(@gen.I18nKey::TopicsBookmarkReminder168h)),
          ],
          label=Some(frame.t_key(@gen.I18nKey::TopicsBookmarkReminderLabel)),
        ),
        @view.div([
          ui_button(frame.t_key(@gen.I18nKey::TopicsBookmarkSave), attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("button button-primary"),
          ]),
        ], attrs=[@view.attr_class("bookmark-popover-actions")]),
      ]
      let bookmark_popover_body : Array[@view.VNode] = [
        @view.form_with_csrf(
          safe_url(topic_path_view(topic) + "/bookmark"),
          frame.csrf_token,
          bookmark_panel_children,
          attrs=[@view.attr_class("bookmark-save-form")],
        ),
      ]
      if options.bookmarked {
        bookmark_popover_body.push(
          @view.form_with_csrf(
            safe_url(topic_path_view(topic) + "/bookmark"),
            frame.csrf_token,
            [
              @view.input(attrs=[
                @view.attr("type", "hidden"),
                @view.attr("name", "mode"),
                @view.attr("value", "remove"),
              ]),
              ui_button(frame.t_key(@gen.I18nKey::TopicsBookmarkRemove), attrs=[
                @view.attr("type", "submit"),
                @view.attr_class("action-button danger"),
              ]),
            ],
            attrs=[@view.attr_class("bookmark-remove-form")],
          ),
        )
      }
      subscribe.push(
        @view.VNode::element("details", [
          @view.VNode::element("summary", [
            @view.text(frame.t_key(@gen.I18nKey::TopicsBookmarkOptions)),
          ], attrs=[@view.attr_class("action-button bookmark-options-btn")]),
          @view.div(bookmark_popover_body, attrs=[@view.attr_class("bookmark-popover")]),
        ], attrs=[@view.attr_class("bookmark-details")]),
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
  let mut inserted_solution = false
  for view in options.posts {
    let quoted : Array[Int64] = match quoted_by.get(view.post.post_number) {
      Some(list) => list
      None => []
    }
    posts.push(post_card(frame, topic, view, quoted_by=quoted))
    if view.post.post_number == 1L {
      match options.accepted_solution {
        Some(solution) => {
          posts.push(accepted_solution_card(frame, topic, solution))
          inserted_solution = true
        }
        None => ()
      }
    }
  }
  if !inserted_solution {
    match options.accepted_solution {
      Some(solution) => posts.insert(0, accepted_solution_card(frame, topic, solution))
      None => ()
    }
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
  let max_post = if topic.highest_post_number > 0L { topic.highest_post_number } else { 1L }
  let current_post = match options.posts {
    [first, ..] => first.post.post_number
    [] => 1L
  }
  let start_label = time_ago(frame.now(), topic.created_at, i18n=Some(frame.i18n))
  let end_label = time_ago(frame.now(), topic.last_posted_at, i18n=Some(frame.i18n))
  let topic_url = topic_path_view(topic)
  let timeline : Array[@view.VNode] = [
    @view.div([
      @view.div([
        @view.strong([@view.text(current_post.to_string())], attrs=[
          @view.attr("data-timeline-current", ""),
        ]),
        @view.span([@view.text(frame.t_key(@gen.I18nKey::TopicsTimelineOf) + max_post.to_string())], attrs=[
          @view.attr("data-timeline-total", max_post.to_string()),
        ]),
      ], attrs=[@view.attr_class("timeline-fraction")]),
      @view.div([
        @view.text(topic.posts_count.to_string() + frame.t_key(@gen.I18nKey::TopicsTimelinePosts)),
      ], attrs=[@view.attr_class("timeline-subcount")]),
    ], attrs=[@view.attr_class("timeline-count")]),
    @view.div([
      @view.span([@view.text(start_label)], attrs=[@view.attr_class("timeline-date-start")]),
      @view.div([
        @view.input(attrs=[
          @view.attr("type", "range"),
          @view.attr("min", "1"),
          @view.attr("max", max_post.to_string()),
          @view.attr("value", current_post.to_string()),
          @view.attr("aria-label", frame.t_key(@gen.I18nKey::TopicsTimelineJumpLabel)),
          @view.attr_class("timeline-range"),
          @view.attr("data-timeline-range", ""),
          @view.attr("data-topic-url", topic_url),
        ]),
      ], attrs=[@view.attr_class("timeline-track")]),
      @view.span([@view.text(end_label)], attrs=[
        @view.attr_class("timeline-date-end"),
        @view.attr("data-timeline-current-date", ""),
      ]),
    ], attrs=[@view.attr_class("timeline-scrubber")]),
    @view.div([
      @view.a(safe_url(topic_url + "?post=1#post-1"), [
        @view.text(frame.t_key(@gen.I18nKey::TopicsTimelineFirst)),
      ], attrs=[@view.attr_class("timeline-jump-link")]),
      @view.a(safe_url(topic_url + "?post=" + max_post.to_string() + "#" + post_anchor(max_post)), [
        @view.text(frame.t_key(@gen.I18nKey::TopicsTimelineLast)),
      ], attrs=[@view.attr_class("timeline-jump-link")]),
    ], attrs=[@view.attr_class("timeline-jumps")]),
    @view.form(safe_url(topic_url), [
      ui_input(
        name="post",
        value=current_post.to_string(),
        input_type="number",
        attrs=[
          @view.attr("min", "1"),
          @view.attr("max", max_post.to_string()),
          @view.attr("aria-label", frame.t_key(@gen.I18nKey::TopicsTimelineJumpLabel)),
          @view.attr_class("timeline-jump-input"),
        ],
      ),
      ui_button(frame.t_key(@gen.I18nKey::TopicsTimelineJump), attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("action-button"),
      ]),
    ], http_method="get", attrs=[@view.attr_class("timeline-jump-form")]),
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
  let template_entries : Map[String, Json] = Map([])
  for category in categories {
    options.push((category.id.to_string(), category.name))
    if !category.topic_template.is_empty() {
      template_entries[category.id.to_string()] = Json::string(category.topic_template)
    }
  }
  let templates_json = Json::object(template_entries).stringify()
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
    ], attrs=[
      @view.attr_class("stacked composer-page"),
      @view.attr("data-category-templates", templates_json),
    ]),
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
