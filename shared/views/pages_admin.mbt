//! Staff dashboard, category management, review queue and user roles.

///|
pub fn admin_nav(frame : Frame, active : String) -> @view.VNode {
  let item = fn(name : String, path : String, label : String) {
    @view.a(safe_url(path), [@view.text(label)], attrs=[
      @view.attr_class(if active == name { "tab tab-active" } else { "tab" }),
    ])
  }
  ignore(frame)
  @view.nav([
    item("dashboard", "/admin", "Dashboard"),
    item("categories", "/admin/categories", "Categories"),
    item("review", "/admin/flags", "Review"),
    item("watched_words", "/admin/watched-words", "Watched words"),
    item("users", "/admin/users", "Users"),
    item("groups", "/admin/groups", "Groups"),
    item("badges", "/admin/badges", "Badges"),
    item("invites", "/admin/invites", "Invites"),
    item("api_keys", "/admin/api-keys", "API keys"),
    item("emails", "/admin/emails", "Emails"),
    item("logs", "/admin/logs", "Staff log"),
  ], attrs=[@view.attr_class("tabs")])
}

///|
pub fn admin_page(
  frame : Frame,
  active : String,
  title : String,
  content : Array[@view.VNode],
) -> @view.VNode {
  let body : Array[@view.VNode] = [
    @view.h1([@view.text(title)]),
    admin_nav(frame, active),
  ]
  for node in content {
    body.push(node)
  }
  page(frame, title, body)
}

///|
pub fn admin_dashboard_page(
  frame : Frame,
  users : Int64,
  topics : Int64,
  posts : Int64,
  pending_flags : Int64,
) -> @view.VNode {
  let cards : Array[@view.VNode] = []
  let card = fn(label : String, value : Int64, href : String) {
    @view.a(safe_url(href), [
      @view.div([@view.text(value.to_string())], attrs=[
        @view.attr_class("stat-value"),
      ]),
      @view.div([@view.text(label)], attrs=[@view.attr_class("stat-label")]),
    ], attrs=[@view.attr_class("stat admin-stat")])
  }
  cards.push(card("users", users, "/admin/users"))
  cards.push(card("topics", topics, "/latest"))
  cards.push(card("posts", posts, "/latest"))
  cards.push(card("pending flags", pending_flags, "/admin/flags"))
  admin_page(frame, "dashboard", "Admin", [
    @view.div(cards, attrs=[@view.attr_class("stats")]),
    @view.p([
      @view.text(
        "Moderation is deliberately small: review flagged posts, pin or close topics from the topic page, and manage categories here.",
      ),
    ], attrs=[@view.attr_class("meta")]),
  ])
}

///|
pub(all) struct CategoryValues {
  name : String
  slug : String
  color : String
  description : String
  position : String
  groups : String
  parent_id : String
}

///|
fn category_form(
  frame : Frame,
  action : String,
  values : CategoryValues,
  parents : Array[(String, String)],
  errors : Map[String, Array[String]],
  verb : String,
  submit : String,
) -> @view.VNode {
  ignore(frame)
  @view.form_with_csrf(safe_url(action), frame.csrf_token, [
    @view.text_field("name", label=Some("Name"), value=values.name, errors~),
    @view.text_field("slug", label=Some("Slug"), value=values.slug, errors~),
    @view.text_field("color", label=Some("Colour (hex, no #)"), value=values.color, errors~),
    @view.textarea_field(
      "description",
      label=Some("Description"),
      value=values.description,
      errors~,
    ),
    @view.text_field(
      "position",
      label=Some("Position"),
      value=values.position,
      errors~,
    ),
    @view.select_field(
      "parent_id",
      parents,
      label=Some("Parent category"),
      selected=Some(values.parent_id),
      errors~,
    ),
    @view.text_field(
      "groups",
      label=Some("Visible groups (slugs, comma separated)"),
      value=values.groups,
      errors~,
    ),
    @view.button([@view.text(submit)], attrs=[
      @view.attr("type", "submit"),
      @view.attr_class("button button-primary"),
    ]),
  ], http_method=verb, attrs=[@view.attr_class("stacked")])
}

