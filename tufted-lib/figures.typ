#import "layout.typ": margin-note

/// Convert a Typst size such as `250pt`, `50%`, or `50% + 1em` to CSS.
#let css-size(size) = {
  let css = repr(size).replace(regex("^0% \\+ | \\+ 0pt$"), "")
  if css.contains(" ") { "calc(" + css + ")" } else { css }
}

/// Apply HTML-specific rendering for figures, captions, images, and tables.
///
/// Tables are wrapped in a scroll container, captions are moved into margin
/// notes, and raster images receive lazy-loading attributes in HTML output.
/// Other output targets retain Typst's original rendering.
///
/// - `content`: Document content to transform.
///
/// Returns the content with figure-related show rules applied.
#let template-figures(content) = {
  // Constrain HTML tables to the text column and let wide tables scroll.
  show table: it => if target() == "html" {
    html.div(class: "table-scroll", it)
  } else {
    it
  }

  // Redefine figure caption to use marginnote. Like Typst's native caption, the
  // supplement and number are omitted when the figure has no numbering.
  show figure.caption: it => if target() == "html" {
    html.span(class: "marginnote sidenote-caption", role: "note", {
      if it.numbering != none {
        if it.supplement not in (none, []) { it.supplement + sym.space.nobreak }
        it.counter.display(it.numbering)
        it.separator
      }
      it.body
    })
  } else {
    it
  }

  // Add lazy-loading related attributes to raster images in HTML output.
  show image: it => context {
    if target() == "html" and type(it.source) == str {
      // Measured sizes give the browser the aspect ratio before the image
      // loads. They are zero for relative widths such as `width: 50%`, as
      // `layout` is not available when exporting to HTML.
      let dims = measure(it)
      let (img-w, img-h) = (int(dims.width.pt()), int(dims.height.pt()))

      let width = it.at("width", default: auto)
      let height = it.at("height", default: auto)
      if width == auto and height != auto and img-w > 0 { width = dims.width }

      html.img(
        src: it.source,
        alt: if it.alt == none { "" } else { it.alt },
        loading: "lazy",
        decoding: "async",
        ..if img-w > 0 and img-h > 0 { (width: img-w, height: img-h) },
        ..if width != auto { (style: "width: " + css-size(width)) },
      )
    } else {
      it
    }
  }

  // Redefine figure itself
  show figure: it => if target() == "html" {
    html.figure({
      it.caption
      it.body
    })
  } else {
    it
  }

  content
}
