//! Post level actions: likes, edits, deletion and flags.

///|
pub async fn require_post(
  state : AppState,
  ctx : @controller.Context[AppState],
  name~ : String = "post_id",
) -> @gen.Post raise @controller.ControllerError {
  let id = match ctx.param(name) {
    Some(raw) =>
      match parse_int64(raw) {
        Some(value) => value
        None => raise @controller.InvalidParam(field=name, message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorNotAnId))
      }
    None => raise @controller.InvalidParam(field=name, message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorIsRequired))
  }
  let found = state.repo().find(@gen.post_model(), id) catch {
    err => raise @controller.Conflict(@record.DbError::message(err))
  }
  match found {
    Some(post) =>
      if post.deleted {
        raise @controller.NotFound(resource="post")
      } else {
        post
      }
    None => raise @controller.NotFound(resource="post")
  }
}

///|
pub async fn topic_of(
  state : AppState,
  post : @gen.Post,
) -> @gen.Topic raise @controller.ControllerError {
  let found = state.repo().find(@gen.topic_model(), post.topic_id) catch {
    err => raise @controller.Conflict(@record.DbError::message(err))
  }
  match found {
    Some(topic) => topic
    None => raise @controller.NotFound(resource="topic")
  }
}

///|
pub fn can_edit_post(
  viewer : @gen.User?,
  post : @gen.Post,
  min_wiki_trust~ : Int64 = 1L,
) -> Bool {
  match viewer {
    Some(user) =>
      user.id == post.user_id || user.admin || user.moderator ||
        (post.wiki && user.trust_level >= min_wiki_trust)
    None => false
  }
}

///|
fn can_flag_post(viewer : @gen.User?, post : @gen.Post) -> Bool {
  match viewer {
    Some(user) => user.id != post.user_id && post.post_number > 1L
    None => false
  }
}

///|
pub async fn load_post_view(
  state : AppState,
  viewer : @gen.User?,
  post : @gen.Post,
  topic : @gen.Topic,
) -> @views.PostView raise @record.DbError {
  let authors = state.repo().preload_belongs_to([post], @model.post_author())
  let likes = load_liked(state, viewer, [post])
  let author = match authors.get_one(post) {
    Some(value) => value
    None => placeholder_user(post.user_id, "deleted")
  }
  let reactions_map = load_post_reactions(state, viewer, [post])
  let polls_map = load_post_polls(state, viewer, [post])
  let can_accept = can_accept_solution(state, viewer, topic) catch { _ => false }
  let settings = load_site_settings(state)
  @views.PostView::{
    post: view_post(post),
    author: view_author(author),
    liked: likes.get(post.id).unwrap_or(false),
    can_edit: can_edit_post(viewer, post, min_wiki_trust=settings.min_trust_to_edit_wiki) && !topic.archived,
    can_flag: can_flag_post(viewer, post),
    is_accepted: topic.accepted_post_id == post.id,
    can_accept: can_accept && post.post_type != 4L,
    reactions: reactions_map.get(post.id).unwrap_or([]),
    polls: polls_map.get(post.id).unwrap_or([]),
    direct_reply_count: 0L,
    reply_to_author: "",
    reply_to_excerpt: "",
  }
}

