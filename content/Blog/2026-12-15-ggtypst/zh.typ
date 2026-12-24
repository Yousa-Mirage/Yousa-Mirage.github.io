#import "../index.typ": template, tufted
#import "@preview/theorion:0.6.0": quote-block
#show: template.with(
  title: "ggtypst 开发记——我的第一个 R 包",
  author: "天然純真",
  date: datetime(year: 2026, month: 12, day: 15),
  tags: ("R", "Rust", "Typst"),
)

#tufted.margin-note[
  #image("images/logo.png", width: 50%)
]
#tufted.margin-note[
  #link("./")[The English version is available here.]
]

= ggtypst 开发记——我的第一个 R 包

很高兴宣布 ggtypst 0.2.1 正式发布！`ggtypst` 是一个 R 包，它借助 Typst 为 `ggplot2` 带来高质量的文本和数学公式渲染，并且无需额外安装 Typst 或 LaTeX。

这是我的第一个 R 包。在 0.2.0 和 0.2.1 版本中，我重写了整个渲染逻辑，修复了大量细小的排版 BUG，并大幅提高了渲染速度。由于之前没有写一篇完整的博客介绍这个包，便在此记录一下 ggtypst 的开发缘起和过程。

GitHub：#link("https://github.com/Yousa-Mirage/ggtypst")\
文档：#link("https://Yousa-Mirage.github.io/ggtypst/")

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

== 缘起

其实很早就萌发了写一个自己的 R 语言包的想法，但一直没有很好的 idea。我觉得这个包首先应该是高性能的，切实解决痛点问题的。去年自己学了 Rust，Rust 在 Python 生态中已经百花齐放，在 R 中也有了一些应用，但还不是很多。和研究论文找选题类似，想一个好的问题总是难的。

产生 Typst + `ggplot2` 的想法是在 2026 年 2 月 11 日凌晨。当时群友“粉蒸肉”在群里提问，问 `ggplot2` 怎么给涉及希腊字母的坐标轴文本加粗。这个问题的本质是 #link("https://stat.ethz.ch/pipermail/r-help/2010-March/232923.html")[R 用的 plotmath 没有粗体符号字体]，我建议直接输入字符 $mu$ 后设置文本加粗。随后群友“临子”给出了使用 `ggtext` 包的解决办法：

#figure(caption: [`ggtext` 包解决方案])[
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

说实话，我之前没有很关注过 `ggplot2` 生态，使用也比较少。在 AI 时代，似乎只需要一句话就能生成美观的 `ggplot2` 绘图代码。但这个问题引起了我的兴趣，因为我觉得这个问题似乎是一个很简单、很基础的问题，但却没有很好的解决办法。`ggtext` 包的这种解决办法，我认为和直接写字符 $mu$ 后设置文本加粗没有本质区别，只不过绕了个弯去用 HTML，和真正的公式有很大差别。

在我进行了更深入的研究后，我发现这的确是一个简单但棘手的问题。假如你有一个 `ggplot2` 科学图表，现在你想：

- 在同一个标题中使用多种样式（例如，第一个单词为红色粗体，其余单词为蓝色斜体）；
- 在坐标轴标题中添加一些特殊字符，例如希腊字母或公式符号，并为其设置样式；
- 在图中添加高质量的复杂数学表达式作为注释；
- 使用相应的回归方程作为每个分面图的标题；
- ......

你该怎么办？

- `ggplot2` 基础文本函数适合普通标签，但学术图表经常需要公式、符号和特殊样式；
- 可以使用 `base::expression()` 添加数学元素，但是它的语法不够自然，功能也比较有限#footnote[参见 Thomas Lin Pedersen 的博客文章 #link("https://opensource.posit.co/blog/2026-12-10_text-rendering-updates/")[_We can have it all: Updates on text rendering in R_] 。]；
- `latex2exp` 包可以将 LaTeX 数学表达式转换为 R 表达式，但是它也受到 `expression()` 的功能限制；
- `ggtext` 包支持使用 Markdown 和 HTML 标签来设置文本样式，但也不支持复杂样式和复杂公式；
- `tikzDevice` / `ggtikz` 可以调用 LaTeX 来完成这些排版，但使用起来过于复杂，并且必须依赖庞大的外部 TeX 工具链；
- ......

