#import "tufted-lib/tufted.typ" as tufted

#let template = tufted.tufted-web.with(
  website-title: "天然純真 / Yousa Mirage",
  author: "天然純真",
  description: "天然純真的个人网站，随便写一点东西。",
  website-url: "https://yousa-mirage.github.io/",
  header-links: (
    "/": "Home",
    "/Blog/": "Blog",
    "/Entry": "Entry",
    "/Work/": "Work",
    "/About/": "About",
  ),
  header-elements: (
    [岁岁年年 叠于我身 皆循时光 逝而不返],
  ),
  footer-elements: (
    [无常之物 有常之物 时至今日 悉数于此],
    [Powered by #link("https://github.com/Yousa-Mirage/Tufted-Blog-Template")[Tufted-Blog-Template]],
  ),
  feed-dir: ("Blog/",),
  fonts: (
    // 正文：英文 Source Serif 4
    "Source Serif 4": "https://cdn.jsdelivr.net/npm/@fontsource-variable/source-serif-4@5/opsz.css",
    "Source Serif 4 Italic": "https://cdn.jsdelivr.net/npm/@fontsource-variable/source-serif-4@5/opsz-italic.css",
    // 正文：中文思源宋体
    "Noto Serif SC": "https://cdn.jsdelivr.net/npm/@fontsource/noto-serif-sc@5/index.css",
    "Noto Serif SC Bold": "https://cdn.jsdelivr.net/npm/@fontsource/noto-serif-sc@5/700.css",
    // 首页边注：刘建毛草
    "Liu Jian Mao Cao": "/assets/fonts/LiuJianMaoCao-Regular.ttf",
  ),
)
