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
      @view.span([@view.text(pluralize(topic.replies, frame.t("topics.reply.singular"), frame.t("topics.reply.plural")))], attrs=[
        @view.attr_class("category-topic-meta"),
      ]),
    ], attrs=[@view.attr_class("category-topic")]))
  }
  if rows.is_empty() {
    rows.push(@view.p([@view.text(frame.t("topics.category.no_topics"))], attrs=[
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
      @view.span([@view.text(box.category.topic_count.to_string() + frame.t("topics.category.topic_count_suffix"))], attrs=[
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
  page(frame, frame.t("nav.categories"), [
    @view.h1([@view.text(frame.t("nav.categories"))]),
    @view.p([
      @view.text(frame.t("topics.categories.description")),
    ], attrs=[@view.attr_class("page-description")]),
    @view.div(cards, attrs=[@view.attr_class("category-grid")]),
  ])
}
