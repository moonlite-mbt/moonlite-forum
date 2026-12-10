//! Shared page shell and the components every list view reuses.

///|
fn avatar_letters(display : String, username : String, size : String) -> @view.VNode {
  ui_avatar(avatar_letter_of(display, username), size=size, attrs=[
    @view.attr_class("avatar avatar-" + size),
  ])
}

///|
fn avatar_img_node(
  display : String,
  username : String,
  size : String,
  upload_id : Int64,
) -> @view.VNode {
  if upload_id > 0L {
    let label = if display.is_empty() { username } else { display }
    @view.VNode::element("img", [], attrs=[
      @view.attr_class("avatar avatar-" + size + " avatar-img"),
      @view.attr("src", "/uploads/" + upload_id.to_string()),
      @view.attr("alt", label),
      @view.attr("loading", "lazy"),
    ])
  } else {
    avatar_letters(display, username, size)
  }
}

///|
pub fn avatar(user : AuthorView, size~ : String = "md") -> @view.VNode {
  avatar_img_node(user.name, user.username, size, user.avatar_upload_id)
}

///|
pub fn avatar_viewer(
  viewer : @view.Viewer,
  size~ : String = "md",
  upload_id~ : Int64 = 0L,
) -> @view.VNode {
  match viewer.name {
    Some(name) => avatar_img_node(name, viewer.label, size, upload_id)
    None => avatar_img_node("", viewer.label, size, upload_id)
  }
}

///|
pub fn category_pill(category : CategoryView) -> @view.VNode {
  let style = "background-color: #" + category.color + ";"
  ui_badge(category.name, attrs=[
    @view.attr_class("category-pill"),
    @view.attr("style", style),
  ])
}

///|
pub fn tag_pill(tag : String) -> @view.VNode {
  @view.a(safe_url("/tag/" + tag), [@view.text(tag)], attrs=[
    @view.attr_class("tag-pill"),
  ])
}

///|
fn nav_link(frame : Frame, path : String, label : String, name : String) -> @view.VNode {
  let active = if frame.path == path || frame.path.has_prefix(path + "/") {
    " nav-link nav-link-active"
  } else {
    " nav-link"
  }
  @view.a(safe_url(path), [@view.text(label)], attrs=[
    @view.attr_class(active.trim().to_owned()),
    @view.attr("data-nav", name),
  ])
}

///|
fn search_form(frame : Frame) -> @view.VNode {
  @view.div([
    @view.form(safe_url("/search"), [
      ui_input(
        name="q",
        input_type="search",
        placeholder=frame.t_key(@gen.I18nKey::LayoutSearchPlaceholder),
        attrs=[
          @view.attr_class("search-input"),
          @view.attr("data-autocomplete", "/search/autocomplete"),
          @view.attr("autocomplete", "off"),
        ],
      ),
    ], http_method="get", attrs=[@view.attr_class("search-form")]),
    @view.div([], attrs=[
      @view.attr_id("search-suggestions"),
      @view.attr_class("suggestions hidden"),
    ]),
  ], attrs=[@view.attr_class("search-wrap")])
}

