#import "../index.typ": template, tufted
#import "@preview/theorion:0.6.0": quote-block
#show: template.with(
  title: "ggtypst: The Story of Building My First R Package",
  author: "Yousa Mirage",
  date: datetime(year: 2026, month: 12, day: 15),
  tags: ("R", "Rust", "Typst"),
  lang: "en",
  extra-info: "This English version is translated by AI from the Chinese original.",
)

#tufted.margin-note[
  #image("images/logo.png", width: 50%)
]
#tufted.margin-note[
  #link("./zh.html")[中文版在这里。]
]

= ggtypst: The Story of Building My First R Package

I'm happy to announce the release of ggtypst 0.2.1! `ggtypst` is an R package that brings high-quality text and math rendering to `ggplot2` with Typst, without requiring a separate Typst or LaTeX installation.

This is my first R package. In versions 0.2.0 and 0.2.1, I rewrote the whole rendering logic, fixed a large number of tiny typesetting bugs, and made rendering much faster. Since I never wrote a full blog post about this package, I'd like to record here how ggtypst came about and how it has been developed.

GitHub: #link("https://github.com/Yousa-Mirage/ggtypst")\
Docs: #link("https://Yousa-Mirage.github.io/ggtypst/")

```r
# Install from R-universe or R-multiverse:
install.packages(
  "ggtypst",
  repos = c(
    "https://community.r-multiverse.org",
    "https://yousa-mirage.r-universe.dev"
  )
)
```

== How It Started

I had wanted to write an R package of my own for a long time, but never had a good idea. I felt that such a package should, first of all, be fast and solve a real pain point. I learned Rust last year. Rust has flourished in the Python ecosystem, and it has some uses in R too, though not many yet. Just like picking a topic for a research paper, coming up with a good problem is always the hard part.

The idea of Typst + `ggplot2` came to me in the early hours of February 11, 2026. A member of a QQ group of R users, "粉蒸肉", asked how to make an axis title containing Greek letters bold in `ggplot2`. At heart, the problem is that #link("https://stat.ethz.ch/pipermail/r-help/2010-March/232923.html")[the plotmath used by R has no bold symbol font], so I suggested typing the character $mu$ directly and making the text bold. Then another member, "临子", offered a solution with the `ggtext` package:

#figure(caption: [A solution with the `ggtext` package])[
  ```r
  library(ggplot2)
  library(ggtext)

  ggplot(mtcars, aes(wt, mpg)) +
    geom_point() +
    labs(x = "<b>&mu; (Weight)</b>", y = "Mpg") +
    theme(
      axis.title.x = ggtext::element_markdown(),
      axis.title.y = ggtext::element_markdown()
    )
  ```
]

To be honest, I had never paid much attention to the `ggplot2` ecosystem and didn't use it much. In the age of AI, it seems a single sentence is enough to generate good-looking `ggplot2` code. But this question caught my interest, because it looked like a simple, basic problem, and yet there was no good solution for it. The `ggtext` solution, in my view, is not essentially different from typing $mu$ and making the text bold. It just takes a detour through HTML, and it is far from a real formula.

After digging deeper, I found that this is indeed a simple but tricky problem. Suppose you have a scientific chart made with `ggplot2`, and now you want to:

- use several styles in one title (for example, the first word in bold red and the rest in blue italics);
- add special characters to an axis title, such as Greek letters or math symbols, and style them;
- add complex, high-quality math expressions to the plot as annotations;
- use the corresponding regression equation as the title of each facet;
- ......

What would you do?

- The basic text functions of `ggplot2` are fine for ordinary labels, but academic charts often need formulas, symbols, and special styles;
- You can add math with `base::expression()`, but its syntax is not natural and its features are limited#footnote[See Thomas Lin Pedersen's blog post #link("https://opensource.posit.co/blog/2026-12-10_text-rendering-updates/")[_We can have it all: Updates on text rendering in R_].];
- The `latex2exp` package converts LaTeX math into R expressions, but it is bound by the limits of `expression()` as well;
- The `ggtext` package styles text with Markdown and HTML tags, but it supports neither complex styles nor complex formulas;
- `tikzDevice` / `ggtikz` can call LaTeX to do the typesetting, but they are too complicated to use and depend on a huge external TeX toolchain;
- ......