针对 `ggplot2` 生态中的复杂样式和排版问题，我自己没有找到一个简单、轻量、易于使用的解决方案。我自己对 LaTeX 是深恶痛绝，那么自然而然地看向了 Typst。Typst 是一个用 Rust 编写的开源排版引擎，既支持简单的标记语法，又支持复杂的编程排版，并且渲染速度极快，能完美解决上述的排版问题。Typst 提供了 `typst` crates，能够作为 Rust 后端集成进 R 包中。

于是，我迅速让 Claude 进行了一个可行性验证#footnote[当时 GitHub Copilot 中有按对话次数计费的 Claude Opus 模型，学生账号爽用。俱往矣！]，先调用 typst-cli 将文本渲染为 SVG，然后将 SVG 插入到 ggplot2 的图像中，用来替换坐标轴等文本元素。初步验证的结果非常 nice：

#figure(caption: [`ggtypst` 的原型代码])[
  ```r
  library(ggplot2)
  library(ggtext)

  # 省略具体的原型实现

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

#figure(caption: [Typst + `ggplot2` 的原型验证图])[#image("images/first-plot.png")]

这个原型在 API 上实现了 `geom_typst()` 和 `element_typst()` 两个函数，在背后则实现了 `Typst 源码 -> 捕获源码 -> typst-cli 渲染 SVG -> 加载 SVG -> 完成最终布局` 的一套完整渲染流程。原型验证表明，使用 Typst 为 ggplot2 提供文本渲染是完全可行的，并且效果相当好。在多位群友表示这个想法有价值后#footnote[在此感谢 *禹林木风、theCosmos、屋檐滴语、临子、粉蒸肉* 等群友的鼓励和支持。]，我也正式决定开发这个包了，并将其命名为 *“ggtypst”*。

== ggtypst 0.1.0

正式动手开发要等到开学后的 3 月了。这时候的实现思路基本延续了上面那个原型的思路，也就是先使用 Typst 将代码编译为 SVG，然后将 SVG 插入到 `ggplot2` 中。不过自然不能再依赖外部的 typst-cli，而是通过 `extendr` 将 `typst` crates 作为 Rust 依赖集成进包中，将其编译为包的一部分。

好在有了 AI 的帮助，这实现起来容易很多了。话虽如此，我自己并不完全信任 AI 生成的东西。我觉得完全交给 AI 实现的话，最终只会得到不可名状的一坨💩山。因此基本上每实现一点功能，我都会自己审阅一遍所有的新增和修改。可以负责任地说，我理解、审阅了 `ggtypst` 包几乎所有的代码。并且我在编写之初就注重测试，特别是快照测试（这份经验来自参与 `tidypolars` 包贡献的经历）。我使用 `vdiffr` 包对每个功能都进行了对应的图像快照，防止出现意外变更。

此时的 Rust 层实现是比较简单的，主要是接受 R 传来的源代码文本，然后交给 Typst 进行渲染，直接得到 SVG 序列。真正的工作反而在 R 层。接收到 SVG 序列后，需要先使用 `rsvg` 包将其保存为一个临时文件，然后再使用 `grImport2` 将其导入到 `ggplot2` 中。这绕了一个大弯子，但我当时没有想到更好的解决方案。此外，`ggplot2` 的布局也是一个大问题，实际上相当多的工作都是为了将外部的 SVG 适配到 `ggplot2` 的布局系统。尽管做了很多努力，但这一部分还是留下了一些细微的布局 BUG。

第一版提供了 `geom_*()`、`annotate_*()`、`element_*()` 三个系列的函数。考虑到 LaTeX 公式语法的广泛性以及 AI 对 Typst 公式语法的支持尚不完善，我引入了 MiTeX 包来解析 LaTeX 公式，从而实现了对 LaTeX 写法的支持。这应该能为 `ggtypst` 提供更好的适用性。在看到渲染出的分面公式标题效果后，我自己（至少在当时）的确被惊艳到了。这张图中所有的文字、数字和公式都是由 Typst 渲染的：

#figure(caption: [由 Typst 渲染的分面公式标题])[
  #image("images/facet.png")
]

在我自认为项目比较完善之后，我便打算将其发布。但随即我发现了来自 CRAN 的一些限制#footnote[这些限制导致 r-polars 至今没有发布到 CRAN。]，为此我在社区进行了相关讨论，这里要感谢 #link("https://github.com/etiennebacher")[Etienne Bacher] 和 extendr Discord 社区提供的帮助和鼓励。最终，我选择将 ggtypst 0.1.0 版本发布到了 #link("https://yousa-mirage.r-universe.dev/ggtypst")[R-universe] 和 #link("https://community.r-multiverse.org/ggtypst")[R-multiverse]，并在 #link("https://www.reddit.com/r/rstats/s/Jovo7WGbAX")[Reddit]、Discord 和 #link("https://rweekly.org/2026-W14.html")[RWeekly] 上进行了宣传，反响很不错！

这是我开发的第一个 R 包。的确，选择 `ggplot2` 生态入手、选择 Rust+R 的开发模式、选择 Typst 这样一个大型 Rust 依赖，对于第一次 R 包开发来说是不小的挑战。但无论如何，在 AI 的配合下，我真的实现了由群友一句提问而激发的想法，并拥有了自己第一个 R 包！

（在社会统计学课上写了不少代码导致没听讲，给 LXY 老师道歉了😭）

（但在 AI 时代做定量研究也就像开发这个包一样，重要的已经不是方法怎么用、代码怎么写了，而是怎么想出更好的 idea。AI 不会自己帮我想到开发这个包，但有了想法后很快就能实现。但说不定过不久 idea 也不那么重要了。）

== ggtypst 0.2.0

在今年 3 月份我就已经发布了 0.1.0 版本，然后便一直搁置了这个包的维护工作。原因说来也很简单：没人给出任何使用反馈。于是我很难得知实际使用上到底有什么问题或者值得改进的地方。我还以为没人用这个包呢！

直到 11 月 19 日，我突然收到了一封邮件，作者是一位来自挪威的学者。对方说自己春天在 RWeekly 上看到 `ggtypst` 后就一直在用，不仅用来画 `ggplot2` 图表，还配合 `theme_void()` 做信息图里的文本框，终于不用再和 plotmath、`latex2exp` 打交道了。但用的过程中也遇到了不少问题，例如 `hjust` 基本不起作用：标题、副标题、图例文字总是居中。这位学者为此去读了 `ggtypst` 的源码，用邮件里的话说，掉进了一个“兔子洞”。邮件里附上了一份很长的问题分析、一个最小复现示例，以及一份逐个函数打好补丁的 R 代码，指出了这些问题：

- 文字整体偏小约 10%：`grImport2::pictureGrob()` 默认在四周各留 5% 的内边距；
- 文字还会随文本框高度再缩小 1%–3.5%：`rsvg::rsvg_svg()` 不指定尺寸时，会把画布截断为整数像素，再把 SVG 缩进去；
- `hjust` 失效：主题元素的 grob 没有按 `(hjust, vjust)` 定位，被 `ggplot2` 的 gtable 布局放在了单元格中间；
- 多行文本的行距几乎是 `ggplot2` 的两倍，`vjust` 对齐的也是 Typst 页面的边缘，而不是文字的基线；
- `"bigpts"` 和 `"pt"` 的单位不一致；
- _低分辨率预览时，Typst 的文字看起来比 `ggplot2` 的文字“胖”一点。_

邮件的最后，对方说希望 `element_typst()` 能成为 `element_text()` 和 `ggtext` 的通用替代品，在 `ggplot2` 的任何地方都能直接使用。我很受感动和鼓励：一个素不相识的人认真用了我的包，花了大量时间读源码、做实验，还写了这么详细的报告。这大概是做开源最开心的时刻了。

=== 问题补丁

我先把邮件里的问题逐个复现出来，然后在原有的 SVG 管线上修复。

字号问题很好解决，因为问题非常明确。修好字号之后，又冒出来一个新问题：放大看时，公式里的曲线是一段一段的折线。原因是 `grImport2` 用固定的段数去近似贝塞尔曲线。于是我又打了一个补丁：让 rsvg 以 8 倍尺寸输出画布，把曲线分得更细。

到这里我开始觉得这是一个更根本性的问题：我手里明明是矢量的 SVG，为什么还要操心“分辨率”？不过对齐问题还没修，我决定先在旧管线上把邮件指出的这些布局问题修好，从而把“正确的结果长什么样”确定下来，之后如果要彻底更改管线逻辑，可以有一个可以参照的标准。

=== 彻底重构

修完全部的布局排版问题，邮件里只剩一个问题：低分辨率下文字发“胖”。而这个问题，靠打补丁解决不了。

回头看整个渲染管线：Typst 把文字编译成 SVG → `rsvg` 用 Cairo 把 SVG 重新输出一遍 → `grImport2` 解析 XML，把所有东西变成多边形 → grid 画出这些多边形。也就是说，在 `ggplot2` 看来，Typst 的文字根本不是文字，而是一堆填充好的多边形。普通文字在光栅化时有字体微调和专门针对文字的抗锯齿，多边形则没有，所以在小字号、低分辨率下就显得更粗。补丁阶段所应用的整数画布、过采样、把临时文件改成内存读写等措施，本质上都是在为这条管线的中间环节擦屁股。

所以为什么一定要绕道 SVG 呢？显然这不是必需的。Typst 编译出的文档本身就是一棵布局树，其中的文字本质是*哪个字体的第几号字形、在什么位置、多大*等信息，分数线、根号这些图形则是直线和曲线。这些信息 Rust 完全可以直接读出来交给 R。而 R 4.3 正好给 grid 加入了 `glyphGrob()`，能够按字形编号直接绘制文字。

我先让 AI 在一个新分支上写了个原型，验证这个思路可行之后，就决定对生成后端逻辑彻底重构#footnote[见 #link("https://github.com/Yousa-Mirage/ggtypst/pull/2")[PR \#2]。]：

- Rust 遍历一次 Typst 渲染出的布局树，导出一份“场景（scene）”，包含字形、图形、裁剪区域，以及它们的绘制顺序；
- R 在绘制时把场景转换成 grid 的 grob：文字画成原生字形，图形画成路径。

这里遇到了一个关键问题：字体。原生字形在 ragg、`png()`、`cairo_pdf()`、Quartz 上都没问题，但 R 自带的 `pdf()` 和 `postscript()` 设备只能按名称引用字体，没法嵌入任意字体，用户导出的 PDF 反而可能出问题，而 PDF 存在的意义恰恰是在哪里打开都一样。所以 Rust 层还会额外从字体文件中读取字形的轮廓，由 grob 在绘制时根据当前的图形设备做选择：能正确处理字体的输出设备用原生字形，其他设备则使用轮廓路径。得益于直接绘制轮廓路径的方案，渐变、图片、彩色 Emoji 等目前的 R grid 画不了的内容，就可以直接让 Rust 渲染成高清位图后插入。

#figure(caption: [在同一张图中使用 Typst 标注：富文本、公式、渐变、平铺填充、Emoji 和旋转文字])[
  #image("images/annotate.png")
]

就这样，`rsvg` 和 `grImport2` 被彻底移除，SVG、XML 解析和 `librsvg` 依赖也随之消失，之前那些专门针对 SVG 的补丁，也和旧管线一起被删掉了。经过图像快照测试，新渲染管线画出的文字和 `ggplot2` 文字的位置相差不到 0.12pt，墨迹面积也和 `ggplot2` 完全一致：

#figure(caption: [Typst 文字与 `ggplot2` 文字的墨迹面积之比])[
  #table(
    columns: 3,
    align: (center, center, center),
    table.header([dpi], [重构前（多边形）], [重构后（原生字形）]),
    table.hline(),
    [72], [1.19], [1.00],
    [96], [1.26], [1.00],
    [150], [1.14], [1.00],
    [600], [1.00], [1.00],
  )
]

顺便，现在还可以直接在根元素上使用 `theme(text = element_typst())`，让整张图的文字都由 Typst 排版。

=== 性能优化

架构重构之后，我又专门做了一轮性能优化#footnote[见 #link("https://github.com/Yousa-Mirage/ggtypst/pull/3")[PR \#3] 和 #link("https://yousa-mirage.github.io/ggtypst/articles/benchmark.html")[benchmark 文章]。]，包括每个会话只对字体库计算一次哈希，MiTeX 文件只解析一次，加载包时就在后台线程中静默加载字体等。

最终，保存一张含 1000 个标签的图快了 3–7 倍；在 `geom_*()` 图层中，每个标签只给 PNG 增加约 0.64 ms，给 PDF 增加约 1.93 ms，做到了比 `ggtext` 更快。考虑到大多数图像可能只会添加几个标签、注释和主题元素，`ggtypst` 几乎不会带来明显的性能问题。

在完成这些修复、重构和优化后，11 月 25 日我发布了 0.2.0 版本，并在 NEWS 和贡献者列表中感谢了这位学者。

回头看，这个过程也很像修改论文：一开始总想在原有框架上修修补补，但当补丁越打越多，而且每个补丁都在弥补同一个中间环节的问题时，问题往往就出在这个环节本身。此时与其继续打补丁，不如在可行的前提下推倒重来。

== ggtypst 0.2.1

0.2.0 发布后没几天，这位学者又来信了，主要涉及与 `patchwork` 的兼容性问题，以及字体问题。

邮件指出，用 `patchwork::plot_layout(axis_titles = "collect")` 合并多张图中相同的坐标轴标题时，Typst 渲染的标题总是合并不了。这位学者不仅报告了问题，还深入代码找到了原因。修复的思路是让 grob 只保存数据：真正要画的子 grob 在绘制时才生成，并按 Typst 源码的哈希值缓存，相同的标签只需要构建一次。

很多字体除了常规和粗体，还有 Light、Medium、Semibold 等字重，而 R 的 `fontface` 只有 `plain`、`bold`、`italic`、`bold.italic` 四种。于是在他的建议下，0.2.1 新增了 `fontweight` 参数（别名 `weight`），接受 100–900 的数字或 Typst 的字重名称。同时也顺便支持了可变字体，但 R 的原生字形无法设置字体轴，所以这类文字会以轮廓绘制。

并且由此引发了一个新的需求：数学公式的字体和字重有必要独立于正文设置，比如正文用 Roboto，公式用 New Computer Modern Math 的 Book（450）字重。为此，我们给 `element_typst()` 和 `geom_typst()` 都新增了一个 `preamble` 参数，用于插入任意的 Typst 代码规则，作为高级用户的自定义样式接口，这样 `ggtypst` 就不必把 Typst 的每个参数都包装成独立的 R 参数。

#figure(caption: [正文加粗，公式使用常规字重并稍微放大])[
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

同时，同一个字体的名称在 Typst 和 R 上可能不一致（尤其是在 Windows 系统上），这可能导致用户在 R 上设置的字体在 Typst 上找不到。例如，在 Windows 上，R 和 `systemfonts` 报告的字体名可能是 `"NewComputerModern Math"`，而 Typst 则是 `"New Computer Modern Math"`。于是我仿照 Typst CLI 的 `typst fonts` 功能，新增了 `typst_fonts()` 辅助函数，用于列出 Typst 实际能找到的所有字体家族，并标出可变字体和数学字体。

完成了以上修改并进行审阅后，11 月 27 日发布了 ggtypst 0.2.1 版本。

== 总结

回头看，`ggtypst` 0.2 系列的大部分改进，都源于一位素未谋面的用户写来的几封邮件。没有反馈时，我很长时间里都以为这个包压根没人使用，也不知道该往哪里改；收到一份认真的反馈后，问题、方向和动力就都有了。现在即使是正儿八经的学术同行评议都充斥着大量 AI 自动生成的不可读之物，能在一个由深夜灵光一现的想法而诞生的开源项目里，收到一份认真的反馈，是多么珍贵呢！

`ggtypst` 还会继续完善，也欢迎大家使用并在 #link("https://github.com/Yousa-Mirage/ggtypst/issues")[GitHub] 上提出问题和建议。

如果写论文时能有这样的灵光一现就好了。。。