///|
fn viewer_menu(frame : Frame) -> Array[@view.VNode] {
  match frame.viewer {
    Some(user) => {
      let badge : Array[@view.VNode] = []
      if frame.unread_notifications > 0L {
        badge.push(
          ui_badge(frame.unread_notifications.to_string(), attrs=[
            @view.attr_class("count-badge"),
          ]),
        )
      }
      let account_items : Array[@view.VNode] = [
        @view.a(safe_url("/unread"), [@view.text(frame.t_key(@gen.I18nKey::LayoutNavUnread))], attrs=[
          @view.attr_class("ui-dropdown-item"),
        ]),
        @view.a(safe_url("/new"), [@view.text(frame.t_key(@gen.I18nKey::LayoutNavNew))], attrs=[
          @view.attr_class("ui-dropdown-item"),
        ]),
        @view.a(safe_url("/my/bookmarks"), [@view.text(frame.t_key(@gen.I18nKey::LayoutNavBookmarks))], attrs=[
          @view.attr_class("ui-dropdown-item"),
        ]),
        @view.a(safe_url("/my/likes"), [@view.text(frame.t_key(@gen.I18nKey::LayoutNavMyLikes))], attrs=[
          @view.attr_class("ui-dropdown-item"),
        ]),
        @view.a(safe_url("/my/messages"), [@view.text(frame.t_key(@gen.I18nKey::NavMessages))], attrs=[
          @view.attr_class("ui-dropdown-item"),
        ]),
        @view.a(safe_url("/drafts"), [@view.text(frame.t_key(@gen.I18nKey::NavDrafts))], attrs=[
          @view.attr_class("ui-dropdown-item"),
        ]),
        @view.a(safe_url("/preferences"), [@view.text(frame.t_key(@gen.I18nKey::NavPreferences))], attrs=[
          @view.attr_class("ui-dropdown-item"),
        ]),
      ]
      if frame.staff() {
        account_items.push(
          @view.a(safe_url("/admin"), [@view.text(frame.t_key(@gen.I18nKey::NavAdmin))], attrs=[
            @view.attr_class("ui-dropdown-item"),
          ]),
        )
      }
      account_items.push(
        @view.form_with_csrf(safe_url("/logout"), frame.csrf_token, [
          ui_button(
            frame.t_key(@gen.I18nKey::NavLogout),
            attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("ui-dropdown-item"),
            ],
          ),
        ], http_method="delete", attrs=[@view.attr_class("inline-form")]),
      )
      let account_menu = ui_dropdown([
        @view.span([
          @view.a(safe_url(user_path_name(user.label)), [
            avatar_viewer(user, size="sm", upload_id=frame.viewer_avatar_upload_id()),
            @view.span([@view.text(user.label)], attrs=[
              @view.attr_class("nav-user-name"),
            ]),
          ], attrs=[@view.attr_class("nav-user-link")]),
          @view.icon(name="chevron-right", size=12L),
        ], attrs=[@view.attr_class("nav-user")]),
      ], account_items)
      [
        ui_link_button(
          frame.t_key(@gen.I18nKey::NavNewTopic),
          "/t/new",
          attrs=[@view.attr_class("button button-primary")],
        ),
        @view.div([
          @view.button([
            @view.span([@view.text(frame.t_key(@gen.I18nKey::NavAlerts))]),
            @view.span([], attrs=[
              @view.attr_id("unread-count"),
              @view.attr_class(if frame.unread_notifications > 0L {
                "count-badge"
              } else {
                "count-badge hidden"
              }),
              @view.attr("data-unread", frame.unread_notifications.to_string()),
            ]),
          ], attrs=[
            @view.attr_id("notification-bell"),
            @view.attr_class("nav-link bell-button"),
            @view.attr("type", "button"),
            @view.attr("data-notifications", "/notifications.json"),
            @view.attr("aria-label", frame.t_key(@gen.I18nKey::LayoutNavNotificationsAria)),
          ]),
          @view.div([], attrs=[
            @view.attr_id("notification-dropdown"),
            @view.attr_class("dropdown-panel hidden"),
          ]),
        ], attrs=[@view.attr_class("notification-wrap")]),
        account_menu,
      ]
    }
    None => [
      @view.a(safe_url("/login"), [@view.text(frame.t_key(@gen.I18nKey::NavLogin))], attrs=[
        @view.attr_class("nav-link"),
      ]),
      ui_link_button(
        frame.t_key(@gen.I18nKey::NavSignup),
        "/signup",
        attrs=[@view.attr_class("button button-primary")],
      ),
    ]
  }
}

///|
fn floating_controls(frame : Frame) -> @view.VNode {
  let locale_path = if frame.locale() == "zh" { "/locale/en" } else { "/locale/zh" }
  @view.div([
    ui_link_button(
      frame.t_key(@gen.I18nKey::LayoutLocaleSwitch),
      locale_path,
      attrs=[@view.attr_class("floating-tool locale-switch")],
    ),
    ui_button(
      frame.t_key(@gen.I18nKey::LayoutNavDark),
      attrs=[
        @view.attr_id("theme-toggle"),
        @view.attr_class("floating-tool theme-toggle"),
        @view.attr("type", "button"),
        @view.attr("aria-label", frame.t_key(@gen.I18nKey::LayoutNavToggleDarkMode)),
        @view.attr("aria-pressed", "false"),
        @view.attr("data-label-light", frame.t_key(@gen.I18nKey::LayoutNavLight)),
        @view.attr("data-label-dark", frame.t_key(@gen.I18nKey::LayoutNavDark)),
      ],
    ),
  ], attrs=[@view.attr_class("floating-tools")])
}

///|
fn flash_nodes(frame : Frame) -> Array[@view.VNode] {
  let nodes : Array[@view.VNode] = []
  match frame.notice {
    Some(message) =>
      nodes.push(ui_alert([@view.text(message)], attrs=[
        @view.attr_class("flash flash-notice"),
      ]))
    None => ()
  }
  match frame.alert {
    Some(message) =>
      nodes.push(ui_alert([@view.text(message)], attrs=[
        @view.attr_class("flash flash-alert"),
      ]))
    None => ()
  }
  nodes
}