For complex styling and typesetting in the `ggplot2` ecosystem, I couldn't find a simple, lightweight, and easy-to-use solution. I loathe LaTeX, so naturally I turned to Typst. Typst is an open-source typesetting engine written in Rust. It supports both a simple markup syntax and complex programmatic typesetting, and it renders extremely fast, which makes it a perfect fit for the problems above. Typst also provides the `typst` crates, which can be built into an R package as a Rust backend.

So I quickly had Claude do a feasibility check#footnote[Back then, GitHub Copilot offered Claude Opus billed per conversation, and a student account could use it freely. Those days are gone!]: call typst-cli to render the text to SVG, then insert the SVG into the `ggplot2` plot to replace text elements such as axis titles. The first results looked really nice:

#figure(caption: [Prototype code of `ggtypst`])[
  ```r
  library(ggplot2)
  library(ggtext)

  # Prototype implementation omitted

  ggplot(data, aes(x = x, y = y)) +
    geom_point(color = "#4A90D9", size = 2, alpha = 0.7) +
    labs(
      title = "*Typst's Amazing Title*: $y = sin(x) + bold(epsilon)$",
      x = "X Axis from _Typst_: Parse $bold(theta)$ (rad)",
      y = "Amplitude $bold(A)$ (V)"
    ) +
    geom_typst(
      '"来自 Typst 渲染的公式:" bold(hat(y)) = sin(theta) + cal(N)(0, bold(sigma^2))',
      x = pi,
      y = -1.5,
      width = 4
    ) +
    geom_typst(
      "来自 Typst 的渲染文本，爱 💗 来自 *Typst*",
      x = 4,
      y = 1.5,
      width = 3.5,
      math = FALSE
    ) +
    theme_linedraw(base_size = 13) +
    theme(
      plot.title = element_typst(size = 14),
      axis.title.x = element_typst(size = 12, margin = margin(t = 8)),
      axis.title.y = element_typst(size = 12, margin = margin(r = 12))
    )
  ```
]

#figure(caption: [The Typst + `ggplot2` prototype])[#image("images/first-plot.png")]

On the API side, this prototype implemented two functions, `geom_typst()` and `element_typst()`. Behind them was a complete rendering pipeline: `Typst source -> capture the source -> render SVG with typst-cli -> load the SVG -> final layout`. The prototype showed that using Typst to render text for `ggplot2` was entirely feasible, and that the results were quite good. After several group members said the idea was worth pursuing#footnote[Many thanks to *禹林木风, theCosmos, 屋檐滴语, 临子, 粉蒸肉* and other group members for their encouragement and support.], I officially decided to develop the package, and named it *"ggtypst"*.

== ggtypst 0.1.0

Real development had to wait until the semester started in March. The approach basically followed the prototype above: compile the code to SVG with Typst, then insert the SVG into `ggplot2`. Of course, the package could no longer rely on an external typst-cli. Instead, the `typst` crates were built into the package as a Rust dependency through `extendr`.

With the help of AI, this was much easier to implement. That said, I don't fully trust what AI generates. I believe that if you hand everything over to AI, you'll end up with an indescribable mountain of 💩. So almost every time a piece of functionality was implemented, I reviewed all the additions and changes myself. I can say with confidence that I have understood and reviewed almost all of the code in `ggtypst`. I also focused on tests from the start, especially snapshot tests (a lesson from contributing to the `tidypolars` package). I used the `vdiffr` package to take image snapshots of every feature to prevent unintended changes.

At this stage, the Rust layer was fairly simple: it took the source text from R, had Typst render it, and returned an SVG string. The real work was in the R layer. After receiving the SVG, it first had to be written to a temporary file with the `rsvg` package, and then imported into `ggplot2` with `grImport2`. This was a big detour, but I couldn't think of a better solution at the time. Layout in `ggplot2` was another big problem: a lot of the work went into fitting external SVGs into the `ggplot2` layout system. Despite much effort, some subtle layout bugs remained.

