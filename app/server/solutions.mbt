//! Accepted answers (Discourse Solved) for topic posts.

///|
pub async fn can_accept_solution(
  state : AppState,
  viewer : @gen.User?,
  topic : @gen.Topic,
) -> Bool {
  match viewer {
    None => false
    Some(user) =>
      if topic.archetype == "private_message" || topic.archived {
        false
      } else if user.id == topic.user_id || user.admin || user.moderator {
        true
      } else {
        can_moderate_category(state, Some(user), topic.category_id)
      }
  }
}

///|
pub async fn recount_user_solutions(
  state : AppState,
  user_id : Int64,
) -> Unit {
  if user_id <= 0L {
    return
  }
  ignore(
    state.repo().execute(
      "UPDATE users SET solutions_count = (SELECT COUNT(*) FROM topics JOIN posts ON posts.id = topics.accepted_post_id WHERE posts.user_id = users.id AND topics.deleted = FALSE AND posts.deleted = FALSE) WHERE id = ?",
      [@record.Int64(user_id)],
    ) catch {
      _ => @record.ExecResult::new(0)
    },
  )
}

///|
pub async fn ensure_and_grant_badge(
  state : AppState,
  user_id : Int64,
  slug : String,
  name : String,
  description : String,
  icon : String,
  color : String,
  badge_type : Int64,
) -> Bool raise @record.DbError {
  if badge_by_slug(state, slug) is None {
    ignore(
      state.repo().insert(
        @gen.badge_model(),
        {
          id: 0L,
          name,
          slug,
          description,
          icon,
          color,
          badge_type,
          created_at: state.now_micros(),
        },
      ) catch {
        _ => None
      },
    )
  }
  grant_badge(state, user_id, slug)
}

///|
pub async fn load_accepted_solution(
  state : AppState,
  topic : @gen.Topic,
) -> @views.AcceptedSolutionView? {
  if topic.accepted_post_id <= 0L {
    return None
  }
  let found = state.repo().find(@gen.post_model(), topic.accepted_post_id) catch {
    _ => None
  }
  let post = match found {
    Some(value) =>
      if value.deleted || value.topic_id != topic.id || value.post_type == 4L {
        return None
      } else {
        value
      }
    None => return None
  }
  let author = match (state.repo().find(@gen.user_model(), post.user_id) catch { _ => None }) {
    Some(user) => user
    None => placeholder_user(post.user_id, "deleted")
  }
  Some({
    post_id: post.id,
    post_number: post.post_number,
    author: view_author(author),
    excerpt: @core.truncate(@markdown.plain_text(post.raw), 220),
    created_at: post.created_at,
  })
}

///|
pub fn accept_solution_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let topic = require_topic(state, ctx)
    ensure_can_view_topic(state, Some(user), topic)
    if !can_accept_solution(state, Some(user), topic) {
      raise @controller.Forbidden(
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCannotAcceptSolution),
      )
    }
    let post = require_post(state, ctx)
    if post.topic_id != topic.id || post.post_type == 4L {
      raise @controller.InvalidParam(
        field="post_id",
        message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorSolutionInvalidPost),
      )
    }
    let mut previous_author = 0L
    if topic.accepted_post_id > 0L && topic.accepted_post_id != post.id {
      match (state.repo().find(@gen.post_model(), topic.accepted_post_id) catch { _ => None }) {
        Some(old_post) => previous_author = old_post.user_id
        None => ()
      }
    }
    ignore(
      state.repo().execute(
        "UPDATE topics SET accepted_post_id = ?, updated_at = ? WHERE id = ?",
        [
          @record.Int64(post.id),
          @record.TimestampUtc(state.now_micros()),
          @record.Int64(topic.id),
        ],
      ),
    )
    recount_user_solutions(state, post.user_id)
    if previous_author > 0L && previous_author != post.user_id {
      recount_user_solutions(state, previous_author)
    }
    if user.id != topic.user_id {
      log_staff(
        state,
        user,
        "accept_solution",
        "post",
        post.id,
        "topic " + topic.id.to_string(),
      )
    }
    if post.user_id != user.id {
      notify(state, post.user_id, "solved", topic.id, post.id, user.id) catch {
        _ => ()
      }
    }
    match (state.repo().find(@gen.user_model(), post.user_id) catch { _ => None }) {
      Some(solver) => {
        if solver.solutions_count >= 1L {
          ignore(
            ensure_and_grant_badge(
              state,
              solver.id,
              "first_solution",
              "First Solution",
              "Had a reply marked as an accepted solution.",
              "check",
              "25AA55",
              3L,
            ) catch {
              _ => false
            },
          )
        }
        if solver.solutions_count >= 5L {
          ignore(
            ensure_and_grant_badge(
              state,
              solver.id,
              "problem_solver",
              "Problem Solver",
              "Had five replies marked as accepted solutions.",
              "award",
              "A1A1AA",
              2L,
            ) catch {
              _ => false
            },
          )
        }
      }
      None => ()
    }
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashSolutionMarked))
    ctx.redirect_to(topic_path(topic) + "#" + @views.post_anchor(post.post_number))
  }
}

///|
pub fn unaccept_solution_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let topic = require_topic(state, ctx)
    ensure_can_view_topic(state, Some(user), topic)
    if !can_accept_solution(state, Some(user), topic) {
      raise @controller.Forbidden(
        t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCannotAcceptSolution),
      )
    }
    let post = require_post(state, ctx)
    if post.topic_id != topic.id {
      raise @controller.NotFound(resource="post")
    }
    ignore(
      state.repo().execute(
        "UPDATE topics SET accepted_post_id = 0, updated_at = ? WHERE id = ? AND accepted_post_id = ?",
        [
          @record.TimestampUtc(state.now_micros()),
          @record.Int64(topic.id),
          @record.Int64(post.id),
        ],
      ),
    )
    recount_user_solutions(state, post.user_id)
    if user.id != topic.user_id {
      log_staff(
        state,
        user,
        "unaccept_solution",
        "post",
        post.id,
        "topic " + topic.id.to_string(),
      )
    }
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashSolutionUnmarked))
    ctx.redirect_to(topic_path(topic) + "#" + @views.post_anchor(post.post_number))
  }
}
