//! groups views.

///|
fn group_visibility_label(visibility : Int64) -> String {
  match visibility {
    1 => "Members only"
    2 => "Staff only"
    _ => "Public"
  }
}

///|
fn group_card(_frame : Frame, group : @model.Group) -> @view.VNode {
  @view.a(
    safe_url("/g/" + group.slug),
    [
      @view.div([
        @view.span([@view.text(group.name)], attrs=[@view.attr_class("group-name")]),
        @view.span([
          @view.text(group.member_count.to_string() + " members"),
        ], attrs=[@view.attr_class("group-count")]),
      ], attrs=[@view.attr_class("group-card-head")]),
      @view.p([@view.text(group.bio)], attrs=[@view.attr_class("group-bio")]),
      @view.span([
        @view.text(group_visibility_label(group.visibility)),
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
  groups : Array[@model.Group],
) -> @view.VNode {
  let cards : Array[@view.VNode] = []
  for group in groups {
    cards.push(group_card(frame, group))
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Groups")]),
      @view.p([
        @view.text(
          "Join a group to follow its members, receive mentions and show a " +
          "membership badge on your profile.",
        ),
      ], attrs=[@view.attr_class("page-description")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div(cards, attrs=[@view.attr_class("group-grid")]),
  ]
  if frame.staff() {
    body.push(
      @view.p([
        @view.a(safe_url("/admin/groups"), [
          @view.text("Manage groups"),
        ]),
      ], attrs=[@view.attr_class("admin-shortcut")]),
    )
  }
  page(frame, "Groups", body)
}

///|
fn member_tile(_frame : Frame, user : @model.User) -> @view.VNode {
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
  group : @model.Group,
  members : Array[@model.User],
  is_member : Bool,
  viewer : @model.User?,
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
            @view.button([@view.text("Leave group")], attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("button"),
            ]),
          ], http_method="delete"),
        )
      } else if group.visibility == 0L {
        actions.push(
          @view.form_with_csrf(safe_url("/g/" + group.slug + "/join"), frame.csrf_token(), [
            @view.button([@view.text("Join group")], attrs=[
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
          @view.text(group_visibility_label(group.visibility)),
          @view.text(" · "),
          @view.text(group.member_count.to_string() + " members"),
        ], attrs=[@view.attr_class("group-meta")]),
      ]),
      @view.div(actions, attrs=[@view.attr_class("group-actions")]),
    ], attrs=[@view.attr_class("page-header group-header"), @view.attr("style", "border-top: 4px solid #" + group.color)]),
    @view.p([@view.text(group.bio)], attrs=[@view.attr_class("group-about")]),
    @view.h2([@view.text("Members")]),
    @view.div(tiles, attrs=[@view.attr_class("member-grid")]),
  ]
  page(frame, group.name, body)
}

///|
fn admin_group_row(group : @model.Group) -> @view.VNode {
  @view.tr([
    @view.td([
      @view.a(safe_url("/g/" + group.slug), [
        @view.text(group.name),
      ]),
    ]),
    @view.td([@view.text(group.slug)]),
    @view.td([@view.text(group_visibility_label(group.visibility))]),
    @view.td([@view.text(group.member_count.to_string())]),
    @view.td([
      @view.a(safe_url("/admin/groups/" + group.id.to_string()), [
        @view.text("Edit"),
      ]),
    ]),
  ], attrs=[@view.attr_class("admin-row")])
}

///|
pub fn admin_groups_page(
  frame : Frame,
  groups : Array[@model.Group],
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for group in groups {
    rows.push(admin_group_row(group))
  }
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Groups")]),
      @view.a(safe_url("/admin"), [
        @view.text("Back to dashboard"),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div([
      @view.h2([@view.text("Create a group")]),
      @view.form_with_csrf(safe_url("/admin/groups"), frame.csrf_token(), [
        @view.text_field("name", label=Some("Name"), errors~),
        @view.text_field("slug", label=Some("Slug (optional)")),
        @view.text_field("color", label=Some("Color"), value="0088CC"),
        @view.text_field("bio", label=Some("Description")),
        @view.select_field("visibility", [
          ("0", "Public"),
          ("1", "Members only"),
          ("2", "Staff only"),
        ], label=Some("Visibility")),
        @view.button([@view.text("Create group")], attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-primary"),
        ]),
      ], attrs=[@view.attr_class("stacked")]),
    ], attrs=[@view.attr_class("panel")]),
    @view.div([
      @view.h2([@view.text("All groups")]),
      @view.table([
        @view.thead([
          @view.tr([
            @view.th([@view.text("Name")]),
            @view.th([@view.text("Slug")]),
            @view.th([@view.text("Visibility")]),
            @view.th([@view.text("Members")]),
            @view.th([@view.text("")]),
          ]),
        ]),
        @view.tbody(rows),
      ], attrs=[@view.attr_class("table")]),
    ], attrs=[@view.attr_class("panel")]),
  ]
  page(frame, "Groups", body)
}
