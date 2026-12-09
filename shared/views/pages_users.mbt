//! Authentication forms and profile pages.

///|
pub(all) struct SignupValues {
  username : String
  email : String
  name : String
  invite : String
}

///|
pub fn login_page(
  frame : Frame,
  identity : String,
  next : String,
  failed : Bool,
) -> @view.VNode {
  let form : Array[@view.VNode] = [
    @view.input(attrs=[
      @view.attr("type", "hidden"),
      @view.attr("name", "next"),
      @view.attr("value", next),
    ]),
    ui_field(
      frame.t("users.login.identity"),
      [ui_input(name="identity", value=identity, attrs=[@view.attr("required", "")])],
      name="identity",
    ),
    ui_field(
      frame.t("users.login.password"),
      [ui_input(name="password", input_type="password", attrs=[@view.attr("required", "")])],
      name="password",
    ),
    ui_button(frame.t("auth.login_button"), attrs=[@view.attr("type", "submit")]),
  ]
  let content : Array[@view.VNode] = []
  if failed {
    content.push(
      ui_alert(
        [@view.text(frame.t("users.login.failed_message"))],
        title=Some(frame.t("users.login.failed_title")),
        variant="danger",
      ),
    )
  }
  content.push(@view.form_with_csrf(safe_url("/login"), frame.csrf_token, form))
  let card = ui_card([
    ui_card_header(
      frame.t("auth.login_title"),
      description=Some(frame.t("users.login.description")),
    ),
    ui_card_content(content),
    ui_card_footer([
      @view.span([@view.text(frame.t("users.login.no_account"))]),
      ui_link_button(frame.t("nav.signup"), "/signup", variant="link"),
      @view.span([@view.text(" · ")]),
      ui_link_button(frame.t("users.login.forgot_password"), "/forgot-password", variant="link"),
    ]),
  ])
  page(frame, frame.t("auth.login_title"), [card])
}

///|
pub fn signup_page(
  frame : Frame,
  values : SignupValues,
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let content : Array[@view.VNode] = [
    @view.h1([@view.text(frame.t("auth.signup_title"))]),
    @view.p([
      @view.text(frame.t("users.signup.description")),
    ], attrs=[@view.attr_class("page-description")]),
    @view.form_with_csrf(safe_url("/users"), frame.csrf_token, [
      @view.text_field(
        "username",
        label=Some(frame.t("users.signup.username")),
        value=values.username,
        errors~,
        required=true,
      ),
      @view.text_field(
        "name",
        label=Some(frame.t("users.signup.full_name_optional")),
        value=values.name,
        errors~,
      ),
      @view.text_field(
        "email",
        label=Some(frame.t("users.signup.email")),
        value=values.email,
        errors~,
        required=true,
        attrs=[@view.attr("type", "email")],
      ),
      @view.text_field(
        "password",
        label=Some(frame.t("users.signup.password_hint")),
        errors~,
        attrs=[@view.attr("type", "password")],
      ),
      @view.text_field(
        "invite",
        label=Some(frame.t("users.signup.invite_code")),
        value=values.invite,
        errors~,
      ),
      @view.button([@view.text(frame.t("auth.signup_button"))], attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary"),
      ]),
    ], attrs=[@view.attr_class("stacked auth-form")]),
  ]
  page(frame, frame.t("auth.signup_title"), content)
}

///|
pub(all) struct ProfileActivity {
  topics : Array[TopicView]
  posts : Array[PostRowView]
  topic_titles : Map[Int64, String]
  topics_by_id : Map[Int64, TopicView]
}

///|
fn stat(label : String, value : Int64) -> @view.VNode {
  @view.div([
    @view.div([@view.text(value.to_string())], attrs=[
      @view.attr_class("stat-value"),
    ]),
    @view.div([@view.text(label)], attrs=[@view.attr_class("stat-label")]),
  ], attrs=[@view.attr_class("stat")])
}

///|
fn profile_actions(
  frame : Frame,
  user : AuthorView,
  muted : Bool,
) -> Array[@view.VNode] {
  match frame.viewer {
    None => []
    Some(viewer) =>
      if viewer.id == user.id {
        [
          @view.a(safe_url("/preferences"), [@view.text(frame.t("users.profile.preferences"))], attrs=[
            @view.attr_class("button"),
          ]),
        ]
      } else {
        let path = "/u/" + user.username + "/mute"
        [
          @view.form_with_csrf(safe_url(path), frame.csrf_token, [
            @view.button([
              @view.icon(name="bell", size=16L),
              @view.text(if muted { frame.t("users.profile.unmute") } else { frame.t("users.profile.mute") }),
            ], attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("button muted-button"),
            ]),
          ], http_method=if muted { "delete" } else { "post" }, attrs=[
            @view.attr_class("inline-form"),
          ]),
          @view.form_with_csrf(
            safe_url("/u/" + user.username + "/flag"),
            frame.csrf_token,
            [
              @view.select_field(
                "reason",
                [("spam", frame.t("users.profile.flag_spam")), ("inappropriate", frame.t("users.profile.flag_inappropriate"))],
                label=Some(frame.t("users.profile.flag_member")),
              ),
              @view.button([@view.text(frame.t("users.profile.flag"))], attrs=[
                @view.attr("type", "submit"),
                @view.attr_class("action-button"),
              ]),
            ],
            attrs=[@view.attr_class("inline-form profile-flag-form")],
          ),
        ]
      }
  }
}

