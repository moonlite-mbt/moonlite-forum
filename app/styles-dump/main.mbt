///|
/// Prints the CSS exported by shared/views/styles.mbt. `moonlite style:dump`
/// runs this binary and writes the output to app/assets/styles/generated.css.
async fn main {
  ignore(@stdio.stdout.write(@views.css()))
}