The first version provided three families of functions: `geom_*()`, `annotate_*()`, and `element_*()`. Given how widespread LaTeX math syntax is, and that AI's support for Typst math syntax was still imperfect, I brought in the MiTeX package to parse LaTeX formulas, adding support for LaTeX syntax. This should make `ggtypst` more widely applicable. When I saw the rendered facet titles with formulas, I was genuinely impressed (at least at the time). All the text, numbers, and formulas in this image below are rendered by Typst:

#figure(caption: [Facet titles with formulas rendered by Typst])[
  #image("images/facet.png")
]

Once I felt the project was reasonably complete, I planned to release it. But then I ran into some restrictions from CRAN#footnote[These restrictions are why r-polars has still not been released on CRAN.]. I discussed them with the community, and I'd like to thank #link("https://github.com/etiennebacher")[Etienne Bacher] and the extendr Discord community for their help and encouragement. In the end, I released ggtypst 0.1.0 on #link("https://yousa-mirage.r-universe.dev/ggtypst")[R-universe] and #link("https://community.r-multiverse.org/ggtypst")[R-multiverse], and announced it on #link("https://www.reddit.com/r/rstats/s/Jovo7WGbAX")[Reddit], Discord, and #link("https://rweekly.org/2026-W14.html")[RWeekly]. The response was great!

This is the first R package I've developed. Admittedly, starting with the `ggplot2` ecosystem, choosing a Rust + R setup, and taking on a large Rust dependency like Typst was no small challenge for a first R package. But in the end, with the help of AI, I really did turn an idea sparked by a question in a group chat into reality, and got my very first R package!