///|
pub fn profile_page(
  frame : Frame,
  user : AuthorView,
  activity : ProfileActivity,
  groups : Array[GroupView],
  badges : Array[BadgeView],
  progress : TrustProgress,
  muted~ : Bool = false,
) -> @view.VNode {
  let header : Array[@view.VNode] = [
    avatar(user, size="lg"),
    @view.div([
      @view.h1([@view.text(user.name)]),
      @view.div([
        @view.text("@" + user.username),
        if user.admin {
          @view.span([@view.text(frame.t("users.profile.admin"))], attrs=[@view.attr_class("topic-flag")])
        } else if user.moderator {
          @view.span([@view.text(frame.t("users.profile.moderator"))], attrs=[@view.attr_class("topic-flag")])
        } else {
          @view.VNode::Empty
        },
        @view.span([@view.text(frame.t("users.profile.joined") + time_ago_long(frame.now(), user.created_at))]),
        @view.span([@view.text(frame.t("users.profile.seen") + time_ago_long(frame.now(), user.last_seen_at))]),
        @view.a(safe_url("/u?order=likes&period=all"), [
          @view.span([@view.text(trust_level_badge(progress.level))], attrs=[
            @view.attr_class("trust-pill"),
            @view.attr("title", trust_level_name(progress.level, i18n=Some(frame.i18n))),
          ]),
        ]),
      ], attrs=[@view.attr_class("profile-handle")]),
    ], attrs=[@view.attr_class("profile-main")]),
  ]
  for node in profile_actions(frame, user, muted) {
    header.push(node)
  }
  let about : Array[@view.VNode] = []
  if !user.bio.is_empty() {
    about.push(@view.div([@view.raw(@markdown.to_html(user.bio))], attrs=[
      @view.attr_class("profile-bio"),
    ]))
  }
  if !user.location.is_empty() {
    about.push(@view.p([@view.text(frame.t("users.profile.location") + user.location)], attrs=[
      @view.attr_class("meta"),
    ]))
  }
  if !user.website.is_empty() {
    about.push(
      @view.p([
        @view.a(safe_url(user.website), [@view.text(user.website)], attrs=[
          @view.attr("rel", "nofollow noopener"),
        ]),
      ], attrs=[@view.attr_class("meta")]),
    )
  }
  let stats : Array[@view.VNode] = [
    stat(frame.t("users.profile.stat_topics"), user.topic_count),
    stat(frame.t("users.profile.stat_posts"), user.post_count),
    stat(frame.t("users.profile.stat_likes_given"), user.likes_given),
    stat(frame.t("users.profile.stat_likes_received"), user.likes_received),
  ]
  let topics : Array[@view.VNode] = [
    @view.h2([@view.text(frame.t("users.profile.recent_topics"))]),
  ]
  if activity.topics.is_empty() {
    topics.push(@view.p([@view.text(frame.t("users.profile.no_topics"))], attrs=[
      @view.attr_class("empty-state"),
    ]))
  }
  for topic in activity.topics {
    topics.push(
      @view.div([
        @view.a(safe_url(topic_path_view(topic)), [@view.text(topic.title)]),
        @view.span([@view.text(" · " + time_ago(frame.now(), topic.created_at))], attrs=[
          @view.attr_class("topic-age"),
        ]),
      ], attrs=[@view.attr_class("activity-row")]),
    )
  }
  let posts : Array[@view.VNode] = [
    @view.h2([@view.text(frame.t("users.profile.recent_replies"))]),
  ]
  if activity.posts.is_empty() {
    posts.push(@view.p([@view.text(frame.t("users.profile.no_replies"))], attrs=[
      @view.attr_class("empty-state"),
    ]))
  }
  for post in activity.posts {
    let title = activity.topic_titles.get(post.topic_id).unwrap_or(frame.t("users.profile.deleted_topic"))
    let href = match activity.topics_by_id.get(post.topic_id) {
      Some(topic) =>
        topic_path_view(topic) + "#" + post_anchor(post.post_number)
      None => "/latest"
    }
    posts.push(
      @view.div([
        @view.a(safe_url(href), [@view.text(title)]),
        @view.span([@view.text(" · " + time_ago(frame.now(), post.created_at))], attrs=[
          @view.attr_class("topic-age"),
        ]),
      ], attrs=[@view.attr_class("activity-row")]),
    )
  }
  let member_bits : Array[@view.VNode] = []
  for group in groups {
    member_bits.push(
      @view.a(safe_url("/g/" + group.slug), [@view.text(group.name)], attrs=[
        @view.attr_class("group-chip"),
      ]),
    )
  }
  let badge_bits : Array[@view.VNode] = []
  for badge in badges {
    badge_bits.push(badge_chip(badge))
  }
  let content : Array[@view.VNode] = [
    @view.div([
      @view.div(header, attrs=[@view.attr_class("profile-hero-inner")]),
    ], attrs=[@view.attr_class("profile-hero")]),
    @view.div(stats, attrs=[@view.attr_class("stats profile-stats")]),
    @view.div([
      @view.h3([@view.text(frame.t("users.profile.trust"))]),
      @view.div(trust_progress_nodes(progress, i18n=Some(frame.i18n)), attrs=[
        @view.attr_class("trust-panel"),
      ]),
    ], attrs=[@view.attr_class("profile-section")]),
  ]
  if !member_bits.is_empty() {
    content.push(
      @view.div([
        @view.h3([@view.text(frame.t("users.profile.groups"))]),
        @view.div(member_bits, attrs=[@view.attr_class("directory-groups")]),
      ], attrs=[@view.attr_class("profile-section")]),
    )
  }
  if !badge_bits.is_empty() {
    content.push(
      @view.div([
        @view.h3([@view.text(frame.t("users.profile.badges"))]),
        @view.div(badge_bits, attrs=[@view.attr_class("badge-faces")]),
      ], attrs=[@view.attr_class("profile-section")]),
    )
  }
  for node in about {
    content.push(node)
  }
  for node in topics {
    content.push(node)
  }
  for node in posts {
    content.push(node)
  }
  page(frame, user.username, content)
}