///|
pub fn page(
  frame : Frame,
  title : String,
  body : Array[@view.VNode],
) -> @view.VNode {
  let head : Array[@view.VNode] = []
  match frame.importmap() {
    Some(node) => head.push(node)
    None => ()
  }
  head.push(ml_theme_bootstrap(nonce=frame.csp_nonce()))
  match frame.script {
    Some(node) => head.push(node)
    None => ()
  }
  for node in frame.stylesheets() {
    head.push(node)
  }
  match frame.stylesheet {
    Some(href) =>
      head.push(
        @view.link(attrs=[
          @view.attr("rel", "stylesheet"),
          @view.attr_href(safe_url(href)),
        ]),
      )
    None => ()
  }
  match frame.importmap() {
    Some(_) =>
      match frame.csp_nonce() {
        Some(nonce) =>
          head.push(
            @view.script([@view.raw(
              @view.SafeHtml::trusted(
                "import Alpine from \"alpine\";window.Alpine=Alpine;Alpine.start();",
              ),
            )], attrs=[@view.attr("type", "module"), @view.attr("nonce", nonce)]),
          )
        None => ()
      }
    None => ()
  }
  let navbar_children : Array[@view.VNode] = [
    @view.a(safe_url("/"), [@view.text(frame.site_name)], attrs=[
      @view.attr_class("brand"),
    ]),
    nav_link(frame, "/latest", frame.t_key(@gen.I18nKey::NavLatest), "latest"),
    nav_link(frame, "/top", frame.t_key(@gen.I18nKey::NavTop), "top"),
    nav_link(frame, "/categories", frame.t_key(@gen.I18nKey::LayoutNavCategories), "categories"),
    ui_dropdown([
      @view.span([
        @view.text(frame.t_key(@gen.I18nKey::LayoutNavMore)),
        @view.icon(name="chevron-right", size=12L),
      ], attrs=[@view.attr_class("nav-link")]),
    ], [
      @view.a(safe_url("/tags"), [@view.text(frame.t_key(@gen.I18nKey::NavTags))], attrs=[
        @view.attr_class("ui-dropdown-item"),
      ]),
      @view.a(safe_url("/u"), [@view.text(frame.t_key(@gen.I18nKey::LayoutNavMembers))], attrs=[
        @view.attr_class("ui-dropdown-item"),
      ]),
      @view.a(safe_url("/g"), [@view.text(frame.t_key(@gen.I18nKey::LayoutNavGroups))], attrs=[
        @view.attr_class("ui-dropdown-item"),
      ]),
      @view.a(safe_url("/badges"), [@view.text(frame.t_key(@gen.I18nKey::LayoutNavBadges))], attrs=[
        @view.attr_class("ui-dropdown-item"),
      ]),
    ]),
    search_form(frame),
  ]
  for node in viewer_menu(frame) {
    navbar_children.push(node)
  }
  let content : Array[@view.VNode] = [
    @view.header(navbar_children, attrs=[@view.attr_class("navbar")]),
  ]
  for node in flash_nodes(frame) {
    content.push(node)
  }
  content.push(@view.main_tag(body, attrs=[
    @view.attr_class("page"),
    @view.attr("data-copy-code", frame.t_key(@gen.I18nKey::TopicsPostCodeCopy)),
    @view.attr("data-copied-code", frame.t_key(@gen.I18nKey::TopicsPostCodeCopied)),
  ]))
  content.push(floating_controls(frame))
  content.push(
    @view.footer([
      @view.text(frame.site_name + " · " + frame.t_key(@gen.I18nKey::LayoutFooterBuiltWith)),
    ], attrs=[@view.attr_class("footer")]),
  )
  @view.document(title=title, head~, body=content, lang=if frame.locale() == "zh" { "zh-CN" } else { "en" })
}

///|
/// Two column layout: content plus a sidebar.
pub fn page_with_sidebar(
  frame : Frame,
  title : String,
  content : Array[@view.VNode],
  sidebar : Array[@view.VNode],
) -> @view.VNode {
  let body : Array[@view.VNode] = [
    @view.VNode::element("aside", [@view.div(sidebar, attrs=[@view.attr_class("d-sidebar-inner")])], attrs=[
      @view.attr_class("d-sidebar"),
    ]),
    @view.div(content, attrs=[@view.attr_class("content")]),
  ]
  page(frame, title, [@view.div(body, attrs=[@view.attr_class("d-layout")])])
}

//! Topic list rows.

///|
pub(all) struct TopicCard {
  topic : TopicView
  author : AuthorView
  category : CategoryView
  tags : Array[String]
  unread : Int64
  bookmarked : Bool
  bookmark_name : String
  bookmark_reminder_at : Int64
}

///|
fn unread_badge(frame : Frame, card : TopicCard) -> Array[@view.VNode] {
  if card.unread <= 0L || frame.viewer is None {
    return []
  }
  [
    ui_badge(card.unread.to_string(), attrs=[
      @view.attr_class("unread-badge"),
      @view.attr("title", frame.t_key(@gen.I18nKey::LayoutTopicUnreadReplies)),
    ]),
  ]
}