(I wrote a lot of code during my social statistics class and didn't listen to the lecture. Sorry, Professor LXY 😭)

(But in the age of AI, doing quantitative research is just like developing this package: what matters is no longer how to use a method or how to write the code, but how to come up with better ideas. AI wouldn't have thought of developing this package on its own, but once I had the idea, it could be implemented quickly. Then again, maybe before long ideas won't matter that much either.)

== ggtypst 0.2.0

I released version 0.1.0 in March this year, and then put the maintenance of the package aside. The reason was simple: nobody gave any feedback. So it was hard for me to know what problems there were in real use, or what was worth improving. I thought nobody was using this package!

Then, on November 19, I suddenly received an email from a scholar in Norway. He said he had come across `ggtypst` on RWeekly in the spring and had been using it ever since, not only for `ggplot2` charts but also, together with `theme_void()`, for text boxes in infographics. Finally, no more dealing with plotmath and `latex2exp`. But he had also run into quite a few problems along the way. For example, `hjust` basically didn't work: titles, subtitles, and legend text were always centered. To get to the bottom of it, the scholar read the source code of `ggtypst` and, in the email's own words, went down a "rabbit hole". The email came with a long analysis, a minimal reproducible example, and R code that patched the package function by function. It pointed out these problems:

- All text was about 10% too small: `grImport2::pictureGrob()` leaves 5% of padding on each side by default;
- Text shrank by another 1%–3.5% depending on the height of the text box: without an explicit size, `rsvg::rsvg_svg()` truncates the canvas to whole pixels and then squeezes the SVG into it;
- `hjust` was ignored: the grobs of theme elements were not positioned at `(hjust, vjust)`, so the `ggplot2` gtable layout placed them in the middle of their cells;
- Multi-line text had almost twice the line spacing of `ggplot2`, and `vjust` aligned the edges of the Typst page rather than the baseline of the text;
- The units `"bigpts"` and `"pt"` were mixed up;
- _At low resolutions, Typst text looked a bit "fatter" than `ggplot2` text._

At the end of the email, the scholar said he hoped `element_typst()` could become a general replacement for `element_text()` and `ggtext`, one that can be used anywhere in `ggplot2`. I was deeply moved and encouraged: a complete stranger had seriously used my package, spent a lot of time reading the source code and running experiments, and written such a detailed report. This is probably the happiest moment of doing open source.

=== Patching the Problems

I first reproduced the problems in the email one by one, and then fixed them in the existing SVG pipeline.

The font size problems were easy to solve, because their causes were very clear. But once the size was fixed, a new problem popped up: when zoomed in, the curves in formulas turned out to be made of short straight segments. The reason is that `grImport2` approximates Bézier curves with a fixed number of segments. So I added another patch: have rsvg output the canvas at 8 times the size, so the curves are split more finely.

At this point I began to feel that this was a more fundamental problem: what I had in hand was a vector SVG, so why should I have to worry about "resolution" at all? But the alignment problems were not fixed yet, so I decided to first fix the layout problems from the email in the old pipeline. That way, what "the correct result looks like" would be settled, and if I later changed the pipeline completely, I would have a standard to compare against.

=== A Complete Rewrite

After all the layout and typesetting problems were fixed, only one problem from the email remained: text looking "fat" at low resolutions. And this one could not be solved by patching.

Look back at the whole rendering pipeline: Typst compiles the text to SVG → `rsvg` writes the SVG out again with Cairo → `grImport2` parses the XML and turns everything into polygons → grid draws these polygons. In other words, as far as `ggplot2` is concerned, Typst text is not text at all, but a pile of filled polygons. Ordinary text gets font hinting and text-specific anti-aliasing when rasterized; polygons don't, so they look bolder at small sizes and low resolutions. The whole-pixel canvas, the oversampling, and the switch from temporary files to in-memory reads in the patching stage were, in essence, all cleaning up after the middle steps of this pipeline.

So why go through SVG at all? Clearly, there was no need. The document Typst compiles is itself a layout tree. In it, text is essentially information like *which glyph of which font, at what position, and at what size*, while graphics such as fraction bars and radicals are lines and curves. Rust can read all of this directly and hand it to R. And R 4.3 happens to have added `glyphGrob()` to grid, which draws text directly by glyph ID.

I first had AI write a prototype on a new branch. Once it showed the idea worked, I decided to rewrite the rendering backend completely#footnote[See #link("https://github.com/Yousa-Mirage/ggtypst/pull/2")[PR \#2].]:

- Rust walks the layout tree produced by Typst once and exports a "scene" containing glyphs, shapes, clip regions, and their drawing order;
- At draw time, R turns the scene into grid grobs: text is drawn as native glyphs, and shapes as paths.

One key problem came up here: fonts. Native glyphs work fine on ragg, `png()`, `cairo_pdf()`, and Quartz, but R's built-in `pdf()` and `postscript()` devices can only refer to fonts by name and cannot embed arbitrary fonts, so the PDFs users export might come out wrong. Yet the whole point of PDF is that it looks the same wherever it is opened. So the Rust layer also reads the glyph outlines from the font files, and the grob chooses at draw time based on the current graphics device: devices that handle fonts correctly get native glyphs, and the others get outline paths. Thanks to drawing the paths directly, content that R's grid cannot draw yet, such as gradients, images, and color emoji, can simply be rendered by Rust into high-resolution bitmaps and inserted.

#figure(caption: [Typst annotations in one plot: rich text, math, gradients, tilings, emoji, and rotated text])[
  #image("images/annotate.png")
]

And so `rsvg` and `grImport2` were removed completely, and with them went the SVG, the XML parsing, and the `librsvg` dependency. The patches written specifically for SVG were deleted along with the old pipeline. According to the image snapshot tests, text drawn by the new pipeline is within 0.12pt of where `ggplot2` text is, and its ink area matches `ggplot2` exactly:

#figure(caption: [Ratio of the ink area of Typst text to that of `ggplot2` text])[
  #table(
    columns: 3,
    align: (center, center, center),
    table.header([dpi], [Before (polygons)], [After (native glyphs)]),
    table.hline(),
    [72], [1.19], [1.00],
    [96], [1.26], [1.00],
    [150], [1.14], [1.00],
    [600], [1.00], [1.00],
  )
]

As a bonus, you can now use `theme(text = element_typst())` directly on the root element, so that all the text in a plot is typeset by Typst.

