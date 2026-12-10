//! Topic automation and collaborative posting: scheduled close timers, wiki
//! posts and staff whispers. Modelled on Discourse's topic timers, wiki posts
//! and whisper post type.

///|
/// Runs due timers. Called from the main listing and topic handlers so a
/// scheduled close fires the next time anyone visits the forum.
pub async fn process_due_timers(state : AppState) -> Unit {
  let repo = state.repo()
  let now = state.now_micros()
  let timers = repo.all(
    @gen.topic_timer_model(),
    conditions=[@record.where_lte("execute_at", @record.Int64(now))],
    order=Some("execute_at"),
    limit=Some(100),
  ) catch {
    _ => []
  }
  for timer in timers {
    if timer.timer_type == "close" {
      ignore(
        repo.execute(
          "UPDATE topics SET closed = TRUE WHERE id = ?",
          [@record.Int64(timer.topic_id)],
        ),
      )
      ignore(
        repo.execute(
          "INSERT INTO staff_logs (actor_id, action, target_type, target_id, details, created_at) VALUES (?, ?, 'topic', ?, ?, ?)",
          [
            @record.Int64(timer.user_id),
            @record.Text("timer_close"),
            @record.Int64(timer.topic_id),
            @record.Text("@close"),
            @record.TimestampUtc(now),
          ],
        ),
      )
    }
    ignore(repo.delete(@gen.topic_timer_model(), timer))
  }
  let due_bookmarks = repo.all(
    @gen.topic_user_model(),
    conditions=[
      @record.where_eq("bookmarked", @record.Bool(true)),
      @record.where_gt("bookmark_reminder_at", @record.Int64(0L)),
      @record.where_lte("bookmark_reminder_at", @record.Int64(now)),
      @record.where_eq("bookmark_reminder_sent", @record.Bool(false)),
    ],
    order=Some("bookmark_reminder_at"),
    limit=Some(100),
  ) catch {
    _ => []
  }
  for item in due_bookmarks {
    notify(state, item.user_id, "bookmark_reminder", item.topic_id, 0L, 0L) catch {
      _ => ()
    }
    ignore(
      repo.execute(
        "UPDATE topic_users SET bookmark_reminder_sent = TRUE, updated_at = ? WHERE id = ?",
        [@record.TimestampUtc(now), @record.Int64(item.id)],
      ) catch {
        _ => @record.ExecResult::new(0)
      },
    )
  }
  ignore(
    repo.execute(
      "UPDATE polls SET status = 'closed', updated_at = ? WHERE status = 'open' AND closes_at > 0 AND closes_at <= ?",
      [@record.TimestampUtc(now), @record.Int64(now)],
    ) catch {
      _ => @record.ExecResult::new(0)
    },
  )
}

///|
/// Returns the pending auto-close timer for a topic, if any.
pub async fn close_timer_for(
  state : AppState,
  topic_id : Int64,
) -> @gen.TopicTimer? {
  let rows = state.repo().all(
    @gen.topic_timer_model(),
    conditions=[
      @record.where_eq("topic_id", @record.Int64(topic_id)),
      @record.where_eq("timer_type", @record.Text("close")),
    ],
    limit=Some(1),
  ) catch {
    _ => []
  }
  match rows {
    [timer, ..] => Some(timer)
    [] => None
  }
}

///|
/// Staff action: schedule or cancel the automatic close of a topic.
pub fn timer_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let topic = require_topic(state, ctx)
    if !can_moderate_category(state, Some(user), topic.category_id) {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCanModerateOwnCategories))
    }
    let pairs = ctx.form_pairs()
    let action = form_text(pairs, "action")
    let repo = state.repo()
    let now = state.now_micros()

    let existing = repo.all(
      @gen.topic_timer_model(),
      conditions=[@record.where_eq("topic_id", @record.Int64(topic.id))],
    ) catch {
      _ => []
    }
    for timer in existing {
      ignore(repo.delete(@gen.topic_timer_model(), timer))
    }

    if action == "cancel" {
      log_staff(state, user, "timer_cancel", "topic", topic.id, "")
      ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashTimerCancelled))
      return ctx.redirect_to(topic_path(topic))
    }

    let hours = form_int(pairs, "hours").unwrap_or(0L)
    if hours < 1L || hours > 8760L {
      raise @controller.InvalidParam(
        field="hours",
        message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorTimerDuration),
      )
    }
    let execute_at = now + hours * 3600L * 1000000L
    ignore(
      repo.insert(
        @gen.topic_timer_model(),
        {
          id: 0L,
          topic_id: topic.id,
          user_id: user.id,
          timer_type: "close",
          execute_at,
          created_at: now,
        },
      ),
    )
    log_staff(state, user, "timer_schedule", "topic", topic.id, hours.to_string() + "h")
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashTimerScheduled))
    ctx.redirect_to(topic_path(topic))
  }
}

///|
/// Staff action: toggle the wiki flag on a post so any trusted member can
/// collaboratively edit its contents.
pub fn toggle_wiki_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let post = require_post(state, ctx)
    let topic = topic_of(state, post)
    if !can_moderate_category(state, Some(user), topic.category_id) {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCanModerateOwnCategories))
    }
    ignore(
      state.repo().execute(
        "UPDATE posts SET wiki = NOT wiki WHERE id = ?",
        [@record.Int64(post.id)],
      ),
    )
    log_staff(state, user, "toggle_wiki", "post", post.id, "")
    ctx.flash().notice(
      if post.wiki {
        t_req_key(ctx.request(), @gen.I18nKey::ServerFlashPostWikiOff)
      } else {
        t_req_key(ctx.request(), @gen.I18nKey::ServerFlashPostWikiOn)
      },
    )
    ctx.redirect_to(topic_path(topic) + "#" + @views.post_anchor(post.post_number))
  }
}
