//! groups views.

///|
fn group_visibility_label(frame : Frame, visibility : Int64) -> String {
  match visibility {
    1 => frame.t_key(@gen.I18nKey::PagesGroupsMembersOnly)
    2 => frame.t_key(@gen.I18nKey::PagesGroupsStaffOnly)
    _ => frame.t_key(@gen.I18nKey::PagesGroupsPublic)
  }
}

///|
fn group_card(frame : Frame, group : GroupView) -> @view.VNode {
  @view.a(
    safe_url("/g/" + group.slug),
    [
      @view.div([
        @view.span([@view.text(group.name)], attrs=[@view.attr_class("group-name")]),
        @view.span([
          @view.text(group.member_count.to_string() + frame.t_key(@gen.I18nKey::PagesGroupsMembersSuffix)),
        ], attrs=[@view.attr_class("group-count")]),
      ], attrs=[@view.attr_class("group-card-head")]),
      @view.p([@view.text(group.bio)], attrs=[@view.attr_class("group-bio")]),
      @view.span([
        @view.text(group_visibility_label(frame, group.visibility)),
      ], attrs=[@view.attr_class("group-visibility")]),
    ],
    attrs=[
      @view.attr_class("group-card"),
      @view.attr("style", "border-color: #" + group.color),
      @view.attr("data-group-card", group.slug),
    ],
  )
}

///|
pub fn groups_page(
  frame : Frame,
  groups : Array[GroupView],
) -> @view.VNode {
  let cards : Array[@view.VNode] = []
  for group in groups {
    cards.push(group_card(frame, group))
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(frame.t_key(@gen.I18nKey::PagesGroupsTitle))]),
      @view.p([
        @view.text(
          frame.t_key(@gen.I18nKey::PagesGroupsIntro),
        ),
      ], attrs=[@view.attr_class("page-description")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div(cards, attrs=[@view.attr_class("group-grid")]),
  ]
  if frame.staff() {
    body.push(
      @view.p([
        @view.a(safe_url("/admin/groups"), [
          @view.text(frame.t_key(@gen.I18nKey::PagesGroupsManage)),
        ]),
      ], attrs=[@view.attr_class("admin-shortcut")]),
    )
  }
  page(frame, frame.t_key(@gen.I18nKey::PagesGroupsTitle), body)
}

///|
fn member_tile(_frame : Frame, user : AuthorView) -> @view.VNode {
  @view.div([
    avatar(user, size="sm"),
    @view.div([
      @view.a(safe_url("/u/" + user.username), [
        @view.text(user.name),
      ], attrs=[@view.attr("data-user-card", user.username)]),
      @view.span([
        @view.text("@"),
        @view.text(user.username),
      ], attrs=[@view.attr_class("member-handle")]),
    ], attrs=[@view.attr_class("member-main")]),
  ], attrs=[@view.attr_class("member-tile")])
}

///|
pub fn group_page(
  frame : Frame,
  group : GroupView,
  members : Array[AuthorView],
  is_member : Bool,
  viewer : AuthorView?,
) -> @view.VNode {
  let tiles : Array[@view.VNode] = []
  for user in members {
    tiles.push(member_tile(frame, user))
  }
  let actions : Array[@view.VNode] = []
  match viewer {
    Some(_) =>
      if is_member {
        actions.push(
          @view.form_with_csrf(safe_url("/g/" + group.slug + "/leave"), frame.csrf_token(), [
            @view.button([@view.text(frame.t_key(@gen.I18nKey::PagesGroupsLeave))], attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("button"),
            ]),
          ], http_method="delete"),
        )
      } else if group.visibility == 0L {
        actions.push(
          @view.form_with_csrf(safe_url("/g/" + group.slug + "/join"), frame.csrf_token(), [
            @view.button([@view.text(frame.t_key(@gen.I18nKey::PagesGroupsJoin))], attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("button button-primary"),
            ]),
          ]),
        )
      }
    None => ()
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.div([
        @view.h1([@view.text(group.name)]),
        @view.span([
          @view.text(group_visibility_label(frame, group.visibility)),
          @view.text(" · "),
          @view.text(group.member_count.to_string() + frame.t_key(@gen.I18nKey::PagesGroupsMembersSuffix)),
        ], attrs=[@view.attr_class("group-meta")]),
      ]),
      @view.div(actions, attrs=[@view.attr_class("group-actions")]),
    ], attrs=[@view.attr_class("page-header group-header"), @view.attr("style", "border-top: 4px solid #" + group.color)]),
    @view.p([@view.text(group.bio)], attrs=[@view.attr_class("group-about")]),
    @view.h2([@view.text(frame.t_key(@gen.I18nKey::PagesGroupsMembers))]),
    @view.div(tiles, attrs=[@view.attr_class("member-grid")]),
  ]
  page(frame, group.name, body)
}

