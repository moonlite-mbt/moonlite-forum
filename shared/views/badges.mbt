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
pub fn badge_chip(badge : BadgeView) -> @view.VNode {
  @view.span([
    @view.text(badge.name),
  ], attrs=[
    @view.attr_class("badge-chip " + badge_type_class(badge.badge_type)),
    @view.attr("title", badge.description),
  ])
}

///|
pub fn badge_type_label(frame : Frame, badge_type : Int64) -> String {
  match badge_type {
    1 => frame.t_key(@gen.I18nKey::PagesBadgesGold)
    2 => frame.t_key(@gen.I18nKey::PagesBadgesSilver)
    _ => frame.t_key(@gen.I18nKey::PagesBadgesBronze)
  }
}

///|
fn badge_card(
  frame : Frame,
  badge : BadgeView,
  holders : Array[AuthorView],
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
        @view.span([@view.text(badge_type_label(frame, badge.badge_type))], attrs=[
          @view.attr_class("badge-tier"),
        ]),
      ]),
    ], attrs=[@view.attr_class("badge-card-head")]),
    @view.p([@view.text(badge.description)], attrs=[@view.attr_class("badge-description")]),
    @view.div(faces, attrs=[@view.attr_class("badge-faces")]),
    @view.p([
      @view.text(holders.length().to_string() + frame.t_key(@gen.I18nKey::PagesBadgesAwardedSuffix)),
    ], attrs=[@view.attr_class("badge-awarded")]),
  ], attrs=[@view.attr_class("badge-card")])
}

///|
pub fn badges_page(
  frame : Frame,
  badges : Array[BadgeView],
  holders : Map[Int64, Array[AuthorView]],
) -> @view.VNode {
  let cards : Array[@view.VNode] = []
  for badge in badges {
    cards.push(badge_card(frame, badge, holders.get(badge.id).unwrap_or([])))
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(frame.t_key(@gen.I18nKey::PagesBadgesTitle))]),
      @view.p([
        @view.text(
          frame.t_key(@gen.I18nKey::PagesBadgesIntro),
        ),
      ], attrs=[@view.attr_class("page-description")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div(cards, attrs=[@view.attr_class("badge-grid")]),
  ]
  if frame.staff() {
    body.push(
      @view.p([
        @view.a(safe_url("/admin/badges"), [@view.text(frame.t_key(@gen.I18nKey::PagesBadgesManage))]),
      ], attrs=[@view.attr_class("admin-shortcut")]),
    )
  }
  page(frame, frame.t_key(@gen.I18nKey::PagesBadgesTitle), body)
}

///|
fn admin_badge_row(
  frame : Frame,
  badge : BadgeView,
  holders : Array[AuthorView],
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
          @view.button([@view.text(frame.t_key(@gen.I18nKey::PagesBadgesRevoke))], attrs=[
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
    @view.td([@view.text(badge_type_label(frame, badge.badge_type))]),
    @view.td([@view.text(badge.description)]),
    @view.td(grants),
  ], attrs=[@view.attr_class("admin-row")])
}

///|
pub fn admin_badges_page(
  frame : Frame,
  badges : Array[BadgeView],
  holders : Map[Int64, Array[AuthorView]],
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  let options : Array[(String, String)] = []
  for badge in badges {
    rows.push(admin_badge_row(frame, badge, holders.get(badge.id).unwrap_or([])))
    options.push((badge.id.to_string(), badge.name))
  }
  let listing = if rows.is_empty() {
    @view.p([@view.text(frame.t_key(@gen.I18nKey::AdminCommonEmpty))], attrs=[@view.attr_class("empty-state")])
  } else {
    @view.table([
      @view.thead([
        @view.tr([
          @view.th([@view.text(frame.t_key(@gen.I18nKey::PagesBadgesName))]),
          @view.th([@view.text(frame.t_key(@gen.I18nKey::PagesBadgesTier))]),
          @view.th([@view.text(frame.t_key(@gen.I18nKey::PagesBadgesDescription))]),
          @view.th([@view.text(frame.t_key(@gen.I18nKey::PagesBadgesAwarded))]),
        ]),
      ]),
      @view.tbody(rows),
    ], attrs=[@view.attr_class("table")])
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h2([@view.text(frame.t_key(@gen.I18nKey::PagesBadgesCreate))]),
      @view.form_with_csrf(safe_url("/admin/badges"), frame.csrf_token, [
        @view.text_field("name", label=Some(frame.t_key(@gen.I18nKey::PagesBadgesName)), errors~),
        @view.text_field("slug", label=Some(frame.t_key(@gen.I18nKey::PagesBadgesSlugOptional))),
        @view.text_field("icon", label=Some(frame.t_key(@gen.I18nKey::PagesBadgesIcon)), value="award"),
        @view.text_field("color", label=Some(frame.t_key(@gen.I18nKey::PagesBadgesColor)), value="E45735"),
        @view.text_field("description", label=Some(frame.t_key(@gen.I18nKey::PagesBadgesDescription))),
        @view.select_field("badge_type", [
          ("1", "Gold"),
          ("2", "Silver"),
          ("3", "Bronze"),
        ], label=Some(frame.t_key(@gen.I18nKey::PagesBadgesTier))),
        @view.button([@view.text(frame.t_key(@gen.I18nKey::PagesBadgesCreateButton))], attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-primary"),
        ]),
      ], attrs=[@view.attr_class("stacked")]),
    ], attrs=[@view.attr_class("panel")]),
    @view.div([
      @view.h2([@view.text(frame.t_key(@gen.I18nKey::PagesBadgesGrantTitle))]),
      @view.form_with_csrf(safe_url("/admin/badges/grant"), frame.csrf_token, [
        @view.select_field("badge_id", options, label=Some(frame.t_key(@gen.I18nKey::PagesBadgesBadge))),
        @view.text_field("username", label=Some(frame.t_key(@gen.I18nKey::PagesBadgesUsername))),
        @view.button([@view.text(frame.t_key(@gen.I18nKey::PagesBadgesGrant))], attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button"),
        ]),
      ], attrs=[@view.attr_class("inline-form")]),
    ], attrs=[@view.attr_class("panel")]),
    @view.div([
      @view.h2([@view.text(frame.t_key(@gen.I18nKey::PagesBadgesAll))]),
      listing,
    ], attrs=[@view.attr_class("panel")]),
  ]
  admin_page(frame, "badges", frame.t_key(@gen.I18nKey::PagesBadgesTitle), body)
}
