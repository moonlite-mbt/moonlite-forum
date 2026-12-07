//! Site import map. Mirrors config/importmap.json (the CLI keeps both in
//! sync); pinning here keeps the request path allocation free.

///|
pub fn site_importmap() -> @assets.ImportMap {
  let map = @assets.ImportMap::new()
  map.pin("alpine", "vendor/alpine.js")
  map
}
