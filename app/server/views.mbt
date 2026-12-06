//! Shared page shell and the small components list pages reuse.

///|
/// Per request view context: signed in user, CSRF token, flash messages,
/// relative time anchor and the sidebar data each page needs.
pub struct Frame {
  site_name : String
  csrf_token : String
  viewer : @model.User?
  notice : String?
  alert : String?
  stylesheet : String?
  now : Int64
  unread_notifications : Int64
  path : String
  script : @view.VNode?
}

///|
pub fn Frame::new(
  state : AppState,
  ctx : @controller.Context[AppState],
  viewer : @model.User?,
  unread_notifications~ : Int64 = 0L,
) -> Frame {
  let token = state.csrf().token(ctx.request()) catch { _ => "" }
  {
    site_name: state.site_name(),
    csrf_token: token,
    viewer,
    notice: ctx.flash().notice_message(),
    alert: ctx.flash().alert_message(),
    stylesheet: state.assets().url("app.css"),
    now: state.now_micros(),
    unread_notifications,
    path: ctx.request().path(),
    script: @assets.script_tag(state.assets().manifest(), "app.js"),
  }
}

///|
pub async fn unread_notification_count(
  state : AppState,
  viewer : @model.User?,
) -> Int64 {
  match viewer {
    Some(user) => {
      let rows = state.repo().raw_query(
        @model.count_row_model(),
        "SELECT COUNT(*) FROM notifications WHERE user_id = ? AND read = 0",
        [@record.Int64(user.id)],
      ) catch {
        _ => []
      }
      match rows {
        [row, ..] => row.value
        [] => 0L
      }
    }
    None => 0L
  }
}

///|
/// Builds a frame, including the navbar badge count, for an action.
pub async fn frame_for(
  state : AppState,
  ctx : @controller.Context[AppState],
  viewer : @model.User?,
) -> Frame {
  let unread = unread_notification_count(state, viewer)
  Frame::new(state, ctx, viewer, unread_notifications=unread)
}

///|
///|
pub fn Frame::csrf_token(self : Frame) -> String {
  self.csrf_token
}

///|
pub fn Frame::viewer(self : Frame) -> @model.User? {
  self.viewer
}

///|
pub fn Frame::now(self : Frame) -> Int64 {
  self.now
}

///|
pub fn Frame::site_name(self : Frame) -> String {
  self.site_name
}

///|
pub fn Frame::staff(self : Frame) -> Bool {
  match self.viewer {
    Some(user) => user.admin || user.moderator
    None => false
  }
}

///|
pub fn Frame::admin(self : Frame) -> Bool {
  match self.viewer {
    Some(user) => user.admin
    None => false
  }
}

///|
/// Signed in user id, or `None` for anonymous visitors.
pub fn Frame::viewer_id(self : Frame) -> Int64? {
  match self.viewer {
    Some(user) => Some(user.id)
    None => None
  }
}

///|
pub fn Frame::can_write(self : Frame) -> Bool {
  match self.viewer {
    Some(_) => true
    None => false
  }
}

///|
pub fn avatar(user : @model.User, size~ : String = "md") -> @view.VNode {
  @view.div([@view.text(avatar_letter(user))], attrs=[
    @view.attr_class("avatar avatar-" + size),
  ])
}