///|
fn flag_icon(icon_name : String, label : String) -> @view.VNode {
  @view.span([@view.icon(name=icon_name, size=12L)], attrs=[
    @view.attr_class("topic-flag"),
    @view.attr("title", label),
    @view.attr("aria-label", label),
  ])
}

///|
fn topic_flags(frame : Frame, card : TopicCard) -> Array[@view.VNode] {
  let nodes : Array[@view.VNode] = []
  if card.topic.pinned_globally {
    nodes.push(
      ui_badge(frame.t_key(@gen.I18nKey::LayoutTopicPinnedGlobally), attrs=[
        @view.attr_class("topic-flag topic-pin-global"),
      ]),
    )
  } else if card.topic.pinned {
    nodes.push(
      ui_badge(frame.t_key(@gen.I18nKey::LayoutTopicPinnedCategory), attrs=[
        @view.attr_class("topic-flag topic-pin-category"),
      ]),
    )
  }
  if card.topic.closed {
    nodes.push(flag_icon("lock", frame.t_key(@gen.I18nKey::LayoutTopicClosed)))
  }
  if card.topic.archived {
    nodes.push(flag_icon("archive", frame.t_key(@gen.I18nKey::LayoutTopicArchived)))
  }
  if card.topic.accepted_post_id > 0L {
    nodes.push(
      ui_badge(frame.t_key(@gen.I18nKey::LayoutTopicSolved), attrs=[
        @view.attr_class("topic-solved-badge"),
      ]),
    )
  }
  if card.bookmarked {
    nodes.push(flag_icon("bookmark", frame.t_key(@gen.I18nKey::LayoutTopicBookmarked)))
  }
  if card.bookmarked && card.bookmark_reminder_at > 0L {
    nodes.push(
      ui_badge(frame.t_key(@gen.I18nKey::LayoutTopicBookmarkReminderDue), attrs=[
        @view.attr_class("topic-reminder-badge"),
      ]),
    )
  }
  nodes
}

///|
pub fn topic_row(frame : Frame, card : TopicCard) -> @view.VNode {
  let topic = card.topic
  let title_children : Array[@view.VNode] = [@view.text(topic.title)]
  for node in unread_badge(frame, card) {
    title_children.push(node)
  }
  let meta : Array[@view.VNode] = [category_pill(card.category)]
  for tag in card.tags {
    meta.push(tag_pill(tag))
  }
  for node in topic_flags(frame, card) {
    meta.push(node)
  }
  let main_children : Array[@view.VNode] = [
    @view.div([
      @view.a(safe_url(topic_path_view(topic)), title_children, attrs=[
        @view.attr_class("topic-title-link"),
      ]),
    ], attrs=[@view.attr_class("topic-title-row")]),
    @view.div(meta, attrs=[@view.attr_class("topic-meta-row")]),
  ]
  if card.bookmarked && !card.bookmark_name.is_empty() {
    main_children.push(
      @view.div([@view.text(card.bookmark_name)], attrs=[
        @view.attr_class("topic-bookmark-note"),
      ]),
    )
  }
  @view.article([
    @view.div(main_children, attrs=[@view.attr_class("topic-main")]),
    @view.div([
      @view.a(safe_url(topic_path_view(topic)), [
        @view.text(topic.reply_count.to_string()),
      ], attrs=[@view.attr_class("topic-replies-link")]),
      @view.span([@view.text(frame.t_key(@gen.I18nKey::LayoutTopicReplies))], attrs=[
        @view.attr_class("topic-stat-label"),
      ]),
    ], attrs=[@view.attr_class("topic-stats")]),
    @view.div([
      @view.a(safe_url(topic_path_view(topic)), [
        @view.text(time_ago(frame.now(), topic.last_posted_at, i18n=Some(frame.i18n))),
      ], attrs=[@view.attr_class("topic-age-link")]),
      @view.span([@view.text(topic.views.to_string() + " " + frame.t_key(@gen.I18nKey::LayoutTopicViewsSuffix))], attrs=[
        @view.attr_class("topic-stat-label"),
      ]),
    ], attrs=[@view.attr_class("topic-age")]),
    @view.div([
      @view.a(safe_url(author_path(card.author)), [avatar(card.author, size="sm")], attrs=[
        @view.attr_class("poster"),
      ]),
    ], attrs=[@view.attr_class("topic-posters")]),
  ], attrs=[@view.attr_class("topic-row")])
}

///|
pub fn topic_list(
  frame : Frame,
  cards : Array[TopicCard],
  empty_message : String,
) -> Array[@view.VNode] {
  let nodes : Array[@view.VNode] = []
  if cards.is_empty() {
    nodes.push(@view.p([@view.text(empty_message)], attrs=[
      @view.attr_class("empty-state"),
    ]))
  }
  for card in cards {
    nodes.push(topic_row(frame, card))
  }
  nodes
}