///|
fn category_row(category : CategoryView, child : Bool) -> @view.VNode {
  let children : Array[@view.VNode] = []
  if child {
    children.push(@view.span([@view.text("↳ ")], attrs=[
      @view.attr_class("category-indent"),
    ]))
  }
  children.push(category_pill(category))
  children.push(
    @view.span([@view.text("/c/" + category.slug)], attrs=[
      @view.attr_class("meta"),
    ]),
  )
  children.push(
    @view.span([
      @view.text(
        category.topic_count.to_string() + " topics · " + category.description,
      ),
    ], attrs=[@view.attr_class("meta")]),
  )
  children.push(
    @view.a(safe_url("/admin/categories/" + category.id.to_string() + "/edit"), [
      @view.text("Edit"),
    ], attrs=[@view.attr_class("link-button")]),
  )
  @view.div(children, attrs=[
    @view.attr_class(if child { "admin-row child-row" } else { "admin-row" }),
  ])
}

///|
pub fn admin_categories_page(
  frame : Frame,
  categories : Array[CategoryView],
  values : CategoryValues,
  parents : Array[(String, String)],
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for category in categories {
    if category.parent_id != 0L {
      continue
    }
    rows.push(category_row(category, false))
    for child in categories {
      if child.parent_id == category.id {
        rows.push(category_row(child, true))
      }
    }
  }
  admin_page(frame, "categories", "Categories", [
    @view.div(rows, attrs=[@view.attr_class("admin-list")]),
    @view.h2([@view.text("New category")]),
    category_form(frame, "/admin/categories", values, parents, errors, "post", "Create category"),
  ])
}

///|
pub fn admin_category_edit_page(
  frame : Frame,
  category : CategoryView,
  values : CategoryValues,
  parents : Array[(String, String)],
  errors : Map[String, Array[String]],
) -> @view.VNode {
  admin_page(frame, "categories", "Edit " + category.name, [
    category_form(
      frame,
      "/admin/categories/" + category.id.to_string(),
      values,
      parents,
      errors,
      "patch",
      "Save category",
    ),
    @view.form_with_csrf(
      safe_url("/admin/categories/" + category.id.to_string()),
      frame.csrf_token,
      [
        @view.button([@view.text("Delete category")], attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("danger"),
        ]),
      ],
      http_method="delete",
      attrs=[@view.attr_class("inline-form")],
    ),
  ])
}

///|
pub fn admin_watched_words_page(
  frame : Frame,
  words : Array[WatchedWordView],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  if words.is_empty() {
    rows.push(@view.p([@view.text("No watched words yet.")], attrs=[
      @view.attr_class("empty-state"),
    ]))
  }
  for word in words {
    rows.push(
      @view.div([
        @view.strong([@view.text(word.word)]),
        @view.span([@view.text(" · " + word.action)], attrs=[@view.attr_class("meta")]),
        if word.replacement.is_empty() {
          @view.VNode::Empty
        } else {
          @view.span([@view.text(" → " + word.replacement)], attrs=[@view.attr_class("meta")])
        },
        @view.form_with_csrf(
          safe_url("/admin/watched-words/" + word.id.to_string() + "/delete"),
          frame.csrf_token,
          [
            @view.button([@view.text("Remove")], attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("link-button"),
            ]),
          ],
          attrs=[@view.attr_class("inline-form")],
        ),
      ], attrs=[@view.attr_class("admin-row")]),
    )
  }
  let form = @view.form_with_csrf(
    safe_url("/admin/watched-words"),
    frame.csrf_token,
    [
      @view.text_field("word", label=Some("Word or phrase")),
      @view.select_field(
        "action",
        [
          ("block", "Block"),
          ("censor", "Censor"),
          ("flag", "Flag for review"),
          ("replace", "Replace"),
        ],
        label=Some("Action"),
      ),
      @view.text_field("replacement", label=Some("Replacement")),
      @view.button([@view.text("Add word")], attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary"),
      ]),
    ],
    attrs=[@view.attr_class("stacked")],
  )
  admin_page(frame, "watched_words", "Watched words", [
    @view.div(rows, attrs=[@view.attr_class("admin-list")]),
    @view.h2([@view.text("Add a watched word")]),
    form,
  ])
}

///|
pub(all) struct ReviewEntry {
  reviewable : ReviewableView
  label : String
  href : String
  excerpt : String
  reporter : String
  claimant : String
}

