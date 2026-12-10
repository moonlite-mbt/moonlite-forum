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
pub fn directory_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let period = ctx.query_param("period").unwrap_or("all")
    let order = ctx.query_param("order").unwrap_or("posts")
    let conditions : Array[@record.Condition] = []
    let cutoff = directory_cutoff(period, state.now_micros())
    if cutoff > 0L {
      conditions.push(@record.where_gte("last_seen_at", @record.TimestampUtc(cutoff)))
    }
    let order_field = match order {
      "likes" => "likes_received"
      "topics" => "topic_count"
      "solutions" => "solutions_count"
      _ => "post_count"
    }
    let users = state.repo().all(
      @gen.user_model(),
      conditions~,
      order=Some(order_field),
      direction=@record.Desc,
      limit=Some(60),
    )
    let repo = state.repo()
    let group_loaded = repo.preload_many_to_many(users, @model.user_groups())
    let badge_loaded = repo.preload_many_to_many(users, @model.user_badges_many())
    let groups : Map[Int64, Array[@gen.Group]] = Map([])
    let badges : Map[Int64, Array[@gen.Badge]] = Map([])
    for user in users {
      groups[user.id] = group_loaded.get(user)
      badges[user.id] = badge_loaded.get(user)
    }
    let frame = frame_for(state, ctx, viewer)
    ctx.html_ok(@views.directory_page(frame, view_authors(users), view_group_map(groups), view_badge_map(badges), period, order))
  }
}

///|
pub fn user_card_json(
  state : AppState,
  user : @gen.User,
  groups : Array[@gen.Group],
  badges : Array[@gen.Badge],
) -> Json {
  let progress = @views.trust_progress(view_author(user), state.now_micros())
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
    ("title", Json::string(user.title)),
    ("avatar_upload_id", Json::number(user.avatar_upload_id.to_double())),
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