///|
fn admin_group_row(frame : Frame, group : GroupView) -> @view.VNode {
  @view.tr([
    @view.td([
      @view.a(safe_url("/g/" + group.slug), [
        @view.text(group.name),
      ]),
    ]),
    @view.td([@view.text(group.slug)]),
    @view.td([@view.text(group_visibility_label(frame, group.visibility))]),
    @view.td([@view.text(group.member_count.to_string())]),
    @view.td([
      @view.a(safe_url("/admin/groups/" + group.id.to_string()), [
        @view.text(frame.t_key(@gen.I18nKey::PagesGroupsEdit)),
      ]),
    ]),
  ], attrs=[@view.attr_class("admin-row")])
}

///|
pub fn admin_groups_page(
  frame : Frame,
  groups : Array[GroupView],
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for group in groups {
    rows.push(admin_group_row(frame, group))
  }
  let listing = if rows.is_empty() {
    @view.p([@view.text(frame.t_key(@gen.I18nKey::AdminCommonEmpty))], attrs=[@view.attr_class("empty-state")])
  } else {
    @view.table([
      @view.thead([
        @view.tr([
          @view.th([@view.text(frame.t_key(@gen.I18nKey::PagesGroupsName))]),
          @view.th([@view.text(frame.t_key(@gen.I18nKey::PagesGroupsSlug))]),
          @view.th([@view.text(frame.t_key(@gen.I18nKey::PagesGroupsVisibility))]),
          @view.th([@view.text(frame.t_key(@gen.I18nKey::PagesGroupsMembers))]),
          @view.th([@view.text("")]),
        ]),
      ]),
      @view.tbody(rows),
    ], attrs=[@view.attr_class("table")])
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h2([@view.text(frame.t_key(@gen.I18nKey::PagesGroupsCreate))]),
      @view.form_with_csrf(safe_url("/admin/groups"), frame.csrf_token(), [
        @view.text_field("name", label=Some(frame.t_key(@gen.I18nKey::PagesGroupsName)), errors~),
        @view.text_field("slug", label=Some(frame.t_key(@gen.I18nKey::PagesGroupsSlugOptional))),
        @view.text_field("color", label=Some(frame.t_key(@gen.I18nKey::PagesGroupsColor)), value="0088CC"),
        @view.text_field("bio", label=Some(frame.t_key(@gen.I18nKey::PagesGroupsDescription))),
        @view.select_field("visibility", [
          ("0", frame.t_key(@gen.I18nKey::PagesGroupsPublic)),
          ("1", frame.t_key(@gen.I18nKey::PagesGroupsMembersOnly)),
          ("2", frame.t_key(@gen.I18nKey::PagesGroupsStaffOnly)),
        ], label=Some(frame.t_key(@gen.I18nKey::PagesGroupsVisibility))),
        @view.button([@view.text(frame.t_key(@gen.I18nKey::PagesGroupsCreateButton))], attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-primary"),
        ]),
      ], attrs=[@view.attr_class("stacked")]),
    ], attrs=[@view.attr_class("panel")]),
    @view.div([
      @view.h2([@view.text(frame.t_key(@gen.I18nKey::PagesGroupsAll))]),
      listing,
    ], attrs=[@view.attr_class("panel")]),
  ]
  admin_page(frame, "groups", frame.t_key(@gen.I18nKey::PagesGroupsTitle), body)
}