///|
pub fn like_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let user = require_user(state, ctx.request())
    let post = require_post(state, ctx)
    let topic = topic_of(state, post)
    let repo = state.repo()
    let now = state.now_micros()
    let existing = repo.all(
      @gen.post_action_model(),
      conditions=[
        @record.where_eq("post_id", @record.Int64(post.id)),
        @record.where_eq("user_id", @record.Int64(user.id)),
        @record.where_eq("action_type", @record.Text("like")),
      ],
      limit=Some(1),
    )
    let liked_now = match existing {
      [action, ..] => {
        ignore(repo.delete(@gen.post_action_model(), action))
        ignore(
          repo.execute(
            "UPDATE posts SET like_count = CASE WHEN like_count > 0 THEN like_count - 1 ELSE 0 END WHERE id = ?",
            [@record.Int64(post.id)],
          ),
        )
        ignore(
          repo.execute(
            "UPDATE users SET likes_given = CASE WHEN likes_given > 0 THEN likes_given - 1 ELSE 0 END WHERE id = ?",
            [@record.Int64(user.id)],
          ),
        )
        ignore(
          repo.execute(
            "UPDATE users SET likes_received = CASE WHEN likes_received > 0 THEN likes_received - 1 ELSE 0 END WHERE id = ?",
            [@record.Int64(post.user_id)],
          ),
        )
        false
      }
      [] => {
        let action : @gen.PostAction = {
          id: 0L,
          post_id: post.id,
          user_id: user.id,
          action_type: "like",
          created_at: now,
        }
        ignore(repo.insert(@gen.post_action_model(), action) catch {
          _ => None
        })
        ignore(
          repo.execute("UPDATE posts SET like_count = like_count + 1 WHERE id = ?", [
            @record.Int64(post.id),
          ]),
        )
        ignore(
          repo.execute("UPDATE users SET likes_given = likes_given + 1 WHERE id = ?", [
            @record.Int64(user.id),
          ]),
        )
        ignore(
          repo.execute(
            "UPDATE users SET likes_received = likes_received + 1 WHERE id = ?",
            [@record.Int64(post.user_id)],
          ),
        )
        notify(state, post.user_id, "liked", topic.id, post.id, user.id) catch {
          _ => ()
        }
        let authors = repo.all(
          @gen.user_model(),
          conditions=[@record.where_eq("id", @record.Int64(post.user_id))],
          limit=Some(1),
        )
        for author in authors {
          if author.likes_received >= 10L {
            ignore(grant_badge(state, author.id, "appreciated") catch {
              _ => false
            })
          }
        }
        true
      }
    }
    ignore(
      repo.execute(
        "UPDATE topics SET like_count = (SELECT COUNT(*) FROM post_actions JOIN posts ON posts.id = post_actions.post_id WHERE posts.topic_id = topics.id AND post_actions.action_type = 'like') WHERE id = ?",
        [@record.Int64(topic.id)],
      ),
    )
    ignore(liked_now)
    ignore(viewer)
    ctx.flash().notice(if liked_now { t_req_key(ctx.request(), @gen.I18nKey::ServerFlashLiked) } else { t_req_key(ctx.request(), @gen.I18nKey::ServerFlashLikeRemoved) })
    ctx.redirect_to(topic_path(topic) + "#" + @views.post_anchor(post.post_number))
  }
}

///|
pub fn edit_post_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let post = require_post(state, ctx)
    let topic = topic_of(state, post)
    let settings = load_site_settings(state)
    if !can_edit_post(viewer, post, min_wiki_trust=settings.min_trust_to_edit_wiki) {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorEditPost))
    }
    let view = load_post_view(state, viewer, post, topic)
    let frame = frame_for(state, ctx, viewer)
    ctx.html_ok(@views.edit_post_page(frame, view_topic(topic), view, Map([])))
  }
}

