//! Component level styles co-located with the views they describe.
//!
//! `moonlite style:dump` compiles a throwaway adapter that prints this
//! function and writes the result to `app/assets/styles/generated.css`. The
//! file then joins the stylesheet convention after `pages.css`.

///|
pub fn css() -> String {
  "@layer pages {\n" +
  "  /* Co-located with shared/views: refinements that do not warrant a hand\n" +
  "     maintained stylesheet. They read the Moonlight tokens from base.css. */\n" +
  "  .topic-timeline {\n" +
  "    border-left: 2px solid var(--brand);\n" +
  "  }\n" +
  "  .ml-editor-toolbar .ml-editor-tool:hover {\n" +
  "    transform: translateY(-1px);\n" +
  "  }\n" +
  "}\n"
}
