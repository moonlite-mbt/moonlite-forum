//! Badge chips.

///|
pub fn badge_type_class(badge_type : Int64) -> String {
  match badge_type {
    1 => "badge-gold"
    2 => "badge-silver"
    _ => "badge-bronze"
  }
}

///|
pub fn badge_chip(badge : @model.Badge) -> @view.VNode {
  @view.span([
    @view.text(badge.name),
  ], attrs=[
    @view.attr_class("badge-chip " + badge_type_class(badge.badge_type)),
    @view.attr("title", badge.description),
  ])
}

///|
pub fn badge_type_label(badge_type : Int64) -> String {
  match badge_type {
    1 => "Gold"
    2 => "Silver"
    _ => "Bronze"
  }
}

///|
fn badge_card(
  _frame : Frame,
  badge : @model.Badge,
  holders : Array[@model.User],
) -> @view.VNode {
  let faces : Array[@view.VNode] = []
  let mut shown = 0
  for user in holders {
    if shown >= 8 {
      break
    }
    faces.push(avatar(user, size="xs"))
    shown = shown + 1
  }
  @view.div([
    @view.div([
      @view.span([@view.text(badge.icon)], attrs=[
        @view.attr_class("badge-icon " + badge_type_class(badge.badge_type)),
      ]),
      @view.div([
        @view.h3([@view.text(badge.name)]),
        @view.span([@view.text(badge_type_label(badge.badge_type))], attrs=[
          @view.attr_class("badge-tier"),
        ]),
      ]),
    ], attrs=[@view.attr_class("badge-card-head")]),
    @view.p([@view.text(badge.description)], attrs=[@view.attr_class("badge-description")]),
    @view.div(faces, attrs=[@view.attr_class("badge-faces")]),
    @view.p([
      @view.text(holders.length().to_string() + " awarded"),
    ], attrs=[@view.attr_class("badge-awarded")]),
  ], attrs=[@view.attr_class("badge-card")])
}

///|
pub fn badges_page(
  frame : Frame,
  badges : Array[@model.Badge],
  holders : Map[Int64, Array[@model.User]],
) -> @view.VNode {
  let cards : Array[@view.VNode] = []
  for badge in badges {
    cards.push(badge_card(frame, badge, holders.get(badge.id).unwrap_or([])))
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Badges")]),
      @view.p([
        @view.text(
          "Badges recognise contributions. Some are granted automatically " +
          "as you take part, others are awarded by staff.",
        ),
      ], attrs=[@view.attr_class("page-description")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div(cards, attrs=[@view.attr_class("badge-grid")]),
  ]
  if frame.staff() {
    body.push(
      @view.p([
        @view.a(safe_url("/admin/badges"), [@view.text("Manage badges")]),
      ], attrs=[@view.attr_class("admin-shortcut")]),
    )
  }
  page(frame, "Badges", body)
}

///|
fn admin_badge_row(
  frame : Frame,
  badge : @model.Badge,
  holders : Array[@model.User],
) -> @view.VNode {
  let grants : Array[@view.VNode] = []
  for user in holders {
    grants.push(
      @view.form_with_csrf(
        safe_url(
          "/admin/badges/" + badge.id.to_string() + "/users/" + user.id.to_string(),
        ),
        frame.csrf_token,
        [
          @view.span([@view.text("@" + user.username)], attrs=[
            @view.attr_class("grant-name"),
          ]),
          @view.button([@view.text("Revoke")], attrs=[
            @view.attr("type", "submit"),
            @view.attr_class("button button-small"),
          ]),
        ],
        http_method="delete",
        attrs=[@view.attr_class("grant-row")],
      ),
    )
  }
  @view.tr([
    @view.td([@view.text(badge.name)]),
    @view.td([@view.text(badge_type_label(badge.badge_type))]),
    @view.td([@view.text(badge.description)]),
    @view.td(grants),
  ], attrs=[@view.attr_class("admin-row")])
}

///|
pub fn admin_badges_page(
  frame : Frame,
  badges : Array[@model.Badge],
  holders : Map[Int64, Array[@model.User]],
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  let options : Array[(String, String)] = []
  for badge in badges {
    rows.push(admin_badge_row(frame, badge, holders.get(badge.id).unwrap_or([])))
    options.push((badge.id.to_string(), badge.name))
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Badges")]),
      @view.a(safe_url("/admin"), [
        @view.text("Back to dashboard"),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div([
      @view.h2([@view.text("Create a badge")]),
      @view.form_with_csrf(safe_url("/admin/badges"), frame.csrf_token, [
        @view.text_field("name", label=Some("Name"), errors~),
        @view.text_field("slug", label=Some("Slug (optional)")),
        @view.text_field("icon", label=Some("Icon (short text)"), value="award"),
        @view.text_field("color", label=Some("Color"), value="E45735"),
        @view.text_field("description", label=Some("Description")),
        @view.select_field("badge_type", [
          ("1", "Gold"),
          ("2", "Silver"),
          ("3", "Bronze"),
        ], label=Some("Tier")),
        @view.button([@view.text("Create badge")], attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-primary"),
        ]),
      ], attrs=[@view.attr_class("stacked")]),
    ], attrs=[@view.attr_class("panel")]),
    @view.div([
      @view.h2([@view.text("Grant a badge")]),
      @view.form_with_csrf(safe_url("/admin/badges/grant"), frame.csrf_token, [
        @view.select_field("badge_id", options, label=Some("Badge")),
        @view.text_field("username", label=Some("Username")),
        @view.button([@view.text("Grant")], attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button"),
        ]),
      ], attrs=[@view.attr_class("inline-form")]),
    ], attrs=[@view.attr_class("panel")]),
    @view.div([
      @view.h2([@view.text("All badges")]),
      @view.table([
        @view.thead([
          @view.tr([
            @view.th([@view.text("Name")]),
            @view.th([@view.text("Tier")]),
            @view.th([@view.text("Description")]),
            @view.th([@view.text("Awarded")]),
          ]),
        ]),
        @view.tbody(rows),
      ], attrs=[@view.attr_class("table")]),
    ], attrs=[@view.attr_class("panel")]),
  ]
  page(frame, "Badges", body)
}
