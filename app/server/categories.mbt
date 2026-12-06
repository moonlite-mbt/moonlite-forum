//! Category directory page: every visible category with its latest topics.

///|
pub fn categories_page_action() -> @controller.Action[AppState] {
  async fn(ctx) {
    let state = ctx.state()
    let viewer = current_viewer(state, ctx.request()) catch { _ => None }
    let frame = frame_for(state, ctx, viewer)
    let hidden = hidden_category_ids(state, viewer)
    let boxes : Array[@views.CategoryBox] = []
    for category in all_categories(state) {
      if hidden.contains(category.id) {
        continue
      }
      let topics = state.repo().all(
        @model.topic_model(),
        conditions=[
          @record.where_eq("category_id", @record.Int64(category.id)),
          @record.where_eq("deleted", @record.Bool(false)),
          @record.where_ne("archetype", @record.Text("private_message")),
        ],
        order_expr=Some("pinned DESC, last_posted_at DESC"),
        limit=Some(3),
      ) catch {
        _ => []
      }
      let links : Array[@views.TopicLink] = []
      for topic in topics {
        links.push({
          title: topic.title,
          path: "/t/" + @views.slug_or(topic.slug, "topic") + "/" +
            topic.id.to_string(),
          replies: topic.reply_count,
          last_posted_at: topic.last_posted_at,
        })
      }
      boxes.push({ category: view_category(category), topics: links })
    }
    ctx.html_ok(@views.categories_page(frame, boxes))
  }
}
