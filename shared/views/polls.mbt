//! Discourse-style poll card views rendered below post bodies.

///|
fn poll_option_row(
  poll : PollView,
  option : PollOptionView,
  can_vote : Bool,
) -> @view.VNode {
  let bar = @view.div([
    @view.div([], attrs=[
      @view.attr_class("poll-option-fill"),
      @view.attr("style", "width: " + option.percentage.to_string() + "%"),
    ]),
  ], attrs=[@view.attr_class("poll-option-bar")])
  let input_node = if can_vote {
    let input_type = if poll.poll_type == "multiple" { "checkbox" } else { "radio" }
    let attrs : Array[@view.Attr] = [
      @view.attr("type", input_type),
      @view.attr("name", "option_id"),
      @view.attr("value", option.id.to_string()),
      @view.attr_class("poll-option-input"),
    ]
    if option.voted_by_me {
      attrs.push(@view.attr("checked", "checked"))
    }
    @view.input(attrs~)
  } else {
    @view.VNode::Empty
  }
  let head = @view.div([
    @view.label([
      input_node,
      @view.span([@view.text(option.label)], attrs=[@view.attr_class("poll-option-text")]),
    ], attrs=[@view.attr_class("poll-option-label")]),
    @view.span([
      @view.text(option.votes_count.to_string() + " · " + option.percentage.to_string() + "%"),
    ], attrs=[@view.attr_class("poll-option-stat")]),
  ], attrs=[@view.attr_class("poll-option-head")])
  @view.div([head, bar], attrs=[
    @view.attr_class(
      if option.voted_by_me { "poll-option poll-option-voted" } else { "poll-option" },
    ),
  ])
}

///|
fn render_poll_card(frame : Frame, poll : PollView) -> @view.VNode {
  let is_open = poll.status == "open"
  let can_vote = is_open && frame.viewer is Some(_)
  let heading = if poll.name.is_empty() || poll.name == "poll" {
    frame.t_key(@gen.I18nKey::TopicsPollTitle)
  } else {
    frame.t_key(@gen.I18nKey::TopicsPollTitle) + " · " + poll.name
  }
  let voters_text = if poll.total_voters == 1L {
    "1" + frame.t_key(@gen.I18nKey::TopicsPollVoterSingularSuffix)
  } else {
    poll.total_voters.to_string() + frame.t_key(@gen.I18nKey::TopicsPollVotersSuffix)
  }
  let badges : Array[@view.VNode] = [
    ui_badge(
      if is_open {
        frame.t_key(@gen.I18nKey::TopicsPollOpenBadge)
      } else {
        frame.t_key(@gen.I18nKey::TopicsPollClosedBadge)
      },
      attrs=[
        @view.attr_class(if is_open { "poll-status-badge poll-open" } else { "poll-status-badge poll-closed" }),
      ],
    ),
    ui_badge(
      if poll.public_voters {
        frame.t_key(@gen.I18nKey::TopicsPollPublicVoters)
      } else {
        frame.t_key(@gen.I18nKey::TopicsPollAnonymousVoters)
      },
      attrs=[@view.attr_class("poll-visibility-badge")],
    ),
  ]
  if is_open && poll.closes_at > 0L {
    badges.push(
      ui_badge(frame.t_key(@gen.I18nKey::TopicsPollClosesNotice), attrs=[
        @view.attr_class("poll-schedule-badge"),
      ]),
    )
  }
  badges.push(ui_badge(voters_text, attrs=[@view.attr_class("poll-voters-badge")]))
  let header = @view.div([
    @view.strong([@view.text(heading)], attrs=[@view.attr_class("poll-card-title")]),
    @view.div(badges, attrs=[@view.attr_class("poll-card-badges")]),
  ], attrs=[@view.attr_class("poll-card-head")])

  let options_nodes : Array[@view.VNode] = []
  for option in poll.options {
    options_nodes.push(poll_option_row(poll, option, can_vote))
  }
  let body_nodes : Array[@view.VNode] = []
  if can_vote {
    let form_children : Array[@view.VNode] = [
      @view.div(options_nodes, attrs=[@view.attr_class("poll-options-list")]),
    ]
    if poll.poll_type == "multiple" {
      let hint = frame.i18n.t_args(
        @gen.I18nKey::TopicsPollMinMaxHint.key(),
        Map([
          ("min", poll.min_choices.to_string()),
          ("max", poll.max_choices.to_string()),
        ]),
      )
      form_children.push(@view.p([@view.text(hint)], attrs=[@view.attr_class("poll-hint")]))
    }
    let btn_label = if poll.user_voted {
      frame.t_key(@gen.I18nKey::TopicsPollChangeVote)
    } else {
      frame.t_key(@gen.I18nKey::TopicsPollVote)
    }
    form_children.push(
      @view.div([
        ui_button(btn_label, attrs=[
          @view.attr("type", "submit"),
          @view.attr_class("button button-primary poll-vote-btn"),
        ]),
      ], attrs=[@view.attr_class("poll-form-actions")]),
    )
    body_nodes.push(
      @view.form_with_csrf(
        safe_url("/polls/" + poll.id.to_string() + "/vote"),
        frame.csrf_token,
        form_children,
        attrs=[@view.attr_class("poll-vote-form")],
      ),
    )
  } else {
    body_nodes.push(@view.div(options_nodes, attrs=[@view.attr_class("poll-options-list")]))
  }

  let footer : Array[@view.VNode] = []
  if poll.public_voters && !poll.voters.is_empty() {
    let names : Array[String] = []
    for name in poll.voters {
      names.push("@" + name)
    }
    footer.push(
      @view.div([
        @view.span([
          @view.text(frame.t_key(@gen.I18nKey::TopicsPollVotersLabel) + names.join(", ")),
        ], attrs=[@view.attr_class("poll-public-list")]),
      ], attrs=[@view.attr_class("poll-voters-list")]),
    )
  }
  if poll.can_manage {
    footer.push(
      @view.form_with_csrf(
        safe_url("/polls/" + poll.id.to_string() + "/toggle"),
        frame.csrf_token,
        [
          ui_button(
            if is_open {
              frame.t_key(@gen.I18nKey::TopicsPollCloseBtn)
            } else {
              frame.t_key(@gen.I18nKey::TopicsPollReopenBtn)
            },
            attrs=[
              @view.attr("type", "submit"),
              @view.attr_class("action-button poll-toggle-btn"),
            ],
          ),
        ],
        attrs=[@view.attr_class("inline-form poll-toggle-form")],
      ),
    )
  }
  let card_nodes : Array[@view.VNode] = [header]
  for node in body_nodes {
    card_nodes.push(node)
  }
  if !footer.is_empty() {
    card_nodes.push(@view.div(footer, attrs=[@view.attr_class("poll-card-footer")]))
  }
  @view.div(card_nodes, attrs=[
    @view.attr_class("poll-card"),
    @view.attr("data-poll-id", poll.id.to_string()),
  ])
}

///|
pub fn post_polls_section(frame : Frame, polls : Array[PollView]) -> @view.VNode {
  if polls.is_empty() {
    return @view.VNode::Empty
  }
  let cards : Array[@view.VNode] = []
  for poll in polls {
    cards.push(render_poll_card(frame, poll))
  }
  @view.div(cards, attrs=[@view.attr_class("post-polls")])
}