///|
fn review_decision_form(
  frame : Frame,
  path : String,
  decision : String,
  label : String,
  primary : Bool,
) -> @view.VNode {
  @view.form_with_csrf(
    safe_url(path),
    frame.csrf_token,
    [
      @view.input(attrs=[
        @view.attr("type", "hidden"),
        @view.attr("name", "decision"),
        @view.attr("value", decision),
      ]),
      @view.button([@view.text(label)], attrs=[
        @view.attr("type", "submit"),
        @view.attr_class(if primary { "button" } else { "action-button" }),
      ]),
    ],
    attrs=[@view.attr_class("inline-form")],
  )
}

///|
pub fn admin_review_page(
  frame : Frame,
  entries : Array[ReviewEntry],
  handled : Array[ReviewEntry],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  if entries.is_empty() {
    rows.push(@view.p([@view.text("Nothing to review.")], attrs=[
      @view.attr_class("empty-state"),
    ]))
  }
  for entry in entries {
    let reviewable = entry.reviewable
    let path = "/admin/flags/" + reviewable.id.to_string()
    let agree_label = if reviewable.reason == "queued_post" {
      "Approve post"
    } else {
      match reviewable.target_type {
        "topic" => "Agree and close topic"
        "user" => "Agree and warn member"
        _ => "Agree and hide post"
      }
    }
    let disagree_label = if reviewable.reason == "queued_post" {
      "Reject post"
    } else {
      "Disagree"
    }
    let nodes : Array[@view.VNode] = [
      @view.div([
        @view.strong([@view.text(reviewable.target_type + ": " + entry.label)]),
        @view.span([@view.text(" · reported by " + entry.reporter + " as " + reviewable.reason)]),
        @view.span([@view.text(" · score " + reviewable.score.to_string())], attrs=[
          @view.attr_class("review-score"),
        ]),
        @view.span([@view.text(" · " + time_ago(frame.now(), reviewable.created_at))], attrs=[
          @view.attr_class("topic-age"),
        ]),
      ], attrs=[@view.attr_class("review-head")]),
      @view.div([
        @view.a(safe_url(entry.href), [@view.text(entry.label)]),
      ], attrs=[@view.attr_class("review-topic")]),
    ]
    if !entry.excerpt.is_empty() {
      nodes.push(
        @view.div([
          @view.raw(@view.SafeHtml::trusted(entry.excerpt)),
        ], attrs=[@view.attr_class("post-body review-body")]),
      )
    }
    let actions : Array[@view.VNode] = [
      review_decision_form(frame, path, "agree", agree_label, true),
      review_decision_form(frame, path, "disagree", disagree_label, false),
    ]
    if reviewable.claimed_by == 0L {
      actions.push(
        @view.form_with_csrf(
          safe_url(path + "/claim"),
          frame.csrf_token,
          [
            @view.button([@view.text("Claim")], attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("action-button"),
            ]),
          ],
          attrs=[@view.attr_class("inline-form")],
        ),
      )
    } else {
      actions.push(
        @view.span([@view.text("Claimed by " + entry.claimant)], attrs=[
          @view.attr_class("meta"),
        ]),
      )
    }
    nodes.push(@view.div(actions, attrs=[@view.attr_class("review-actions")]))
    rows.push(@view.div(nodes, attrs=[@view.attr_class("review-item")]))
  }
  let recent : Array[@view.VNode] = [
    @view.h2([@view.text("Recently handled")]),
  ]
  if handled.is_empty() {
    recent.push(@view.p([@view.text("No handled flags yet.")], attrs=[
      @view.attr_class("meta"),
    ]))
  }
  for entry in handled {
    recent.push(
      @view.div([
        @view.span([@view.text(entry.reviewable.status + " · " + entry.reviewable.target_type + " · ")]),
        @view.a(safe_url(entry.href), [@view.text(entry.label)]),
      ], attrs=[@view.attr_class("admin-row")]),
    )
  }
  admin_page(frame, "review", "Review queue", [
    @view.div(rows, attrs=[@view.attr_class("review-list")]),
    @view.div(recent, attrs=[@view.attr_class("admin-list")]),
  ])
}

