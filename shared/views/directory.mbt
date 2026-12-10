//! directory views.

///|
fn directory_card(
  frame : Frame,
  user : AuthorView,
  progress : TrustProgress,
  groups : Array[GroupView],
  badges : Array[BadgeView],
) -> @view.VNode {
  let chips : Array[@view.VNode] = []
  for badge in badges {
    chips.push(badge_chip(badge))
  }
  let group_bits : Array[@view.VNode] = []
  for group in groups {
    group_bits.push(
      ui_link_button(group.name, "/g/" + group.slug, attrs=[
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
      ui_badge(trust_level_badge(progress.level), attrs=[
        @view.attr_class("trust-pill"),
        @view.attr("title", trust_level_name(progress.level, i18n=Some(frame.i18n))),
      ]),
    ], attrs=[@view.attr_class("directory-head")]),
    @view.div(group_bits, attrs=[@view.attr_class("directory-groups")]),
    @view.div(chips, attrs=[@view.attr_class("badge-faces")]),
    @view.div([
      @view.span([@view.text(progress.posts.to_string())], attrs=[@view.attr_class("stat-value")]),
      @view.span([@view.text(frame.t_key(@gen.I18nKey::UsersDirectoryStatPosts))], attrs=[@view.attr_class("stat-label")]),
      @view.span([@view.text(user.likes_received.to_string())], attrs=[@view.attr_class("stat-value")]),
      @view.span([@view.text(frame.t_key(@gen.I18nKey::UsersDirectoryStatLikes))], attrs=[@view.attr_class("stat-label")]),
      @view.span([@view.text(user.solutions_count.to_string())], attrs=[@view.attr_class("stat-value")]),
      @view.span([@view.text(frame.t_key(@gen.I18nKey::UsersDirectoryStatSolutions))], attrs=[@view.attr_class("stat-label")]),
    ], attrs=[@view.attr_class("directory-stats")]),
  ], attrs=[@view.attr_class("directory-card")])
}

///|
fn directory_tab(path : String, label : String, active : Bool) -> (String, String, Bool) {
  (label, path, active)
}

///|
pub fn directory_page(
  frame : Frame,
  users : Array[AuthorView],
  groups : Map[Int64, Array[GroupView]],
  badges : Map[Int64, Array[BadgeView]],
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
      @view.h1([@view.text(frame.t_key(@gen.I18nKey::UsersDirectoryTitle))]),
      @view.p([
        @view.text(frame.t_key(@gen.I18nKey::UsersDirectoryDescription)),
      ], attrs=[@view.attr_class("page-description")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.div([
      @view.div([
        @view.span([@view.text(frame.t_key(@gen.I18nKey::UsersDirectoryFilterPeriod))], attrs=[
          @view.attr_class("directory-filter-label"),
        ]),
        ui_tabs([
          directory_tab(period_path + "all", frame.t_key(@gen.I18nKey::UsersDirectoryTabAllTime), period == "all"),
          directory_tab(period_path + "weekly", frame.t_key(@gen.I18nKey::UsersDirectoryTabThisWeek), period == "weekly"),
          directory_tab(period_path + "monthly", frame.t_key(@gen.I18nKey::UsersDirectoryTabThisMonth), period == "monthly"),
        ], class="tabs", tab_class="tab", active_class="tab-active", attrs=[
          @view.attr_class("directory-tabs"),
          @view.attr("aria-label", frame.t_key(@gen.I18nKey::UsersDirectoryFilterPeriod)),
        ]),
      ], attrs=[@view.attr_class("directory-filter-group")]),
      @view.div([
        @view.span([@view.text(frame.t_key(@gen.I18nKey::UsersDirectoryFilterOrder))], attrs=[
          @view.attr_class("directory-filter-label"),
        ]),
        ui_tabs([
          directory_tab(order_path + frame.t_key(@gen.I18nKey::UsersDirectoryStatLikes), frame.t_key(@gen.I18nKey::UsersDirectoryTabMostLiked), order == frame.t_key(@gen.I18nKey::UsersDirectoryStatLikes)),
          directory_tab(order_path + frame.t_key(@gen.I18nKey::UsersDirectoryStatPosts), frame.t_key(@gen.I18nKey::UsersDirectoryTabMostPosts), order == frame.t_key(@gen.I18nKey::UsersDirectoryStatPosts)),
          directory_tab(order_path + "topics", frame.t_key(@gen.I18nKey::UsersDirectoryTabMostTopics), order == "topics"),
          directory_tab(order_path + "solutions", frame.t_key(@gen.I18nKey::UsersDirectoryTabMostSolutions), order == "solutions"),
        ], class="tabs", tab_class="tab", active_class="tab-active", attrs=[
          @view.attr_class("directory-tabs"),
          @view.attr("aria-label", frame.t_key(@gen.I18nKey::UsersDirectoryFilterOrder)),
        ]),
      ], attrs=[@view.attr_class("directory-filter-group")]),
    ], attrs=[@view.attr_class("directory-filters")]),
    @view.div(cards, attrs=[@view.attr_class("directory-grid")]),
  ]
  page(frame, frame.t_key(@gen.I18nKey::UsersDirectoryTitle), body)
}
