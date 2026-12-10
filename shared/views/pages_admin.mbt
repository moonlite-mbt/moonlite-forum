//! Staff dashboard, category management, review queue and user roles.

///|
pub fn admin_nav(frame : Frame, active : String) -> @view.VNode {
  let item = fn(name : String, path : String, label : String) {
    (label, path, active == name)
  }
  ui_tabs(
    [
      item("dashboard", "/admin", frame.t_key(@gen.I18nKey::AdminNavDashboard)),
      item("settings", "/admin/settings", frame.t_key(@gen.I18nKey::AdminNavSettings)),
      item("categories", "/admin/categories", frame.t_key(@gen.I18nKey::AdminNavCategories)),
      item("review", "/admin/flags", frame.t_key(@gen.I18nKey::AdminNavReview)),
      item("watched_words", "/admin/watched-words", frame.t_key(@gen.I18nKey::AdminNavWatchedWords)),
      item("users", "/admin/users", frame.t_key(@gen.I18nKey::AdminNavUsers)),
      item("groups", "/admin/groups", frame.t_key(@gen.I18nKey::AdminNavGroups)),
      item("badges", "/admin/badges", frame.t_key(@gen.I18nKey::AdminNavBadges)),
      item("invites", "/admin/invites", frame.t_key(@gen.I18nKey::AdminNavInvites)),
      item("api_keys", "/admin/api-keys", frame.t_key(@gen.I18nKey::AdminNavApiKeys)),
      item("webhooks", "/admin/webhooks", frame.t_key(@gen.I18nKey::AdminNavWebhooks)),
      item("emails", "/admin/emails", frame.t_key(@gen.I18nKey::AdminNavEmails)),
      item("messages", "/admin/messages", frame.t_key(@gen.I18nKey::AdminNavMessages)),
      item("logs", "/admin/logs", frame.t_key(@gen.I18nKey::AdminNavLogs)),
    ],
    class="tabs",
    tab_class="tab",
    active_class="tab-active",
  )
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
  cards.push(card(frame.t_key(@gen.I18nKey::AdminDashboardUsers), users, "/admin/users"))
  cards.push(card(frame.t_key(@gen.I18nKey::AdminDashboardTopics), topics, "/latest"))
  cards.push(card(frame.t_key(@gen.I18nKey::AdminDashboardPosts), posts, "/latest"))
  cards.push(card(frame.t_key(@gen.I18nKey::AdminDashboardPendingFlags), pending_flags, "/admin/flags"))
  admin_page(frame, "dashboard", frame.t_key(@gen.I18nKey::AdminDashboardTitle), [
    @view.div(cards, attrs=[@view.attr_class("stats")]),
    @view.p([
      @view.text(
        frame.t_key(@gen.I18nKey::AdminDashboardDescription),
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
  topic_template : String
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
  @view.form_with_csrf(safe_url(action), frame.csrf_token, [
    ui_field(
      frame.t_key(@gen.I18nKey::AdminCategoriesName),
      [ui_input(name="name", value=values.name, attrs=[@view.attr("id", "name")], errors~)],
      name="name",
      errors~,
      attrs=[@view.attr_class("field field-name")],
    ),
    ui_field(
      frame.t_key(@gen.I18nKey::AdminCategoriesSlug),
      [ui_input(name="slug", value=values.slug, attrs=[@view.attr("id", "slug")], errors~)],
      name="slug",
      errors~,
      attrs=[@view.attr_class("field field-slug")],
    ),
    ui_field(
      frame.t_key(@gen.I18nKey::AdminCategoriesColour),
      [ui_input(name="color", value=values.color, attrs=[@view.attr("id", "color")], errors~)],
      name="color",
      errors~,
      attrs=[@view.attr_class("field field-color")],
    ),
    ui_field(
      frame.t_key(@gen.I18nKey::AdminCategoriesDescription),
      [ui_textarea(name="description", value=values.description, attrs=[@view.attr("id", "description")], errors~)],
      name="description",
      errors~,
      attrs=[@view.attr_class("field field-description")],
    ),
    ui_field(
      frame.t_key(@gen.I18nKey::AdminCategoriesTopicTemplate),
      [ui_textarea(name="topic_template", value=values.topic_template, attrs=[@view.attr("id", "topic_template"), @view.attr("rows", "4")], errors~)],
      name="topic_template",
      errors~,
      attrs=[@view.attr_class("field field-topic-template")],
    ),
    ui_field(
      frame.t_key(@gen.I18nKey::AdminCategoriesPosition),
      [ui_input(name="position", value=values.position, attrs=[@view.attr("id", "position")], errors~)],
      name="position",
      errors~,
      attrs=[@view.attr_class("field field-position")],
    ),
    select_field(
      "parent_id",
      parents,
      label=Some(frame.t_key(@gen.I18nKey::AdminCategoriesParentCategory)),
      selected=Some(values.parent_id),
      errors~,
    ),
    ui_field(
      frame.t_key(@gen.I18nKey::AdminCategoriesVisibleGroups),
      [ui_input(name="groups", value=values.groups, attrs=[@view.attr("id", "groups")], errors~)],
      name="groups",
      errors~,
      attrs=[@view.attr_class("field field-groups")],
    ),
    ui_button(submit, attrs=[
      @view.attr("type", "submit"),
      @view.attr_class("button button-primary"),
    ]),
  ], http_method=verb, attrs=[@view.attr_class("stacked")])
}

///|
fn category_row(frame : Frame, category : CategoryView, child : Bool) -> @view.VNode {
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
        category.topic_count.to_string() + " " + frame.t_key(@gen.I18nKey::AdminCategoriesTopics) + " · " + category.description,
      ),
    ], attrs=[@view.attr_class("meta")]),
  )
  children.push(
    ui_link_button(
      frame.t_key(@gen.I18nKey::AdminCategoriesEdit),
      "/admin/categories/" + category.id.to_string() + "/edit",
      attrs=[@view.attr_class("link-button")],
    ),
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
    rows.push(category_row(frame, category, false))
    for child in categories {
      if child.parent_id == category.id {
        rows.push(category_row(frame, child, true))
      }
    }
  }
  admin_page(frame, "categories", frame.t_key(@gen.I18nKey::AdminCategoriesTitle), [
    @view.div(rows, attrs=[@view.attr_class("admin-list")]),
    @view.h2([@view.text(frame.t_key(@gen.I18nKey::AdminCategoriesNewCategory))]),
    category_form(frame, "/admin/categories", values, parents, errors, "post", frame.t_key(@gen.I18nKey::AdminCategoriesCreate)),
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
  admin_page(frame, "categories", frame.t_key(@gen.I18nKey::AdminCategoriesEditPrefix) + category.name, [
    category_form(
      frame,
      "/admin/categories/" + category.id.to_string(),
      values,
      parents,
      errors,
      "patch",
      frame.t_key(@gen.I18nKey::AdminCategoriesSave),
    ),
    @view.form_with_csrf(
      safe_url("/admin/categories/" + category.id.to_string()),
      frame.csrf_token,
      [
        ui_button(frame.t_key(@gen.I18nKey::AdminCategoriesDelete), variant="danger", attrs=[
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
    rows.push(@view.p([@view.text(frame.t_key(@gen.I18nKey::AdminWatchedWordsEmpty))], attrs=[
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
            ui_button(frame.t_key(@gen.I18nKey::AdminWatchedWordsRemove), attrs=[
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
      ui_field(
        frame.t_key(@gen.I18nKey::AdminWatchedWordsWordLabel),
        [ui_input(name="word", attrs=[@view.attr("id", "word")])],
        name="word",
        attrs=[@view.attr_class("field field-word")],
      ),
      select_field(
        "action",
        [
          ("block", frame.t_key(@gen.I18nKey::AdminWatchedWordsActionBlock)),
          ("censor", frame.t_key(@gen.I18nKey::AdminWatchedWordsActionCensor)),
          ("flag", frame.t_key(@gen.I18nKey::AdminWatchedWordsActionFlag)),
          ("replace", frame.t_key(@gen.I18nKey::AdminWatchedWordsActionReplace)),
        ],
        label=Some(frame.t_key(@gen.I18nKey::AdminWatchedWordsActionLabel)),
      ),
      ui_field(
        frame.t_key(@gen.I18nKey::AdminWatchedWordsReplacementLabel),
        [ui_input(name="replacement", attrs=[@view.attr("id", "replacement")])],
        name="replacement",
        attrs=[@view.attr_class("field field-replacement")],
      ),
      ui_button(frame.t_key(@gen.I18nKey::AdminWatchedWordsAdd), attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary"),
      ]),
    ],
    attrs=[@view.attr_class("stacked")],
  )
  admin_page(frame, "watched_words", frame.t_key(@gen.I18nKey::AdminWatchedWordsTitle), [
    @view.div(rows, attrs=[@view.attr_class("admin-list")]),
    @view.h2([@view.text(frame.t_key(@gen.I18nKey::AdminWatchedWordsAddHeading))]),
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
      ui_button(label, attrs=[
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
    rows.push(@view.p([@view.text(frame.t_key(@gen.I18nKey::AdminReviewEmpty))], attrs=[
      @view.attr_class("empty-state"),
    ]))
  }
  for entry in entries {
    let reviewable = entry.reviewable
    let path = "/admin/flags/" + reviewable.id.to_string()
    let agree_label = if reviewable.reason == "queued_post" {
      frame.t_key(@gen.I18nKey::AdminReviewApprovePost)
    } else {
      match reviewable.target_type {
        "topic" => frame.t_key(@gen.I18nKey::AdminReviewAgreeCloseTopic)
        "user" => frame.t_key(@gen.I18nKey::AdminReviewAgreeWarnMember)
        _ => frame.t_key(@gen.I18nKey::AdminReviewAgreeHidePost)
      }
    }
    let disagree_label = if reviewable.reason == "queued_post" {
      frame.t_key(@gen.I18nKey::AdminReviewRejectPost)
    } else {
      frame.t_key(@gen.I18nKey::AdminReviewDisagree)
    }
    let nodes : Array[@view.VNode] = [
      @view.div([
        @view.strong([@view.text(reviewable.target_type + ": " + entry.label)]),
        @view.span([@view.text(" · " + frame.t_key(@gen.I18nKey::AdminReviewReportedBy) + " " + entry.reporter + " " + frame.t_key(@gen.I18nKey::AdminReviewAs) + " " + reviewable.reason)]),
        ui_badge(" · " + frame.t_key(@gen.I18nKey::AdminReviewScore) + " " + reviewable.score.to_string(), attrs=[
          @view.attr_class("review-score"),
        ]),
        ui_badge(" · " + time_ago(frame.now(), reviewable.created_at, i18n=Some(frame.i18n)), attrs=[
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
            ui_button(frame.t_key(@gen.I18nKey::AdminReviewClaim), attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("action-button"),
            ]),
          ],
          attrs=[@view.attr_class("inline-form")],
        ),
      )
    } else {
      actions.push(
        @view.span([@view.text(frame.t_key(@gen.I18nKey::AdminReviewClaimedBy) + entry.claimant)], attrs=[
          @view.attr_class("meta"),
        ]),
      )
    }
    nodes.push(@view.div(actions, attrs=[@view.attr_class("review-actions")]))
    rows.push(@view.div(nodes, attrs=[@view.attr_class("review-item")]))
  }
  let recent : Array[@view.VNode] = [
    @view.h2([@view.text(frame.t_key(@gen.I18nKey::AdminReviewRecentlyHandled))]),
  ]
  if handled.is_empty() {
    recent.push(@view.p([@view.text(frame.t_key(@gen.I18nKey::AdminReviewNoHandled))], attrs=[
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
  admin_page(frame, "review", frame.t_key(@gen.I18nKey::AdminReviewTitle), [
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
      badges.push(ui_badge(frame.t_key(@gen.I18nKey::UsersProfileAdmin), attrs=[@view.attr_class("topic-flag")]))
    }
    if user.moderator {
      badges.push(ui_badge(frame.t_key(@gen.I18nKey::UsersProfileModerator), attrs=[@view.attr_class("topic-flag")]))
    }
    let controls : Array[@view.VNode] = []
    if pending.contains(user.id) {
      badges.push(ui_badge(frame.t_key(@gen.I18nKey::AdminUsersPendingApproval), attrs=[
        @view.attr_class("topic-flag danger-flag"),
      ]))
      controls.push(
        @view.form_with_csrf(
          safe_url("/admin/users/" + user.id.to_string() + "/approve"),
          frame.csrf_token,
          [
            ui_button(frame.t_key(@gen.I18nKey::AdminUsersApprove), attrs=[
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
          ui_button(label, attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("link-button"),
          ]),
        ],
        attrs=[@view.attr_class("inline-form")],
      )
    }
    if user.admin {
      controls.push(toggle("demote_admin", frame.t_key(@gen.I18nKey::AdminUsersRemoveAdmin)))
    } else {
      controls.push(toggle("promote_admin", frame.t_key(@gen.I18nKey::AdminUsersMakeAdmin)))
    }
    if user.moderator {
      controls.push(toggle("demote_moderator", frame.t_key(@gen.I18nKey::AdminUsersRemoveModerator)))
    } else {
      controls.push(toggle("promote_moderator", frame.t_key(@gen.I18nKey::AdminUsersMakeModerator)))
    }
    let controls_node : Array[@view.VNode] = []
    for node in controls {
      controls_node.push(node)
    }
    let state_label = sanction_state(user, frame.now())
    if state_label != "active" {
      badges.push(
        ui_badge(state_label, attrs=[
          @view.attr_class("topic-flag danger-flag"),
        ]),
      )
    }
    let sanction_button = fn(action : String, label : String) {
      ui_button(label, attrs=[
        @view.attr("type", "submit"),
        @view.attr("name", "action"),
        @view.attr("value", action),
        @view.attr_class("button button-small"),
      ])
    }
    let sanction_buttons : Array[@view.VNode] = []
    if state_label == "silenced" {
      sanction_buttons.push(sanction_button("unsilence", frame.t_key(@gen.I18nKey::AdminUsersUnsilence)))
    } else if state_label != "suspended" && state_label != "suspended + silenced" {
      sanction_buttons.push(sanction_button("silence", frame.t_key(@gen.I18nKey::AdminUsersSilence)))
    }
    if state_label == "suspended" {
      sanction_buttons.push(sanction_button("unsuspend", frame.t_key(@gen.I18nKey::AdminUsersUnsuspend)))
    } else {
      sanction_buttons.push(sanction_button("suspend", frame.t_key(@gen.I18nKey::AdminUsersSuspend)))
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
              @view.attr("placeholder", frame.t_key(@gen.I18nKey::AdminUsersReasonPlaceholder)),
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
  admin_page(frame, "users", frame.t_key(@gen.I18nKey::AdminUsersTitle), [
    @view.div(rows, attrs=[@view.attr_class("admin-list")]),
  ])
}

///
/// Read-only staff index of private conversations.
pub fn admin_messages_page(
  frame : Frame,
  entries : Array[(TopicView, Array[AuthorView])],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for (topic, participants) in entries {
    let names : Array[String] = []
    for participant in participants {
      names.push(participant.username)
    }
    rows.push(
      @view.div([
        @view.div([
          @view.a(safe_url(topic_path_view(topic)), [@view.text(topic.title)], attrs=[
            @view.attr_class("admin-row-title"),
          ]),
          @view.span([@view.text(time_ago(frame.now(), topic.last_posted_at))], attrs=[
            @view.attr_class("meta"),
          ]),
        ], attrs=[@view.attr_class("admin-row-head")]),
        @view.div([
          @view.span([@view.text(frame.t_key(@gen.I18nKey::AdminMessagesParticipants))], attrs=[
            @view.attr_class("meta"),
          ]),
          @view.text(names.join(", ")),
          @view.span([@view.text(" · " + pluralize(topic.posts_count, frame.t_key(@gen.I18nKey::AdminMessagesPostSingular), frame.t_key(@gen.I18nKey::AdminMessagesPostPlural)))], attrs=[
            @view.attr_class("meta"),
          ]),
        ], attrs=[@view.attr_class("admin-row-body")]),
      ], attrs=[@view.attr_class("admin-row")]),
    )
  }
  let listing = if rows.is_empty() {
    @view.p([@view.text(frame.t_key(@gen.I18nKey::AdminMessagesEmpty))], attrs=[
      @view.attr_class("empty-state"),
    ])
  } else {
    @view.div(rows, attrs=[@view.attr_class("admin-list")])
  }
  admin_page(frame, "messages", frame.t_key(@gen.I18nKey::AdminMessagesTitle), [listing])
}