///|
pub fn admin_users_page(
  frame : Frame,
  users : Array[AuthorView],
  pending : Array[Int64],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for user in users {
    let badges : Array[@view.VNode] = []
    if user.admin {
      badges.push(@view.span([@view.text("admin")], attrs=[@view.attr_class("topic-flag")]))
    }
    if user.moderator {
      badges.push(@view.span([@view.text("moderator")], attrs=[@view.attr_class("topic-flag")]))
    }
    let controls : Array[@view.VNode] = []
    if pending.contains(user.id) {
      badges.push(@view.span([@view.text("pending approval")], attrs=[
        @view.attr_class("topic-flag danger-flag"),
      ]))
      controls.push(
        @view.form_with_csrf(
          safe_url("/admin/users/" + user.id.to_string() + "/approve"),
          frame.csrf_token,
          [
            @view.button([@view.text("Approve")], attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("link-button"),
            ]),
          ],
          attrs=[@view.attr_class("inline-form")],
        ),
      )
    }
    let toggle = fn(action : String, label : String) {
      @view.form_with_csrf(
        safe_url("/admin/users/" + user.id.to_string() + "/role"),
        frame.csrf_token,
        [
          @view.input(attrs=[
            @view.attr("type", "hidden"),
            @view.attr("name", "role"),
            @view.attr("value", action),
          ]),
          @view.button([@view.text(label)], attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("link-button"),
          ]),
        ],
        attrs=[@view.attr_class("inline-form")],
      )
    }
    if user.admin {
      controls.push(toggle("demote_admin", "Remove admin"))
    } else {
      controls.push(toggle("promote_admin", "Make admin"))
    }
    if user.moderator {
      controls.push(toggle("demote_moderator", "Remove moderator"))
    } else {
      controls.push(toggle("promote_moderator", "Make moderator"))
    }
    let controls_node : Array[@view.VNode] = []
    for node in controls {
      controls_node.push(node)
    }
    let state_label = sanction_state(user, frame.now())
    if state_label != "active" {
      badges.push(
        @view.span([@view.text(state_label)], attrs=[
          @view.attr_class("topic-flag danger-flag"),
        ]),
      )
    }
    let sanction_button = fn(action : String, label : String) {
      @view.button([@view.text(label)], attrs=[
        @view.attr("type", "submit"),
        @view.attr("name", "action"),
        @view.attr("value", action),
        @view.attr_class("button button-small"),
      ])
    }
    let sanction_buttons : Array[@view.VNode] = []
    if state_label == "silenced" {
      sanction_buttons.push(sanction_button("unsilence", "Unsilence"))
    } else if state_label != "suspended" && state_label != "suspended + silenced" {
      sanction_buttons.push(sanction_button("silence", "Silence"))
    }
    if state_label == "suspended" {
      sanction_buttons.push(sanction_button("unsuspend", "Unsuspend"))
    } else {
      sanction_buttons.push(sanction_button("suspend", "Suspend"))
    }
    rows.push(
      @view.div([
        @view.a(safe_url(author_path(user)), [
          avatar(user, size="sm"),
          @view.span([@view.text(user.username)]),
        ], attrs=[@view.attr_class("admin-user")]),
        @view.span([@view.text(user.email)], attrs=[@view.attr_class("meta")]),
        @view.div(badges, attrs=[@view.attr_class("topic-flags")]),
        @view.div(controls_node, attrs=[@view.attr_class("admin-controls")]),
        @view.form_with_csrf(
          safe_url("/admin/users/" + user.id.to_string() + "/sanction"),
          frame.csrf_token,
          [
            @view.input(attrs=[
              @view.attr("type", "number"),
              @view.attr("name", "hours"),
              @view.attr("value", "24"),
              @view.attr("min", "1"),
              @view.attr_class("hours-input"),
            ]),
            @view.input(attrs=[
              @view.attr("type", "text"),
              @view.attr("name", "reason"),
              @view.attr("placeholder", "reason"),
              @view.attr_class("reason-input"),
            ]),
            @view.div(sanction_buttons, attrs=[
              @view.attr_class("sanction-buttons"),
            ]),
          ],
          attrs=[@view.attr_class("inline-form sanction-form")],
        ),
      ], attrs=[
        @view.attr_class("admin-row"),
        @view.attr_id("user-" + user.id.to_string()),
      ]),
    )
  }
  admin_page(frame, "users", "Users", [
    @view.div(rows, attrs=[@view.attr_class("admin-list")]),
  ])
}
