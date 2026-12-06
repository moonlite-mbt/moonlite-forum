//! The member directory and the hover profile card payload.

///|
pub fn directory_cutoff(period : String, now_micros : Int64) -> Int64 {
  match period {
    "weekly" => now_micros - 7L * 86400000000L
    "monthly" => now_micros - 30L * 86400000000L
    "quarterly" => now_micros - 90L * 86400000000L
    _ => 0L
  }
}

///|
fn directory_card(
  _frame : @views.Frame,
  user : @model.User,
  progress : @views.TrustProgress,
  groups : Array[@model.Group],
  badges : Array[@model.Badge],
) -> @view.VNode {
  let chips : Array[@view.VNode] = []
  for badge in badges {
    chips.push(@views.badge_chip(badge))
  }
  let group_bits : Array[@view.VNode] = []
  for group in groups {
    group_bits.push(
      @view.a(@views.safe_url("/g/" + group.slug), [@view.text(group.name)], attrs=[
        @view.attr_class("group-chip"),
      ]),
    )
  }
  @view.article([
    @view.div([
      @views.avatar(user, size="lg"),
      @view.div([
        @view.a(@views.safe_url("/u/" + user.username), [@view.text(user.name)], attrs=[
          @view.attr("data-user-card", user.username),
          @view.attr_class("directory-name"),
        ]),
        @view.span([@view.text("@" + user.username)], attrs=[
          @view.attr_class("member-handle"),
        ]),
      ], attrs=[@view.attr_class("directory-identity")]),
      @view.span([@view.text(@views.trust_level_badge(progress.level))], attrs=[
        @view.attr_class("trust-pill"),
        @view.attr("title", @views.trust_level_name(progress.level)),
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
  @view.a(@views.safe_url(path), [@view.text(label)], attrs=[
    @view.attr_class(if active { "tab tab-active" } else { "tab" }),
  ])
}

///|
pub fn directory_page(
  frame : @views.Frame,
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
  @views.page(frame, "Members", body)
}

///|
pub fn directory_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let period = ctx.query_param("period").unwrap_or("all")
    let order = ctx.query_param("order").unwrap_or("posts")
    let conditions : Array[@record.Condition] = []
    let cutoff = directory_cutoff(period, state.now_micros())
    if cutoff > 0L {
      conditions.push(@record.where_gte("last_seen_at", @record.Int64(cutoff)))
    }
    let order_field = match order {
      "likes" => "likes_received"
      "topics" => "topic_count"
      _ => "post_count"
    }
    let users = state.repo().all(
      @model.user_model(),
      conditions~,
      order=Some(order_field),
      direction=@record.Desc,
      limit=Some(60),
    )
    let repo = state.repo()
    let group_loaded = repo.preload_many_to_many(users, @model.user_groups())
    let badge_loaded = repo.preload_many_to_many(users, @model.user_badges_many())
    let groups : Map[Int64, Array[@model.Group]] = Map([])
    let badges : Map[Int64, Array[@model.Badge]] = Map([])
    for user in users {
      groups[user.id] = group_loaded.get(user)
      badges[user.id] = badge_loaded.get(user)
    }
    let frame = frame_for(state, ctx, viewer)
    ctx.html_ok(directory_page(frame, users, groups, badges, period, order))
  }
}

///|
pub fn user_card_json(
  state : AppState,
  user : @model.User,
  groups : Array[@model.Group],
  badges : Array[@model.Badge],
) -> Json {
  let progress = trust_progress(user, state.now_micros())
  let group_items : Array[Json] = []
  for group in groups {
    group_items.push(Json::string(group.name))
  }
  let badge_items : Array[Json] = []
  for badge in badges {
    badge_items.push(Json::string(badge.name))
  }
  Json::object(Map([
    ("id", Json::number(user.id.to_double())),
    ("username", Json::string(user.username)),
    ("name", Json::string(user.name)),
    ("bio", Json::string(user.bio)),
    ("location", Json::string(user.location)),
    ("website", Json::string(user.website)),
    ("admin", Json::boolean(user.admin)),
    ("moderator", Json::boolean(user.moderator)),
    ("trust_level", Json::number(progress.level.to_double())),
    ("trust_name", Json::string(@views.trust_level_name(progress.level))),
    ("topic_count", Json::number(user.topic_count.to_double())),
    ("post_count", Json::number(user.post_count.to_double())),
    ("likes_received", Json::number(user.likes_received.to_double())),
    (
      "joined_at",
      Json::string(@core.format_utc_timestamp(user.created_at)),
    ),
    ("groups", Json::array(group_items)),
    ("badges", Json::array(badge_items)),
  ]))
}

///|
pub fn user_card_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let username = ctx.param_required("username")
    let user = match user_by_username(state, username) {
      Some(value) => value
      None => raise @controller.NotFound(resource="user")
    }
    let groups = groups_for_user(state, user)
    let badges = badges_for_user(state, user)
    ctx.json_response(@http.Status::ok(), user_card_json(state, user, groups, badges))
  }
}