///|
fn query_path(base_path : String, extra : String, page : Int32) -> String {
  if page <= 1 {
    if extra.is_empty() {
      base_path
    } else {
      base_path + "?" + extra
    }
  } else if extra.is_empty() {
    base_path + "?page=" + page.to_string()
  } else {
    base_path + "?" + extra + "&page=" + page.to_string()
  }
}

///|
pub fn pagination(
  frame : Frame,
  base_path : String,
  page : Int32,
  has_more : Bool,
  extra~ : String = "",
) -> @view.VNode {
  let nodes : Array[@view.VNode] = []
  if page > 1 {
    let previous = query_path(base_path, extra, page - 1)
    nodes.push(ui_link_button(
      frame.t_key(@gen.I18nKey::LayoutPaginationPrevious),
      previous,
      variant="secondary",
      attrs=[@view.attr_class("button")],
    ))
  }
  nodes.push(ui_badge(
    frame.t_key(@gen.I18nKey::LayoutPaginationPagePrefix) + page.to_string() + frame.t_key(@gen.I18nKey::LayoutPaginationPageSuffix),
    attrs=[@view.attr_class("page-indicator")],
  ))
  if has_more {
    let next = query_path(base_path, extra, page + 1)
    nodes.push(ui_link_button(
      frame.t_key(@gen.I18nKey::LayoutPaginationNext),
      next,
      variant="secondary",
      attrs=[@view.attr_class("button")],
    ))
  }
  @view.nav(nodes, attrs=[@view.attr_class("pagination")])
}

//! Sidebar.

///|
pub fn category_sidebar(frame : Frame, categories : Array[CategoryView]) -> Array[@view.VNode] {
  let nodes : Array[@view.VNode] = [
    @view.h3([@view.text(frame.t_key(@gen.I18nKey::LayoutSidebarCategories))]),
  ]
  let link = fn(category : CategoryView, child : Bool) -> @view.VNode {
    @view.a(safe_url(category_path(category)), [
      @view.span([@view.text(if child { "↳ " } else { "" })], attrs=[
        @view.attr_class("category-indent"),
      ]),
      category_pill(category),
      @view.span([@view.text(category.topic_count.to_string())], attrs=[
        @view.attr_class("sidebar-count"),
      ]),
    ], attrs=[@view.attr_class(if child { "sidebar-link child-link" } else { "sidebar-link" })])
  }
  for category in categories {
    if category.parent_id != 0L {
      continue
    }
    nodes.push(link(category, false))
    for child in categories {
      if child.parent_id == category.id {
        nodes.push(link(child, true))
      }
    }
  }
  if frame.staff() {
    nodes.push(
      @view.a(safe_url("/admin/categories"), [@view.text(frame.t_key(@gen.I18nKey::LayoutSidebarManageCategories))], attrs=[
        @view.attr_class("sidebar-link muted"),
      ]),
    )
  }
  nodes
}

///|
pub fn about_sidebar(frame : Frame) -> @view.VNode {
  @view.div([
    @view.h3([@view.text(frame.t_key(@gen.I18nKey::LayoutAboutTitle))]),
    @view.p([
      @view.text(
        frame.t_key(@gen.I18nKey::LayoutAboutDescription),
      ),
    ]),
    @view.p([
      @view.a(safe_url("/latest"), [@view.text(frame.t_key(@gen.I18nKey::LayoutAboutBrowseLatest))]),
    ]),
  ], attrs=[@view.attr_class("about-card")])
}

///|
/// Form field errors in the `Map` shape the view helpers expect.
pub fn errors_map(entries : Array[(String, String)]) -> Map[String, Array[String]] {
  let result : Map[String, Array[String]] = Map([])
  for entry in entries {
    let (field, message) = entry
    match result.get(field) {
      Some(messages) => messages.push(message)
      None => result[field] = [message]
    }
  }
  result
}

//! Notification inbox.

///|
pub(all) struct NotificationEntry {
  notification : NotificationView
  actor_name : String
  topic_title : String
  href : String
  summary : String
}