///|
pub fn update_post_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let post = require_post(state, ctx)
    let topic = topic_of(state, post)
    let settings = load_site_settings(state)
    if !can_edit_post(viewer, post, min_wiki_trust=settings.min_trust_to_edit_wiki) {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorEditPost))
    }
    let pairs = ctx.form_pairs()
    let raw = form_text(pairs, "raw").trim().to_owned()
    let frame = frame_for(state, ctx, viewer)
    if raw.length() < 2 {
      let view = load_post_view(state, viewer, post, topic)
      return ctx.html(
        @http.Status::unprocessable_entity(),
        @views.edit_post_page(frame, view_topic(topic), view, @views.errors_map([("raw", "cannot be blank")])),
      )
    }
    let now = state.now_micros()
    let cooked = render_post_html(raw)
    let words = @markdown.word_count(raw).to_int64()
    let editor_id = match viewer {
      Some(user) => user.id
      None => post.user_id
    }
    ignore(
      state.repo().execute(
        "INSERT INTO post_revisions (post_id, user_id, raw, cooked, version, created_at) VALUES (?, ?, ?, ?, ?, ?)",
        [
          @record.Int64(post.id),
          @record.Int64(editor_id),
          @record.Text(post.raw),
          @record.Text(post.cooked),
          @record.Int64(post.version),
          @record.TimestampUtc(now),
        ],
      ),
    )
    ignore(
      state.repo().execute(
        "UPDATE posts SET raw = ?, cooked = ?, word_count = ?, version = version + 1, updated_at = ? WHERE id = ?",
        [
          @record.Text(raw),
          @record.Text(cooked),
          @record.Int64(words),
          @record.TimestampUtc(now),
          @record.Int64(post.id),
        ],
      ),
    )
    sync_post_polls(state, post.id, raw) catch { _ => () }
    if editor_id != topic.user_id {
      notify(state, topic.user_id, "edited", topic.id, post.id, editor_id) catch {
        _ => ()
      }
    }
    if post.post_number == 1L {
      let excerpt = @core.truncate(@markdown.plain_text(raw), 180)
      ignore(
        state.repo().execute(
          "UPDATE topics SET excerpt = ?, updated_at = ? WHERE id = ?",
          [
            @record.Text(excerpt),
            @record.TimestampUtc(now),
            @record.Int64(topic.id),
          ],
        ),
      )
    }
    if topic.archetype != "private_message" && post.post_type != 4L {
      dispatch_webhook_event(
        state,
        "post_updated",
        Json::object(
          Map([
            ("post_id", Json::number(post.id.to_double())),
            ("topic_id", Json::number(topic.id.to_double())),
            ("post_number", Json::number(post.post_number.to_double())),
            ("editor_id", Json::number(editor_id.to_double())),
          ]),
        ),
      )
    }
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashPostUpdated))
    ctx.redirect_to(topic_path(topic) + "#" + @views.post_anchor(post.post_number))
  }
}

///|
pub fn delete_post_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let post = require_post(state, ctx)
    let topic = topic_of(state, post)
    if !can_edit_post(viewer, post) {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorDeletePost))
    }
    let repo = state.repo()
    ignore(
      repo.execute("UPDATE posts SET deleted = TRUE WHERE id = ?", [
        @record.Int64(post.id),
      ]),
    )
    if post.post_number == 1L {
      ignore(
        repo.execute("UPDATE topics SET deleted = TRUE WHERE id = ?", [
          @record.Int64(topic.id),
        ]),
      )
      state.forum().recount() catch { _ => () }
      if topic.archetype != "private_message" {
        dispatch_webhook_event(
          state,
          "topic_deleted",
          Json::object(
            Map([
              ("topic_id", Json::number(topic.id.to_double())),
              ("post_id", Json::number(post.id.to_double())),
            ]),
          ),
        )
      }
      ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashTopicDeleted))
      return ctx.redirect_to("/latest")
    }
    ignore(
      repo.execute(
        "UPDATE topics SET posts_count = CASE WHEN posts_count > 1 THEN posts_count - 1 ELSE 1 END, reply_count = CASE WHEN reply_count > 0 THEN reply_count - 1 ELSE 0 END, updated_at = ? WHERE id = ?",
        [@record.TimestampUtc(state.now_micros()), @record.Int64(topic.id)],
      ),
    )
    ignore(
      repo.execute(
        "UPDATE users SET post_count = CASE WHEN post_count > 0 THEN post_count - 1 ELSE 0 END WHERE id = ?",
        [@record.Int64(post.user_id)],
      ),
    )
    if topic.accepted_post_id == post.id {
      ignore(
        repo.execute("UPDATE topics SET accepted_post_id = 0 WHERE id = ?", [
          @record.Int64(topic.id),
        ]),
      )
      recount_user_solutions(state, post.user_id)
    }
    if topic.archetype != "private_message" && post.post_type != 4L {
      dispatch_webhook_event(
        state,
        "post_deleted",
        Json::object(
          Map([
            ("post_id", Json::number(post.id.to_double())),
            ("topic_id", Json::number(topic.id.to_double())),
            ("post_number", Json::number(post.post_number.to_double())),
          ]),
        ),
      )
    }
    ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashPostDeleted))
    ctx.redirect_to(topic_path(topic))
  }
}

