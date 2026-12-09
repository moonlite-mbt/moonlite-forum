//! Category permissions through group bindings.
//!
//! A category with at least one bound group is only visible to members of
//! those groups, with the highest permission they were granted
//! (`see` < `reply` < `create`). Categories without bindings are public.
//! Staff (admin or moderator) bypass the bindings; per category moderators
//! gain moderation rights on that category only.

///|
pub(all) struct CategoryPermission {
  can_see : Bool
  can_reply : Bool
  can_create : Bool
}

///|
pub fn CategoryPermission::public() -> CategoryPermission {
  { can_see: true, can_reply: true, can_create: true }
}

///|
pub fn CategoryPermission::none() -> CategoryPermission {
  { can_see: false, can_reply: false, can_create: false }
}

///|
pub fn CategoryPermission::from_text(permission : String) -> CategoryPermission {
  match permission {
    "create" => CategoryPermission::public()
    "reply" => { can_see: true, can_reply: true, can_create: false }
    _ => { can_see: true, can_reply: false, can_create: false }
  }
}

///|
fn merge_permission(
  current : CategoryPermission,
  next : CategoryPermission,
) -> CategoryPermission {
  {
    can_see: current.can_see || next.can_see,
    can_reply: current.can_reply || next.can_reply,
    can_create: current.can_create || next.can_create,
  }
}

///|
async fn my_group_ids(
  state : AppState,
  viewer : @model.User?,
) -> Array[Int64] {
  let ids : Array[Int64] = []
  match viewer {
    Some(user) => {
      let memberships = state.repo().all(
        @model.group_member_model(),
        conditions=[@record.where_eq("user_id", @record.Int64(user.id))],
      ) catch {
        _ => []
      }
      for membership in memberships {
        ids.push(membership.group_id)
      }
    }
    None => ()
  }
  ids
}

///|
/// Permissions per bound category. Categories absent from the map are public.
pub async fn category_permission_map(
  state : AppState,
  viewer : @model.User?,
) -> Map[Int64, CategoryPermission] {
  let map : Map[Int64, CategoryPermission] = Map([])
  let bindings = state.repo().all(@model.category_group_model()) catch {
    _ => []
  }
  if bindings.is_empty() {
    return map
  }
  let bound : Array[Int64] = []
  for binding in bindings {
    if !bound.contains(binding.category_id) {
      bound.push(binding.category_id)
    }
    map[binding.category_id] = CategoryPermission::none()
  }
  let staff = match viewer {
    Some(user) => user.admin || user.moderator
    None => false
  }
  if staff {
    for category_id in bound {
      map[category_id] = CategoryPermission::public()
    }
    return map
  }
  // A bound category with a reply/create grant stays readable for everyone;
  // plain `see` bindings hide it from outsiders (Discourse semantics).
  for binding in bindings {
    if binding.permission == "reply" || binding.permission == "create" {
      map[binding.category_id] = {
        can_see: true,
        can_reply: false,
        can_create: false,
      }
    }
  }
  let mine = my_group_ids(state, viewer)
  for binding in bindings {
    if mine.contains(binding.group_id) {
      let grant = match binding.permission {
        "create" => CategoryPermission::public()
        "reply" => { can_see: true, can_reply: true, can_create: false }
        _ => { can_see: true, can_reply: false, can_create: false }
      }
      let current = match map.get(binding.category_id) {
        Some(value) => value
        None => CategoryPermission::none()
      }
      map[binding.category_id] = merge_permission(current, grant)
    }
  }
  // Subcategories inherit the effective parent grant. A parent that is hidden
  // from a viewer therefore hides its children, and a reply-only parent caps
  // what a child can grant.
  let categories = state.repo().all(@model.category_model(), order=Some("id")) catch {
    _ => []
  }
  for category in categories {
    if category.parent_id != 0L {
      let parent = permission_of(map, category.parent_id)
      let child = permission_of(map, category.id)
      map[category.id] = {
        can_see: parent.can_see && child.can_see,
        can_reply: parent.can_reply && child.can_reply,
        can_create: parent.can_create && child.can_create,
      }
    }
  }
  map
}

///|
pub fn permission_of(
  map : Map[Int64, CategoryPermission],
  category_id : Int64,
) -> CategoryPermission {
  match map.get(category_id) {
    Some(value) => value
    None => CategoryPermission::public()
  }
}

///|
pub async fn hidden_category_ids(
  state : AppState,
  viewer : @model.User?,
) -> Array[Int64] {
  let map = category_permission_map(state, viewer)
  let hidden : Array[Int64] = []
  for category_id, permission in map {
    if !permission.can_see {
      hidden.push(category_id)
    }
  }
  hidden
}

///|
pub async fn can_reply_in(
  state : AppState,
  viewer : @model.User?,
  category_id : Int64,
) -> Bool {
  let map = category_permission_map(state, viewer)
  permission_of(map, category_id).can_reply
}

///|
pub async fn can_create_in(
  state : AppState,
  viewer : @model.User?,
  category_id : Int64,
) -> Bool {
  let map = category_permission_map(state, viewer)
  permission_of(map, category_id).can_create
}

///|
/// True for staff or for a moderator bound to that category.
pub async fn can_moderate_category(
  state : AppState,
  viewer : @model.User?,
  category_id : Int64,
) -> Bool {
  match viewer {
    Some(user) =>
      if user.admin || user.moderator {
        true
      } else {
        let rows = state.repo().all(
          @model.category_moderator_model(),
          conditions=[
            @record.where_eq("category_id", @record.Int64(category_id)),
            @record.where_eq("user_id", @record.Int64(user.id)),
          ],
          limit=Some(1),
        ) catch {
          _ => []
        }
        !rows.is_empty()
      }
    None => false
  }
}