///|
pub(all) struct PreferenceValues {
  name : String
  bio : String
  location : String
  website : String
}

///|
pub fn preferences_page(
  frame : Frame,
  values : PreferenceValues,
  errors : Map[String, Array[String]],
) -> @view.VNode {
  let content : Array[@view.VNode] = [
    @view.div([
      @view.h1([@view.text(frame.t("users.profile.preferences"))]),
      @view.a(safe_url("/preferences/notifications"), [
        @view.text(frame.t("users.preferences.notification_settings")),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.form_with_csrf(safe_url("/preferences"), frame.csrf_token, [
      @view.text_field("name", label=Some(frame.t("users.preferences.full_name")), value=values.name, errors~),
      @view.textarea_field(
        "bio",
        label=Some(frame.t("users.preferences.bio")),
        value=values.bio,
        errors~,
      ),
      @view.text_field(
        "location",
        label=Some(frame.t("users.preferences.location")),
        value=values.location,
        errors~,
      ),
      @view.text_field("website", label=Some(frame.t("users.preferences.website")), value=values.website, errors~),
      @view.button([@view.text(frame.t("users.preferences.save"))], attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary"),
      ]),
    ], http_method="patch", attrs=[@view.attr_class("stacked")]),
  ]
  page(frame, frame.t("users.profile.preferences"), content)
}

///|
pub fn forgot_password_page(
  frame : Frame,
  notice : String?,
  error : String,
) -> @view.VNode {
  let form : Array[@view.VNode] = [
    ui_field(
      frame.t("users.signup.email"),
      [
        ui_input(
          name="email",
          input_type="email",
          attrs=[@view.attr("required", "")],
        ),
      ],
      name="email",
    ),
    ui_button(frame.t("users.forgot.send_link"), attrs=[@view.attr("type", "submit")]),
  ]
  let content : Array[@view.VNode] = []
  match notice {
    Some(text) =>
      content.push(
        ui_alert(
          [@view.text(text)],
          title=Some(frame.t("users.forgot.check_inbox")),
          variant="info",
        ),
      )
    None => ()
  }
  if !error.is_empty() {
    content.push(
      ui_alert([@view.text(error)], title=Some(frame.t("users.forgot.try_again")), variant="danger"),
    )
  }
  content.push(
    @view.form_with_csrf(safe_url("/forgot-password"), frame.csrf_token, form),
  )
  let card = ui_card([
    ui_card_header(
      frame.t("users.forgot.title"),
      description=Some(frame.t("users.forgot.description")),
    ),
    ui_card_content(content),
    ui_card_footer([
      ui_link_button(frame.t("users.forgot.back_to_sign_in"), "/login", variant="link"),
    ]),
  ])
  page(frame, frame.t("users.forgot.title"), [card])
}

///|
pub fn reset_password_page(
  frame : Frame,
  token : String,
  error : String,
) -> @view.VNode {
  let content : Array[@view.VNode] = []
  if !error.is_empty() {
    content.push(
      ui_alert([@view.text(error)], title=Some(frame.t("users.reset.cannot_save")), variant="danger"),
    )
  }
  content.push(
    @view.form_with_csrf(
      safe_url("/reset-password/" + token),
      frame.csrf_token,
      [
        ui_field(
          frame.t("users.reset.new_password"),
          [
            ui_input(
              name="password",
              input_type="password",
              attrs=[
                @view.attr("required", ""),
                @view.attr("minlength", "8"),
              ],
            ),
          ],
          name="password",
        ),
        ui_button(frame.t("users.reset.save_password"), attrs=[@view.attr("type", "submit")]),
      ],
    ),
  )
  let card = ui_card([
    ui_card_header(
      frame.t("users.reset.title"),
      description=Some(frame.t("users.reset.description")),
    ),
    ui_card_content(content),
  ])
  page(frame, frame.t("users.reset.title"), [card])
}