///|
pub fn notifications_page(
  frame : Frame,
  entries : Array[NotificationEntry],
) -> @view.VNode {
  let content : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(frame.t_key(@gen.I18nKey::LayoutNotificationsTitle))]),
      @view.form_with_csrf(safe_url("/notifications/read_all"), frame.csrf_token, [
        ui_button(
          frame.t_key(@gen.I18nKey::LayoutNotificationsMarkAllRead),
          attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("button"),
          ],
        ),
      ], attrs=[@view.attr_class("inline-form")]),
    ], attrs=[@view.attr_class("page-header")]),
  ]
  if entries.is_empty() {
    content.push(@view.p([@view.text(frame.t_key(@gen.I18nKey::LayoutNotificationsEmpty))], attrs=[
      @view.attr_class("empty-state"),
    ]))
  }
  for entry in entries {
    let notification = entry.notification
    let row : Array[@view.VNode] = [
      @view.div([
        @view.strong([@view.text(entry.actor_name)]),
        @view.span([@view.text(" " + entry.summary)]),
        ui_badge(
          " · " + time_ago(frame.now(), notification.created_at, i18n=Some(frame.i18n)),
          attrs=[@view.attr_class("topic-age")],
        ),
      ], attrs=[@view.attr_class("notification-text")]),
      @view.div([
        @view.a(safe_url(entry.href), [@view.text(entry.topic_title)]),
      ], attrs=[@view.attr_class("notification-topic")]),
    ]
    let actions : Array[@view.VNode] = []
    if !notification.read {
      actions.push(
        @view.form_with_csrf(
          safe_url("/notifications/" + notification.id.to_string() + "/read"),
          frame.csrf_token,
          [
            ui_button(
              frame.t_key(@gen.I18nKey::LayoutNotificationsMarkRead),
              attrs=[
                @view.attr("type", "submit"),
                @view.attr_class("link-button"),
              ],
            ),
          ],
          attrs=[@view.attr_class("inline-form")],
        ),
      )
    }
    if !actions.is_empty() {
      row.push(@view.div(actions, attrs=[@view.attr_class("notification-actions")]))
    }
    content.push(
      @view.div(row, attrs=[
        @view.attr_class(if notification.read { "notification" } else { "notification notification-unread" }),
      ]),
    )
  }
  page(frame, frame.t_key(@gen.I18nKey::LayoutNotificationsTitle), content)
}

//! Search results and tags.

///|
fn render_highlight_segments(segments : Array[(String, Bool)]) -> Array[@view.VNode] {
  let nodes : Array[@view.VNode] = []
  for seg in segments {
    let (text, matched) = seg
    if !text.is_empty() {
      if matched {
        nodes.push(
          @view.VNode::element("mark", [@view.text(text)], attrs=[
            @view.attr_class("search-highlight"),
          ]),
        )
      } else {
        nodes.push(@view.text(text))
      }
    }
  }
  nodes
}

///|
fn search_extra_query(filters : SearchFilterValues) -> String {
  let parts : Array[String] = []
  if !filters.q.is_empty() {
    parts.push("q=" + @core.percent_encode(filters.q))
  }
  if !filters.category.is_empty() {
    parts.push("category=" + @core.percent_encode(filters.category))
  }
  if !filters.status.is_empty() {
    parts.push("status=" + @core.percent_encode(filters.status))
  }
  if !filters.author.is_empty() {
    parts.push("author=" + @core.percent_encode(filters.author))
  }
  if !filters.tag.is_empty() {
    parts.push("tag=" + @core.percent_encode(filters.tag))
  }
  if filters.in_title {
    parts.push("in_title=1")
  }
  if !filters.after.is_empty() {
    parts.push("after=" + @core.percent_encode(filters.after))
  }
  if !filters.before.is_empty() {
    parts.push("before=" + @core.percent_encode(filters.before))
  }
  if !filters.order.is_empty() && filters.order != "relevance" {
    parts.push("order=" + @core.percent_encode(filters.order))
  }
  parts.join("&")
}

