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
      "Username or email",
      [ui_input(name="identity", value=identity, attrs=[@view.attr("required", "")])],
      name="identity",
    ),
    ui_field(
      "Password",
      [ui_input(name="password", input_type="password", attrs=[@view.attr("required", "")])],
      name="password",
    ),
    ui_button(frame.t("auth.login_button"), attrs=[@view.attr("type", "submit")]),
  ]
  let content : Array[@view.VNode] = []
  if failed {
    content.push(
      ui_alert(
        [@view.text("That username or password is not right.")],
        title=Some("Sign in failed"),
        variant="danger",
      ),
    )
  }
  content.push(@view.form_with_csrf(safe_url("/login"), frame.csrf_token, form))
  let card = ui_card([
    ui_card_header(
      frame.t("auth.login_title"),
      description=Some("Sign in to join the conversation."),
    ),
    ui_card_content(content),
    ui_card_footer([
      @view.span([@view.text("No account yet? ")]),
      ui_link_button(frame.t("nav.signup"), "/signup", variant="link"),
      @view.span([@view.text(" · ")]),
      ui_link_button("Forgot password?", "/forgot-password", variant="link"),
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
      @view.text("Accounts are free. Pick a username, an email and a password."),
    ], attrs=[@view.attr_class("page-description")]),
    @view.form_with_csrf(safe_url("/users"), frame.csrf_token, [
      @view.text_field(
        "username",
        label=Some("Username"),
        value=values.username,
        errors~,
        required=true,
      ),
      @view.text_field(
        "name",
        label=Some("Full name (optional)"),
        value=values.name,
        errors~,
      ),
      @view.text_field(
        "email",
        label=Some("Email"),
        value=values.email,
        errors~,
        required=true,
        attrs=[@view.attr("type", "email")],
      ),
      @view.text_field(
        "password",
        label=Some("Password (at least 8 characters)"),
        errors~,
        attrs=[@view.attr("type", "password")],
      ),
      @view.text_field(
        "invite",
        label=Some("Invite code (optional)"),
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
          @view.a(safe_url("/preferences"), [@view.text("Preferences")], attrs=[
            @view.attr_class("button"),
          ]),
        ]
      } else {
        let path = "/u/" + user.username + "/mute"
        [
          @view.form_with_csrf(safe_url(path), frame.csrf_token, [
            @view.button([
              @view.icon(name="bell", size=16L),
              @view.text(if muted { "Unmute" } else { "Mute" }),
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
                [("spam", "Spam"), ("inappropriate", "Inappropriate")],
                label=Some("Flag member"),
              ),
              @view.button([@view.text("Flag")], attrs=[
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
          @view.span([@view.text("admin")], attrs=[@view.attr_class("topic-flag")])
        } else if user.moderator {
          @view.span([@view.text("moderator")], attrs=[@view.attr_class("topic-flag")])
        } else {
          @view.VNode::Empty
        },
        @view.span([@view.text(" · joined " + time_ago_long(frame.now(), user.created_at))]),
        @view.span([@view.text(" · seen " + time_ago_long(frame.now(), user.last_seen_at))]),
        @view.a(safe_url("/u?order=likes&period=all"), [
          @view.span([@view.text(trust_level_badge(progress.level))], attrs=[
            @view.attr_class("trust-pill"),
            @view.attr("title", trust_level_name(progress.level)),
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
    about.push(@view.p([@view.text("Location: " + user.location)], attrs=[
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
    stat("topics", user.topic_count),
    stat("posts", user.post_count),
    stat("likes given", user.likes_given),
    stat("likes received", user.likes_received),
  ]
  let topics : Array[@view.VNode] = [
    @view.h2([@view.text("Recent topics")]),
  ]
  if activity.topics.is_empty() {
    topics.push(@view.p([@view.text("No topics started yet.")], attrs=[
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
    @view.h2([@view.text("Recent replies")]),
  ]
  if activity.posts.is_empty() {
    posts.push(@view.p([@view.text("No replies yet.")], attrs=[
      @view.attr_class("empty-state"),
    ]))
  }
  for post in activity.posts {
    let title = activity.topic_titles.get(post.topic_id).unwrap_or("a deleted topic")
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
      @view.h3([@view.text("Trust")]),
      @view.div(trust_progress_nodes(progress), attrs=[
        @view.attr_class("trust-panel"),
      ]),
    ], attrs=[@view.attr_class("profile-section")]),
  ]
  if !member_bits.is_empty() {
    content.push(
      @view.div([
        @view.h3([@view.text("Groups")]),
        @view.div(member_bits, attrs=[@view.attr_class("directory-groups")]),
      ], attrs=[@view.attr_class("profile-section")]),
    )
  }
  if !badge_bits.is_empty() {
    content.push(
      @view.div([
        @view.h3([@view.text("Badges")]),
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
      @view.h1([@view.text("Preferences")]),
      @view.a(safe_url("/preferences/notifications"), [
        @view.text("Notification settings"),
      ], attrs=[@view.attr_class("muted-link")]),
    ], attrs=[@view.attr_class("page-header")]),
    @view.form_with_csrf(safe_url("/preferences"), frame.csrf_token, [
      @view.text_field("name", label=Some("Full name"), value=values.name, errors~),
      @view.textarea_field(
        "bio",
        label=Some("Bio (Markdown)"),
        value=values.bio,
        errors~,
      ),
      @view.text_field(
        "location",
        label=Some("Location"),
        value=values.location,
        errors~,
      ),
      @view.text_field("website", label=Some("Website"), value=values.website, errors~),
      @view.button([@view.text("Save")], attrs=[
        @view.attr("type", "submit"),
        @view.attr_class("button button-primary"),
      ]),
    ], http_method="patch", attrs=[@view.attr_class("stacked")]),
  ]
  page(frame, "Preferences", content)
}

///|
pub fn forgot_password_page(
  frame : Frame,
  notice : String?,
  error : String,
) -> @view.VNode {
  let form : Array[@view.VNode] = [
    ui_field(
      "Email",
      [
        ui_input(
          name="email",
          input_type="email",
          attrs=[@view.attr("required", "")],
        ),
      ],
      name="email",
    ),
    ui_button("Send reset link", attrs=[@view.attr("type", "submit")]),
  ]
  let content : Array[@view.VNode] = []
  match notice {
    Some(text) =>
      content.push(
        ui_alert(
          [@view.text(text)],
          title=Some("Check your inbox"),
          variant="info",
        ),
      )
    None => ()
  }
  if !error.is_empty() {
    content.push(
      ui_alert([@view.text(error)], title=Some("Try again"), variant="danger"),
    )
  }
  content.push(
    @view.form_with_csrf(safe_url("/forgot-password"), frame.csrf_token, form),
  )
  let card = ui_card([
    ui_card_header(
      "Reset your password",
      description=Some("We will email you a link valid for one hour."),
    ),
    ui_card_content(content),
    ui_card_footer([
      ui_link_button("Back to sign in", "/login", variant="link"),
    ]),
  ])
  page(frame, "Reset your password", [card])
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
      ui_alert([@view.text(error)], title=Some("Cannot save"), variant="danger"),
    )
  }
  content.push(
    @view.form_with_csrf(
      safe_url("/reset-password/" + token),
      frame.csrf_token,
      [
        ui_field(
          "New password",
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
        ui_button("Save password", attrs=[@view.attr("type", "submit")]),
      ],
    ),
  )
  let card = ui_card([
    ui_card_header(
      "Choose a new password",
      description=Some("Use at least eight characters."),
    ),
    ui_card_content(content),
  ])
  page(frame, "Choose a new password", [card])
}
