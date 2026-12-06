//! Category visibility through group bindings: a category with at least one
//! bound group is only visible to members of those groups (staff see all).

///|
pub async fn hidden_category_ids(
  state : AppState,
  viewer : @model.User?,
) -> Array[Int64] {
  let bindings = state.repo().all(@model.category_group_model()) catch {
    _ => []
  }
  if bindings.is_empty() {
    return []
  }
  let staff = match viewer {
    Some(user) => user.admin || user.moderator
    None => false
  }
  if staff {
    return []
  }
  let mine : Array[Int64] = match viewer {
    Some(user) => {
      let memberships = state.repo().all(
        @model.group_member_model(),
        conditions=[@record.where_eq("user_id", @record.Int64(user.id))],
      ) catch {
        _ => []
      }
      let ids : Array[Int64] = []
      for membership in memberships {
        ids.push(membership.group_id)
      }
      ids
    }
    None => []
  }
  let allowed : Map[Int64, Bool] = Map([])
  for binding in bindings {
    if mine.contains(binding.group_id) {
      allowed[binding.category_id] = true
    }
  }
  let hidden : Array[Int64] = []
  for binding in bindings {
    if !allowed.contains(binding.category_id) &&
      !hidden.contains(binding.category_id) {
      hidden.push(binding.category_id)
    }
  }
  hidden
}
