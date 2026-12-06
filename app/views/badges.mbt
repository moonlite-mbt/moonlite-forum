//! Badge chips.

///|
pub fn badge_type_class(badge_type : Int64) -> String {
  match badge_type {
    1 => "badge-gold"
    2 => "badge-silver"
    _ => "badge-bronze"
  }
}

///|
pub fn badge_chip(badge : @model.Badge) -> @view.VNode {
  @view.span([
    @view.text(badge.name),
  ], attrs=[
    @view.attr_class("badge-chip " + badge_type_class(badge.badge_type)),
    @view.attr("title", badge.description),
  ])
}
