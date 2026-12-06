//! directory views.

///|
fn directory_card(
  _frame : Frame,
  user : @model.User,
  progress : TrustProgress,
  groups : Array[@model.Group],
  badges : Array[@model.Badge],
) -> @view.VNode {
  let chips : Array[@view.VNode] = []
  for badge in badges {
    chips.push(badge_chip(badge))
  }
  let group_bits : Array[@view.VNode] = []
  for group in groups {
    group_bits.push(
      @view.a(safe_url("/g/" + group.slug), [@view.text(group.name)], attrs=[
        @view.attr_class("group-chip"),
      ]),
    )
  }
  @view.article([
    @view.div([
      avatar(user, size="lg"),
      @view.div([
        @view.a(safe_url("/u/" + user.username), [@view.text(user.name)], attrs=[
          @view.attr("data-user-card", user.username),
          @view.attr_class("directory-name"),
        ]),
        @view.span([@view.text("@" + user.username)], attrs=[
          @view.attr_class("member-handle"),
        ]),
      ], attrs=[@view.attr_class("directory-identity")]),
      @view.span([@view.text(trust_level_badge(progress.level))], attrs=[
        @view.attr_class("trust-pill"),
        @view.attr("title", trust_level_name(progress.level)),
      ]),
    ], attrs=[@view.attr_class("directory-head")]),
    @view.div(group_bits, attrs=[@view.attr_class("directory-groups")]),
    @view.div(chips, attrs=[@view.attr_class("badge-faces")]),
    @view.div([
      @view.span([@view.text(progress.posts.to_string())], attrs=[@view.attr_class("stat-value")]),
      @view.span([@view.text("posts")], attrs=[@view.attr_class("stat-label")]),
      @view.span([@view.text(user.likes_received.to_string())], attrs=[@view.attr_class("stat-value")]),
      @view.span([@view.text("likes")], attrs=[@view.attr_class("stat-label")]),
    ], attrs=[@view.attr_class("directory-stats")]),
  ], attrs=[@view.attr_class("directory-card")])
}

///|
fn directory_tab(path : String, label : String, active : Bool) -> @view.VNode {
  @view.a(safe_url(path), [@view.text(label)], attrs=[
    @view.attr_class(if active { "tab tab-active" } else { "tab" }),
  ])
}

///|
pub fn directory_page(
  frame : Frame,
  users : Array[@model.User],
  groups : Map[Int64, Array[@model.Group]],
  badges : Map[Int64, Array[@model.Badge]],
  period : String,
  order : String,
) -> @view.VNode {
  let cards : Array[@view.VNode] = []
  for user in users {
    let progress = trust_progress(user, frame.now())
    cards.push(
      directory_card(
        frame,
        user,
        progress,
        groups.get(user.id).unwrap_or([]),
        badges.get(user.id).unwrap_or([]),
      ),
    )
  }
  let period_path = "/u?order=" + order + "&period="
  let order_path = "/u?period=" + period + "&order="
  let body : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text("Members")]),
      @view.p([
        @view.text("Discover the people behind the conversations."),
      ], attrs=[@view.attr_class("page-description")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.nav([
      directory_tab(period_path + "all", "All time", period == "all"),
      directory_tab(period_path + "weekly", "This week", period == "weekly"),
      directory_tab(period_path + "monthly", "This month", period == "monthly"),
      directory_tab(order_path + "likes", "Most liked", order == "likes"),
      directory_tab(order_path + "posts", "Most posts", order == "posts"),
      directory_tab(order_path + "topics", "Most topics", order == "topics"),
    ], attrs=[@view.attr_class("tabs directory-tabs")]),
    @view.div(cards, attrs=[@view.attr_class("directory-grid")]),
  ]
  page(frame, "Members", body)
}
