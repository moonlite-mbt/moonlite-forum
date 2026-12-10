//! Category directory: one card per visible category with its latest topics.

///|
pub(all) struct TopicLink {
  title : String
  path : String
  replies : Int64
  last_posted_at : Int64
}

///|
pub(all) struct CategoryBox {
  category : CategoryView
  topics : Array[TopicLink]
}

///|
fn category_box(frame : Frame, box : CategoryBox) -> @view.VNode {
  let rows : Array[@view.VNode] = []
  for topic in box.topics {
    rows.push(@view.div([
      @view.a(safe_url(topic.path), [@view.text(topic.title)], attrs=[
        @view.attr_class("category-topic-link"),
      ]),
      @view.span([@view.text(pluralize(topic.replies, frame.t_key(@gen.I18nKey::TopicsReplySingular), frame.t_key(@gen.I18nKey::TopicsReplyPlural)))], attrs=[
        @view.attr_class("category-topic-meta"),
      ]),
    ], attrs=[@view.attr_class("category-topic")]))
  }
  if rows.is_empty() {
    rows.push(@view.p([@view.text(frame.t_key(@gen.I18nKey::TopicsCategoryNoTopics))], attrs=[
      @view.attr_class("empty-state"),
    ]))
  }
  @view.div([
    @view.div([
      @view.span([], attrs=[
        @view.attr_class("category-box-color"),
        @view.attr("style", "background-color: #" + box.category.color),
      ]),
      @view.a(safe_url("/c/" + box.category.slug), [
        @view.span([@view.text(if box.category.parent_id != 0L { "↳ " } else { "" })], attrs=[
          @view.attr_class("category-indent"),
        ]),
        @view.text(box.category.name),
      ], attrs=[@view.attr_class("category-box-name")]),
      @view.span([@view.text(box.category.topic_count.to_string() + frame.t_key(@gen.I18nKey::TopicsCategoryTopicCountSuffix))], attrs=[
        @view.attr_class("category-box-count"),
      ]),
    ], attrs=[@view.attr_class("category-box-head")]),
    @view.p([@view.text(box.category.description)], attrs=[
      @view.attr_class("category-box-description"),
    ]),
    @view.div(rows, attrs=[@view.attr_class("category-box-topics")]),
  ], attrs=[@view.attr_class("category-box ui-card")])
}

///|
pub fn categories_page(
  frame : Frame,
  boxes : Array[CategoryBox],
) -> @view.VNode {
  let cards : Array[@view.VNode] = []
  for box in boxes {
    if box.category.parent_id != 0L {
      continue
    }
    cards.push(category_box(frame, box))
    for child in boxes {
      if child.category.parent_id == box.category.id {
        cards.push(category_box(frame, child))
      }
    }
  }
  page(frame, frame.t_key(@gen.I18nKey::NavCategories), [
    @view.h1([@view.text(frame.t_key(@gen.I18nKey::NavCategories))]),
    @view.p([
      @view.text(frame.t_key(@gen.I18nKey::TopicsCategoriesDescription)),
    ], attrs=[@view.attr_class("page-description")]),
    @view.div(cards, attrs=[@view.attr_class("category-grid")]),
  ])
}
