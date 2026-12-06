//! Display projections of the domain rows. Views accept these instead of ORM
//! models so they can be compiled and tested without the database layer.

///|
pub(all) struct CategoryView {
  id : Int64
  name : String
  slug : String
  color : String
  description : String
  position : Int64
  topic_count : Int64
  post_count : Int64
}