=== Performance

After the rewrite, I did a dedicated round of performance work#footnote[See #link("https://github.com/Yousa-Mirage/ggtypst/pull/3")[PR \#3] and the #link("https://yousa-mirage.github.io/ggtypst/articles/benchmark.html")[benchmark article].], including hashing the font book only once per session, parsing the MiTeX files only once, and quietly loading fonts on a background thread when the package loads.

In the end, saving a plot with 1000 labels became 3–7 times faster. In a `geom_*()` layer, each label adds only about 0.64 ms to a PNG and about 1.93 ms to a PDF, which is faster than `ggtext`. Since most plots only add a few labels, annotations, and theme elements, `ggtypst` will hardly ever cause a noticeable performance problem.

With these fixes, the rewrite, and the optimizations done, I released version 0.2.0 on November 25, and thanked the scholar in the NEWS and the list of contributors.

Looking back, the process was a lot like revising a paper: at first you always want to patch things up within the existing framework, but when the patches keep piling up, and each one makes up for problems in the same middle step, the problem is usually that step itself. At that point, rather than keep patching, it's better to tear it down and start over, as long as that's feasible.

== ggtypst 0.2.1

A few days after 0.2.0 was released, the scholar wrote again, mainly about compatibility with `patchwork` and about fonts.

The email pointed out that when `patchwork::plot_layout(axis_titles = "collect")` was used to merge identical axis titles across several plots, titles rendered by Typst were never merged. The scholar not only reported the problem but also dug into the code and found the cause. The fix was to make the grob hold only data: the child grobs that are actually drawn are built only at draw time and cached by a hash of the Typst source, so identical labels are built only once.

Besides regular and bold, many fonts have weights such as Light, Medium, and Semibold, while R's `fontface` has only four values: `plain`, `bold`, `italic`, and `bold.italic`. So, at the scholar's suggestion, 0.2.1 adds a `fontweight` argument (alias `weight`), which accepts a number from 100 to 900 or one of Typst's weight names. Variable fonts are supported along the way, but R's native glyphs cannot set font axes, so such text is drawn as outlines.

This in turn led to a new need: the font and weight of math should be settable independently of the body text, for example Roboto for the text and New Computer Modern Math at its Book (450) weight for formulas. To this end, both `element_typst()` and `geom_typst()` gained a `preamble` argument, which inserts arbitrary Typst rules. It serves as an interface for custom styling by advanced users, so that `ggtypst` doesn't have to wrap every Typst parameter in a separate R argument.

#figure(caption: [Bold body text, with formulas at a regular weight and slightly larger])[
  ```r
  theme(text = element_typst(
    family = "Roboto",
    size = 11,
    face = "bold",
    preamble = c(
      '#show math.equation: set text(font: "New Computer Modern Math", weight: 450)',
      "#show math.equation: set text(size: 1.05em)"
    )
  ))
  ```
]

Also, the same font may have different names in Typst and in R (especially on Windows), so a font set in R may not be found by Typst. For example, on Windows, R and `systemfonts` may report a font as `"NewComputerModern Math"`, while Typst calls it `"New Computer Modern Math"`. So, modeled on the `typst fonts` command of the Typst CLI, I added a helper function, `typst_fonts()`, which lists all the font families Typst can actually find and marks the variable fonts and math fonts.

After making these changes and reviewing them, I released ggtypst 0.2.1 on November 27.

== Summary

Looking back, most of the improvements in the `ggtypst` 0.2 series came from a few emails written by a user I have never met. Without feedback, I spent a long time thinking that nobody used this package at all, and I didn't know where to take it; after receiving one careful piece of feedback, I had the problems, the direction, and the motivation. These days, even formal academic peer review is full of unreadable AI-generated text. How precious it is, then, to receive such careful feedback on an open-source project born from a late-night flash of inspiration!

`ggtypst` will keep improving. You're welcome to use it and to share issues and suggestions on #link("https://github.com/Yousa-Mirage/ggtypst/issues")[GitHub].

If only I had flashes of inspiration like this when writing papers...