///|
fn search_hit_row(frame : Frame, hit : SearchHitView) -> @view.VNode {
  let topic = hit.topic
  let meta : Array[@view.VNode] = [category_pill(hit.category)]
  for tag in hit.tags {
    meta.push(tag_pill(tag))
  }
  if topic.accepted_post_id > 0L {
    meta.push(ui_badge(frame.t_key(@gen.I18nKey::LayoutTopicSolved), attrs=[
      @view.attr_class("topic-solved-badge"),
    ]))
  }
  if topic.closed {
    meta.push(flag_icon("lock", frame.t_key(@gen.I18nKey::LayoutTopicClosed)))
  }
  if topic.archived {
    meta.push(flag_icon("archive", frame.t_key(@gen.I18nKey::LayoutTopicArchived)))
  }
  meta.push(
    ui_badge(frame.t_key(@gen.I18nKey::LayoutSearchPostNumberPrefix) + hit.post_number.to_string(), attrs=[
      @view.attr_class("search-post-badge"),
    ]),
  )
  let main_children : Array[@view.VNode] = [
    @view.div([
      @view.a(safe_url(hit.post_href), render_highlight_segments(hit.title_segments), attrs=[
        @view.attr_class("topic-title-link"),
      ]),
    ], attrs=[@view.attr_class("topic-title-row")]),
    @view.div(meta, attrs=[@view.attr_class("topic-meta-row")]),
    @view.p(render_highlight_segments(hit.snippet_segments), attrs=[
      @view.attr_class("search-snippet"),
    ]),
    @view.div([
      @view.a(safe_url(author_path(hit.author)), [@view.text("@" + hit.author.username)]),
      @view.span([@view.text(" · " + time_ago(frame.now(), hit.created_at, i18n=Some(frame.i18n)))]),
    ], attrs=[@view.attr_class("search-result-submeta")]),
  ]
  @view.article([
    @view.div(main_children, attrs=[@view.attr_class("topic-main")]),
    @view.div([
      @view.span([@view.text(hit.like_count.to_string())], attrs=[@view.attr_class("topic-replies-link")]),
      @view.span([@view.text(frame.t_key(@gen.I18nKey::UsersDirectoryStatLikes))], attrs=[
        @view.attr_class("topic-stat-label"),
      ]),
    ], attrs=[@view.attr_class("topic-stats")]),
    @view.div([
      @view.span([@view.text(hit.views.to_string() + " " + frame.t_key(@gen.I18nKey::LayoutTopicViewsSuffix))], attrs=[
        @view.attr_class("topic-stat-label"),
      ]),
    ], attrs=[@view.attr_class("topic-age")]),
    @view.div([
      @view.a(safe_url(author_path(hit.author)), [avatar(hit.author, size="sm")], attrs=[
        @view.attr_class("poster"),
      ]),
    ], attrs=[@view.attr_class("topic-posters")]),
  ], attrs=[@view.attr_class("topic-row search-result-row")])
}