///|
pub fn flag_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let post = require_post(state, ctx)
    let topic = topic_of(state, post)
    if post.user_id == user.id {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorFlagSelfPost))
    }
    let pairs = ctx.form_pairs()
    let reason = form_text(pairs, "reason")
    if !valid_flag_reason(reason, "post") {
      raise @controller.InvalidParam(field="reason", message=t_req_key(ctx.request(), @gen.I18nKey::ServerErrorPickAReason))
    }
    let outcome = submit_flag(
      state,
      user,
      "post",
      post.id,
      post.id,
      topic.id,
      reason,
      form_text(pairs, "message").trim().to_owned(),
    )
    if outcome {
      if topic.archetype != "private_message" && post.post_type != 4L {
        dispatch_webhook_event(
          state,
          "flag_created",
          Json::object(
            Map([
              ("target_type", Json::string("post")),
              ("post_id", Json::number(post.id.to_double())),
              ("topic_id", Json::number(topic.id.to_double())),
              ("reason", Json::string(reason)),
              ("flagged_by", Json::string(user.username)),
            ]),
          ),
        )
      }
      ctx.flash().notice(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashFlagPostThanks))
    } else {
      ctx.flash().alert(t_req_key(ctx.request(), @gen.I18nKey::ServerFlashFlagPostAlready))
    }
    ctx.redirect_to(topic_path(topic) + "#" + @views.post_anchor(post.post_number))
  }
}

///|
pub fn post_revisions_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let post = require_post(state, ctx)
    let topic = topic_of(state, post)
    let revisions = state.repo().all(
      @gen.post_revision_model(),
      conditions=[@record.where_eq("post_id", @record.Int64(post.id))],
      order=Some("version"),
      direction=@record.Desc,
    ) catch {
      _ => []
    }
    let entries : Array[@views.RevisionEntry] = []
    for revision in revisions {
      let found = state.repo().find(@gen.user_model(), revision.user_id) catch {
        _ => None
      }
      let author = match found {
        Some(user) => Some(view_author(user))
        None => None
      }
      entries.push({
        version: revision.version,
        raw: revision.raw,
        created_at: revision.created_at,
        author,
      })
    }
    let frame = frame_for(state, ctx, viewer)
    ctx.html_ok(
      @views.history_page(frame, view_topic(topic), view_post(post), entries),
    )
  }
}

///|
/// Staff action: move one post into another public topic.
pub fn move_post_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let user = require_user(state, ctx.request())
    let post = require_post(state, ctx)
    let source = topic_of(state, post)
    if !can_moderate_category(state, Some(user), source.category_id) {
      raise @controller.Forbidden(t_req_key(ctx.request(), @gen.I18nKey::ServerErrorCanModerateOwnCategories))
    }
    let source_path = "/t/" + source.slug + "/" + source.id.to_string()
    let pairs = ctx.form_pairs()
    let target_id = form_int(pairs, "target_topic_id").unwrap_or(0L)
    let found = state.repo().find(@gen.topic_model(), target_id) catch {
      _ => None
    }
    match found {
      Some(target) =>
        if target.id == source.id || target.archetype == "private_message" ||
          post.post_number == 1L {
          ctx.redirect_to(source_path)
        } else {
          let repo = state.repo()
          let now = state.now_micros()
          let next_number = target.highest_post_number + 1L
          ignore(
            repo.execute(
              "UPDATE posts SET topic_id = ?, post_number = ?, reply_to_post_number = 0, updated_at = ? WHERE id = ?",
              [
                @record.Int64(target.id),
                @record.Int64(next_number),
                @record.TimestampUtc(now),
                @record.Int64(post.id),
              ],
            ),
          )
          ignore(
            repo.execute(
              "UPDATE topics SET posts_count = CASE WHEN posts_count > 0 THEN posts_count - 1 ELSE 0 END, reply_count = CASE WHEN reply_count > 0 THEN reply_count - 1 ELSE 0 END WHERE id = ?",
              [@record.Int64(source.id)],
            ),
          )
          ignore(
            repo.execute(
              "UPDATE topics SET posts_count = posts_count + 1, highest_post_number = ?, last_posted_at = ? WHERE id = ?",
              [
                @record.Int64(next_number),
                @record.TimestampUtc(now),
                @record.Int64(target.id),
              ],
            ),
          )
          log_staff(
            state,
            user,
            "move_post",
            "post",
            post.id,
            "topic " + source.id.to_string() + " -> " + target.id.to_string(),
          )
          ctx.redirect_to("/t/" + target.slug + "/" + target.id.to_string())
        }
      None => ctx.redirect_to(source_path)
    }
  }
}