///|
pub fn category_pill(category : @model.Category) -> @view.VNode {
  let style = "background-color: #" + category.color + ";"
  @view.span([@view.text(category.name)], attrs=[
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
  ignore(frame)
  @view.div([
    @view.form(safe_url("/search"), [
      @view.input(attrs=[
        @view.attr("type", "search"),
        @view.attr("name", "q"),
        @view.attr("placeholder", "Search"),
        @view.attr_class("search-input"),
        @view.attr("data-autocomplete", "/search/autocomplete"),
        @view.attr("autocomplete", "off"),
      ]),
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
          @view.span([@view.text(frame.unread_notifications.to_string())], attrs=[
            @view.attr_class("count-badge"),
          ]),
        )
      }
      [
        @view.a(safe_url("/t/new"), [@view.text("New topic")], attrs=[
          @view.attr_class("button button-primary"),
        ]),
        @view.div([
          @view.button([
            @view.span([@view.text("Alerts")]),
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
            @view.attr("aria-label", "Notifications"),
          ]),
          @view.div([], attrs=[
            @view.attr_id("notification-dropdown"),
            @view.attr_class("dropdown-panel hidden"),
          ]),
        ], attrs=[@view.attr_class("notification-wrap")]),
        @view.a(safe_url("/my/messages"), [@view.text("Messages")], attrs=[
          @view.attr_class("nav-link"),
        ]),
        @view.a(safe_url("/drafts"), [@view.text("Drafts")], attrs=[
          @view.attr_class("nav-link"),
        ]),
        @view.a(safe_url("/preferences"), [@view.text("Preferences")], attrs=[
          @view.attr_class("nav-link"),
        ]),
        @view.button([@view.text("Dark")], attrs=[
          @view.attr_id("theme-toggle"),
          @view.attr_class("nav-link theme-toggle"),
          @view.attr("type", "button"),
          @view.attr("aria-label", "Toggle dark mode"),
        ]),
        @view.a(safe_url(user_path(user)), [
          avatar(user, size="sm"),
          @view.span([@view.text(user.username)]),
        ], attrs=[@view.attr_class("nav-user")]),
        if frame.staff() {
          @view.a(safe_url("/admin"), [@view.text("Admin")], attrs=[
            @view.attr_class("nav-link"),
          ])
        } else {
          @view.VNode::Empty
        },
        @view.form_with_csrf(safe_url("/logout"), frame.csrf_token, [
          @view.button([@view.text("Log out")], attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("link-button"),
          ]),
        ], http_method="delete", attrs=[@view.attr_class("inline-form")]),
      ]
    }
    None => [
      @view.a(safe_url("/login"), [@view.text("Log in")], attrs=[
        @view.attr_class("nav-link"),
      ]),
      @view.a(safe_url("/signup"), [@view.text("Sign up")], attrs=[
        @view.attr_class("button button-primary"),
      ]),
    ]
  }
}

///|
fn flash_nodes(frame : Frame) -> Array[@view.VNode] {
  let nodes : Array[@view.VNode] = []
  match frame.notice {
    Some(message) =>
      nodes.push(@view.div([@view.text(message)], attrs=[
        @view.attr_class("flash flash-notice"),
      ]))
    None => ()
  }
  match frame.alert {
    Some(message) =>
      nodes.push(@view.div([@view.text(message)], attrs=[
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
  match frame.script {
    Some(node) => head.push(node)
    None => ()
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
  let navbar_children : Array[@view.VNode] = [
    @view.a(safe_url("/"), [@view.text(frame.site_name)], attrs=[
      @view.attr_class("brand"),
    ]),
    nav_link(frame, "/latest", "Latest", "latest"),
    nav_link(frame, "/top", "Top", "top"),
    nav_link(frame, "/tags", "Tags", "tags"),
    nav_link(frame, "/u", "Members", "members"),
    nav_link(frame, "/g", "Groups", "groups"),
    nav_link(frame, "/badges", "Badges", "badges"),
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
  content.push(@view.main_tag(body, attrs=[@view.attr_class("page")]))
  content.push(
    @view.footer([
      @view.text(frame.site_name + " · built with MoonLite for MoonBit"),
    ], attrs=[@view.attr_class("footer")]),
  )
  @view.document(title=title, head~, body=content, lang="en")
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
    @view.div(content, attrs=[@view.attr_class("content")]),
    @view.div([@view.div(sidebar, attrs=[@view.attr_class("sidebar-card")])], attrs=[
      @view.attr_class("sidebar"),
    ]),
  ]
  page(frame, title, [@view.div(body, attrs=[@view.attr_class("layout")])])
}

//! Topic list rows.

///|
pub(all) struct TopicCard {
  topic : @model.Topic
  author : @model.User
  category : @model.Category
  tags : Array[String]
  unread : Int64
  bookmarked : Bool
}

///|
fn unread_badge(frame : Frame, card : TopicCard) -> Array[@view.VNode] {
  if card.unread <= 0L || frame.viewer is None {
    return []
  }
  [
    @view.span([@view.text(card.unread.to_string())], attrs=[
      @view.attr_class("unread-badge"),
      @view.attr("title", "unread replies"),
    ]),
  ]
}

///|
fn topic_flags(frame : Frame, card : TopicCard) -> Array[@view.VNode] {
  let nodes : Array[@view.VNode] = []
  if card.topic.pinned {
    nodes.push(@view.span([@view.text("pinned")], attrs=[
      @view.attr_class("topic-flag"),
    ]))
  }
  if card.topic.closed {
    nodes.push(@view.span([@view.text("closed")], attrs=[
      @view.attr_class("topic-flag"),
    ]))
  }
  if card.topic.archived {
    nodes.push(@view.span([@view.text("archived")], attrs=[
      @view.attr_class("topic-flag"),
    ]))
  }
  if card.bookmarked {
    nodes.push(@view.span([@view.text("bookmarked")], attrs=[
      @view.attr_class("topic-flag"),
    ]))
  }
  ignore(frame)
  nodes
}

///|
pub fn topic_row(frame : Frame, card : TopicCard) -> @view.VNode {
  let topic = card.topic
  let meta : Array[@view.VNode] = [
    @view.span([@view.text(card.author.username)], attrs=[
      @view.attr_class("topic-author"),
      @view.attr("data-user-card", card.author.username),
    ]),
    @view.span([@view.text("· " + time_ago(frame.now(), topic.last_posted_at))], attrs=[
      @view.attr_class("topic-age"),
    ]),
    @view.span([@view.text("· " + pluralize(topic.reply_count, "reply", "replies"))], attrs=[
      @view.attr_class("topic-replies"),
    ]),
    @view.span([@view.text("· " + topic.views.to_string() + " views")], attrs=[
      @view.attr_class("topic-views"),
    ]),
  ]
  let title_children : Array[@view.VNode] = [@view.text(topic.title)]
  for node in unread_badge(frame, card) {
    title_children.push(node)
  }
  let tag_nodes : Array[@view.VNode] = []
  for tag in card.tags {
    tag_nodes.push(tag_pill(tag))
  }
  @view.article([
    @view.div([
      avatar(card.author),
      @view.div([
        @view.div([
          @view.h3([
            @view.a(safe_url(topic_path(topic)), title_children),
          ]),
        ], attrs=[@view.attr_class("topic-title-row")]),
        @view.div(meta, attrs=[@view.attr_class("topic-meta")]),
        @view.div(tag_nodes, attrs=[@view.attr_class("topic-tags")]),
      ], attrs=[@view.attr_class("topic-main")]),
      @view.div([
        category_pill(card.category),
        @view.div(topic_flags(frame, card), attrs=[
          @view.attr_class("topic-flags"),
        ]),
      ], attrs=[@view.attr_class("topic-side")]),
    ], attrs=[@view.attr_class("topic-row-inner")]),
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
    nodes.push(@view.a(safe_url(previous), [@view.text("Previous")], attrs=[
      @view.attr_class("button"),
    ]))
  }
  nodes.push(@view.span([@view.text("Page " + page.to_string())], attrs=[
    @view.attr_class("page-indicator"),
  ]))
  if has_more {
    let next = query_path(base_path, extra, page + 1)
    nodes.push(@view.a(safe_url(next), [@view.text("Next")], attrs=[
      @view.attr_class("button"),
    ]))
  }
  ignore(frame)
  @view.nav(nodes, attrs=[@view.attr_class("pagination")])
}

//! Sidebar.

///|
pub fn category_sidebar(frame : Frame, categories : Array[@model.Category]) -> Array[@view.VNode] {
  let nodes : Array[@view.VNode] = [
    @view.h3([@view.text("Categories")]),
  ]
  for category in categories {
    nodes.push(
      @view.a(safe_url(category_path(category)), [
        category_pill(category),
        @view.span([@view.text(category.topic_count.to_string())], attrs=[
          @view.attr_class("sidebar-count"),
        ]),
      ], attrs=[@view.attr_class("sidebar-link")]),
    )
  }
  if frame.staff() {
    nodes.push(
      @view.a(safe_url("/admin/categories"), [@view.text("Manage categories")], attrs=[
        @view.attr_class("sidebar-link muted"),
      ]),
    )
  }
  nodes
}

///|
pub fn about_sidebar(_frame : Frame) -> @view.VNode {
  @view.div([
    @view.h3([@view.text("About")]),
    @view.p([
      @view.text(
        "A community forum in the spirit of Discourse: categories, topics, replies, likes, notifications and moderation.",
      ),
    ]),
    @view.p([
      @view.a(safe_url("/latest"), [@view.text("Browse the latest topics")]),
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
  notification : @model.Notification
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
      @view.h1([@view.text("Notifications")]),
      @view.form_with_csrf(safe_url("/notifications/read_all"), frame.csrf_token, [
        @view.button([@view.text("Mark all read")], attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button"),
        ]),
      ], attrs=[@view.attr_class("inline-form")]),
    ], attrs=[@view.attr_class("page-header")]),
  ]
  if entries.is_empty() {
    content.push(@view.p([@view.text("No notifications yet.")], attrs=[
      @view.attr_class("empty-state"),
    ]))
  }
  for entry in entries {
    let notification = entry.notification
    let row : Array[@view.VNode] = [
      @view.div([
        @view.strong([@view.text(entry.actor_name)]),
        @view.span([@view.text(" " + entry.summary)]),
        @view.span([@view.text(" · " + time_ago(frame.now(), notification.created_at))], attrs=[
          @view.attr_class("topic-age"),
        ]),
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
            @view.button([@view.text("Mark read")], attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("link-button"),
            ]),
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
  page(frame, "Notifications", content)
}

//! Search results and tags.

///|
pub fn search_page(
  frame : Frame,
  query : String,
  cards : Array[TopicCard],
  categories : Array[@model.Category],
) -> @view.VNode {
  let content : Array[@view.VNode] = [
    @view.h1([@view.text("Search")]),
    @view.form(safe_url("/search"), [
      @view.input(attrs=[
        @view.attr("type", "search"),
        @view.attr("name", "q"),
        @view.attr("value", query),
        @view.attr_class("search-input wide"),
      ]),
      @view.button([@view.text("Search")], attrs=[@view.attr("type", "submit")]),
    ], http_method="get", attrs=[@view.attr_class("search-page-form")]),
  ]
  if query.is_empty() {
    content.push(@view.p([@view.text("Type a word to search topics and posts.")], attrs=[
      @view.attr_class("meta"),
    ]))
  } else {
    content.push(
      @view.p([
        @view.text(
          if cards.is_empty() {
            "No results for \"" + query + "\"."
          } else {
            cards.length().to_string() + " results for \"" + query + "\""
          },
        ),
      ], attrs=[@view.attr_class("meta")]),
    )
    for node in topic_list(frame, cards, "No results.") {
      content.push(node)
    }
  }
  page_with_sidebar(frame, "Search", content, category_sidebar(frame, categories))
}

///|
pub fn tags_page(
  frame : Frame,
  tags : Array[@model.Tag],
  categories : Array[@model.Category],
) -> @view.VNode {
  let pills : Array[@view.VNode] = []
  for tag in tags {
    pills.push(
      @view.a(safe_url("/tag/" + tag.name), [
        @view.span([@view.text(tag.name)]),
        @view.span([@view.text(tag.topic_count.to_string())], attrs=[
          @view.attr_class("tag-count"),
        ]),
      ], attrs=[@view.attr_class("tag-card")]),
    )
  }
  let content : Array[@view.VNode] = [
    @view.h1([@view.text("Tags")]),
    @view.p([@view.text("Browse topics by tag.")], attrs=[
      @view.attr_class("page-description"),
    ]),
    @view.div(pills, attrs=[@view.attr_class("tag-grid")]),
  ]
  page_with_sidebar(frame, "Tags", content, category_sidebar(frame, categories))
}