///|
pub fn search_page(
  frame : Frame,
  filters : SearchFilterValues,
  hits : Array[SearchHitView],
  categories : Array[CategoryView],
  total_count : Int64,
  page : Int32,
  has_more : Bool,
  has_query : Bool,
) -> @view.VNode {
  let cat_options : Array[(String, String)] = [
    ("", frame.t_key(@gen.I18nKey::LayoutSearchFilterCategoryAll)),
  ]
  for cat in categories {
    cat_options.push((cat.slug, cat.name))
  }
  let status_options : Array[(String, String)] = [
    ("", frame.t_key(@gen.I18nKey::LayoutSearchStatusAll)),
    ("open", frame.t_key(@gen.I18nKey::LayoutSearchStatusOpen)),
    ("closed", frame.t_key(@gen.I18nKey::LayoutSearchStatusClosed)),
    ("archived", frame.t_key(@gen.I18nKey::LayoutSearchStatusArchived)),
    ("solved", frame.t_key(@gen.I18nKey::LayoutSearchStatusSolved)),
    ("unsolved", frame.t_key(@gen.I18nKey::LayoutSearchStatusUnsolved)),
  ]
  let sort_options : Array[(String, String)] = [
    ("relevance", frame.t_key(@gen.I18nKey::LayoutSearchSortRelevance)),
    ("latest", frame.t_key(@gen.I18nKey::LayoutSearchSortLatest)),
    ("likes", frame.t_key(@gen.I18nKey::LayoutSearchSortLikes)),
    ("views", frame.t_key(@gen.I18nKey::LayoutSearchSortViews)),
  ]
  let title_check_attrs : Array[@view.Attr] = [
    @view.attr("type", "checkbox"),
    @view.attr("name", "in_title"),
    @view.attr("value", "1"),
  ]
  if filters.in_title {
    title_check_attrs.push(@view.attr("checked", "checked"))
  }
  let content : Array[@view.VNode] = [
    @view.h1([@view.text(frame.t_key(@gen.I18nKey::LayoutSearchTitle))]),
    @view.form(safe_url("/search"), [
      @view.div([
        ui_input(
          name="q",
          value=filters.q,
          input_type="search",
          placeholder=frame.t_key(@gen.I18nKey::LayoutSearchPlaceholderSyntax),
          attrs=[@view.attr_class("search-input wide")],
        ),
        ui_button(
          frame.t_key(@gen.I18nKey::LayoutSearchButton),
          attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("button button-primary"),
          ],
        ),
        ui_link_button(
          frame.t_key(@gen.I18nKey::LayoutSearchFilterClear),
          "/search",
          variant="secondary",
          attrs=[@view.attr_class("button")],
        ),
      ], attrs=[@view.attr_class("search-page-form")]),
      @view.div([
        select_field(
          "category",
          cat_options,
          label=Some(frame.t_key(@gen.I18nKey::LayoutSearchFilterCategory)),
          selected=Some(filters.category),
        ),
        select_field(
          "status",
          status_options,
          label=Some(frame.t_key(@gen.I18nKey::LayoutSearchFilterStatus)),
          selected=Some(filters.status),
        ),
        select_field(
          "order",
          sort_options,
          label=Some(frame.t_key(@gen.I18nKey::LayoutSearchFilterSort)),
          selected=Some(if filters.order.is_empty() { "relevance" } else { filters.order }),
        ),
        ui_field(
          frame.t_key(@gen.I18nKey::LayoutSearchFilterAuthor),
          [
            ui_input(
              name="author",
              value=filters.author,
              placeholder=frame.t_key(@gen.I18nKey::LayoutSearchFilterAuthorPlaceholder),
            ),
          ],
          name="author",
        ),
        ui_field(
          frame.t_key(@gen.I18nKey::LayoutSearchFilterTag),
          [
            ui_input(
              name="tag",
              value=filters.tag,
              placeholder=frame.t_key(@gen.I18nKey::LayoutSearchFilterTagPlaceholder),
            ),
          ],
          name="tag",
        ),
        ui_field(
          frame.t_key(@gen.I18nKey::LayoutSearchFilterAfter),
          [ui_input(name="after", value=filters.after, input_type="date")],
          name="after",
        ),
        ui_field(
          frame.t_key(@gen.I18nKey::LayoutSearchFilterBefore),
          [ui_input(name="before", value=filters.before, input_type="date")],
          name="before",
        ),
        @view.label([
          @view.input(attrs=title_check_attrs),
          @view.text(" " + frame.t_key(@gen.I18nKey::LayoutSearchFilterInTitle)),
        ], attrs=[@view.attr_class("search-in-title-check")]),
      ], attrs=[@view.attr_class("search-filters-grid")]),
    ], http_method="get", attrs=[@view.attr_class("search-advanced-form")]),
    @view.VNode::element("details", [
      @view.VNode::element("summary", [
        @view.text(frame.t_key(@gen.I18nKey::LayoutSearchSyntaxTitle)),
      ]),
      @view.p([@view.text(frame.t_key(@gen.I18nKey::LayoutSearchSyntaxBody))], attrs=[
        @view.attr_class("meta"),
      ]),
    ], attrs=[@view.attr_class("search-syntax-help")]),
  ]
  if !has_query {
    content.push(@view.p([@view.text(frame.t_key(@gen.I18nKey::LayoutSearchHint))], attrs=[
      @view.attr_class("meta"),
    ]))
  } else {
    let summary_label = if filters.q.is_empty() {
      total_count.to_string() + " " + frame.t_key(@gen.I18nKey::LayoutSearchResultsFor) + frame.t_key(@gen.I18nKey::LayoutSearchTitle)
    } else if hits.is_empty() {
      frame.t_key(@gen.I18nKey::LayoutSearchNoResultsFor) + "\"" + filters.q + "\"" + frame.t_key(@gen.I18nKey::LayoutSearchNoResultsForEnd)
    } else {
      total_count.to_string() + " " + frame.t_key(@gen.I18nKey::LayoutSearchResultsFor) + "\"" + filters.q + "\""
    }
    content.push(@view.p([@view.text(summary_label)], attrs=[@view.attr_class("meta")]))
    if hits.is_empty() {
      content.push(@view.p([@view.text(frame.t_key(@gen.I18nKey::LayoutSearchNoResults))], attrs=[
        @view.attr_class("empty-state"),
      ]))
    } else {
      let rows : Array[@view.VNode] = []
      for hit in hits {
        rows.push(search_hit_row(frame, hit))
      }
      content.push(@view.div(rows, attrs=[@view.attr_class("search-results-list")]))
      if page > 1 || has_more {
        content.push(
          pagination(frame, "/search", page, has_more, extra=search_extra_query(filters)),
        )
      }
    }
  }
  page_with_sidebar(frame, frame.t_key(@gen.I18nKey::LayoutSearchTitle), content, category_sidebar(frame, categories))
}

///|
pub fn tags_page(
  frame : Frame,
  tags : Array[TagView],
  categories : Array[CategoryView],
) -> @view.VNode {
  let pills : Array[@view.VNode] = []
  for tag in tags {
    pills.push(
      @view.a(safe_url("/tag/" + tag.name), [
        @view.span([@view.text(tag.name)]),
        ui_badge(tag.topic_count.to_string(), attrs=[
          @view.attr_class("tag-count"),
        ]),
      ], attrs=[@view.attr_class("tag-card")]),
    )
  }
  let content : Array[@view.VNode] = [
    @view.h1([@view.text(frame.t_key(@gen.I18nKey::LayoutTagsTitle))]),
    @view.p([@view.text(frame.t_key(@gen.I18nKey::LayoutTagsDescription))], attrs=[
      @view.attr_class("page-description"),
    ]),
    @view.div(pills, attrs=[@view.attr_class("tag-grid")]),
  ]
  page_with_sidebar(frame, frame.t_key(@gen.I18nKey::NavTags), content, category_sidebar(frame, categories))
}
