#import "../index.typ": template, tufted
#import "@preview/theorion:0.6.0": quote-block
#show: template.with(
  title: "45 块钱买个自定义域名并配置免费图床",
  date: datetime(year: 2026, month: 12, day: 24),
)

= 45 块钱买个自定义域名并配置免费图床

我想给一个 Markdown 编辑器配置一个图床，顺便找个地方同步本地的笔记。结果折腾了大半天，买了一个自己的 `yousa-mirage.com` 域名，迁移了个人主页，给自己开发的包分配了独立的文档域名，重新部署了几个网站，还顺手配置了 CDN 和网站访问统计。

最终，我终于能同步笔记和把图片上传图床了。。。 o(\*￣▽￣\*)ブ 于是记录一下折腾过程，给有类似需求的人提供一些参考。当然，所有这些现在都只需要问 AI，就能得到详细的分步操作方案。要是没有 AI，就得一点一点用搜索引擎搜资料和试错了。

== 缘起

想法起因很简单，我在知乎上刷到了 #link("https://github.com/Ciao1019/ArcMD")[ArcMD] 这个笔记软件，体验后发现非常好，丝滑、轻量、美观、数据库保存、侧边列表和完善的功能，完美符合我对笔记+备忘录软件的需求。

#tufted.margin-note[
  #image("images/arcmd-plugins.png", alt: "ArcMD 的云端同步和图床上传插件")
]
ArcMD 默认划分笔记空间，每个空间的文档用一个数据库保存。相比于 Typora 必须把笔记保存为一个明确的 Markdown 文件，这种模式更适合日常随手记录。因此，配置好在线图床和笔记同步很有必要。这个软件支持在线图床和笔记同步功能且支持使用 R2 存储桶。看到这个我突然想起来，似乎 Cloudflare 上有免费的存储桶用，一问 AI 果然如此。

#link("https://developers.cloudflare.com/r2/")[R2] 是 Cloudflare 提供的对象存储服务，兼容 Amazon S3 API，可以直接使用大量现有的 S3 客户端和工具。对于个人用户而言，它最吸引人的地方自然是相当宽裕的免费额度：

#table(
  columns: 2,
  align: (left, right),
  table.header([项目], [每月免费额度]),
  table.hline(),
  [存储容量], [10 GB · 月],
  [A 类操作（写入、列举等）], [100 万次],
  [B 类操作（读取等）], [1000 万次],
  [公网出站流量], [免费],
)

对于个人图床和纯文本为主的 Markdown 笔记，10 GB 已经相当充裕了。尤其是图床，图片被频繁访问时，通常还需要考虑流量费用，而 R2 在这方面很有优势。

但 AI 同时告诉我说，图床最好绑自己的域名，因为 Cloudflare 自带的 `r2.dev` 公开访问地址有限速，主要用于开发和测试，也不支持缓存。并且，如果从第一天就用自己的域名，之后迁移图床也很方便，不需要再去修改链接。

于是，我要搞一个自己的域名了！

== 45 块买个域名

其实很早之前我就有购买个人域名的想法，只是一直没有什么特别迫切的需求。

我的个人主页此前一直部署在 GitHub Pages 上，地址是 `https://yousa-mirage.github.io`。自己开发的一些包的文档也使用 GitHub Pages 托管，例如 `https://yousa-mirage.github.io/ggtypst/`。既然这次要买域名，干脆就把这些网站一起迁移过去。

域名本身没有太多纠结的地方，我一直使用 `Yousa-Mirage` 这个昵称，对应的 `.com` 域名也没有被注册。我知道 Cloudflare 提供成本价的域名注册，不过有没有更便宜的方案呢？去问问万能的群友好了。

很快，群友给出了推荐方案。#link("https://www.namecheap.com")[Namecheap] 经常有首年优惠，但后续续费价格通常较高；Cloudflare 成本价，续费价格稳定。那结合一下就好了：

#quote-block[
  第一年在 Namecheap 上享受新用户注册优惠，之后再将域名转入 Cloudflare 续费。
]

于是我在 Namecheap 上拿下了 `yousa-mirage.com` 域名，使用优惠后，最终实付人民币 *44.78 元*。支付方面，使用国内银行发行的 Visa 或 Mastercard 银行卡就行。我使用的是招商银行发的万事达借记卡，申请简单、无需换汇，订阅 AI 全靠它，强烈推荐。

#figure(image(
  "images/namecheap-order.png",
  alt: "Namecheap 订单：yousa-mirage.com 注册一年，合计 6.68 美元",
))

等过两个月限制期后，再将域名转入给 Cloudflare，通过 Cloudflare 续费和管理。这部分就留给两个月后的自己了。

就这样，我有了自己的域名：*#link("https://yousa-mirage.com")[yousa-mirage.com]。*

== 将域名交给 Cloudflare 管理

域名虽然注册在 Namecheap，但已经可以使用 Cloudflare 提供的 DNS 解析、CDN 和其他服务。买完域名后，第一件事便是将 DNS 托管到 Cloudflare。

进入 #link("https://dash.cloudflare.com/")[Cloudflare Dashboard]，选择添加现有域名，输入 `yousa-mirage.com`，接着选择 Free 免费计划。Cloudflare 会自动扫描已有的 DNS 记录。由于这是一个刚注册的域名，扫描出来的大部分记录都是 Namecheap 默认提供的域名停放页面和邮件转发服务。确认没有使用这些服务后，就可以清理对应的记录。

随后，Cloudflare 会分配两个 Nameserver 地址，形式类似于

```text
xxxx.ns.cloudflare.com
yyyy.ns.cloudflare.com
```

回到 Namecheap，依次进入 `Domain List → Manage → Nameservers → Custom DNS`，将 Cloudflare 分配的两个 Nameserver 填入并保存。等待一段时间，Cloudflare 控制台中的域名状态就会变成「活动（Active）」。至此，便可以直接在 Cloudflare 中管理这个域名下的 DNS 解析记录了。

=== 小黄云和灰云

在 Cloudflare 中添加 DNS 记录时，会看到一个很有辨识度的云朵图标。

#table(
  columns: 2,
  align: (left, left),
  table.header([代理状态], [工作方式]),
  table.hline(),
  [🟠 Proxied], [流量经过 Cloudflare 代理，可以使用 CDN、缓存和安全防护],
  [☁️ DNS Only], [Cloudflare 只负责域名解析，用户直接连接源服务器],
)

我最终决定尽可能为自己的公开网站使用小黄云。一个很现实的原因是，部分国内用户访问 GitHub Pages 时可能随机存在网络问题，这似乎跟运营商有关。如果通过 Cloudflare 代理，用户可以直接连接 Cloudflare 的边缘节点，再由 Cloudflare 访问 GitHub Pages。另外，开启小黄云后，Cloudflare 的 CDN 就已经开始工作了。对于常见的图片、CSS、JavaScript 等静态资源，Cloudflare 会自动提供缓存服务。

#figure(image("images/dns-records.png", alt: "Cloudflare DNS 记录列表，img 和 ggtypst 子域名显示为已代理"))

== 重新规划个人网站

有了自己的域名之后，就可以考虑如何组织已有的网站了。

之前，我的个人主页、博客、软件包文档在 URL 形式上都处于同一个层级。

```text
yousa-mirage.github.io/
yousa-mirage.github.io/Blog/
yousa-mirage.github.io/ggtypst/
```

但从内容和维护方式上看，博客属于个人主页的一部分，而 ggtypst 这样的软件包有独立的代码仓库、文档和发布周期。比较好的方案是将个人网站的内容继续组织在主域名的不同路径下，将独立项目分配到各自的子域名。

#table(
  columns: 2,
  align: (left, left),
  table.header([用途], [域名]),
  table.hline(),
  [个人主页], link("https://yousa-mirage.com")[yousa-mirage.com],
  [个人博客], link("https://yousa-mirage.com/Blog/")[yousa-mirage.com/Blog/],
  [ggtypst 文档], link("https://ggtypst.yousa-mirage.com")[ggtypst.yousa-mirage.com],
  [其他包文档], [`<r-package>.yousa-mirage.com`],
  [Tufted Blog 示例模板], link("https://tufted-blog.yousa-mirage.com")[tufted-blog.yousa-mirage.com],
  [个人图床], [`img.yousa-mirage.com`],
  [未来的在线工具], [`tools.yousa-mirage.com`],
)

拥有主域名之后，创建这些普通子域名不需要再额外购买域名，基本就是将子域名加入 Cloudflare 的 DNS 列表中即可。这大概也是拥有个人域名之后最让我感到方便的地方。

#figure(image(
  "images/site-architecture.png",
  alt: "网站架构：访客经 Cloudflare 访问各子域名，分别由 GitHub Pages、Workers 和 R2 提供服务，ArcMD 向 R2 上传图片和同步笔记",
))

== 为旧网站配置自定义域名

我的个人主页和 ggtypst 文档原本就已经通过 GitHub Pages 部署，因此完全可以继续沿用原有的构建和部署流程。

=== 个人主页

首先进入个人主页对应的 GitHub 仓库 `Yousa-Mirage.github.io`，打开 `Settings → Pages → Custom domain`，填写自定义域名 `yousa-mirage.com`。保存后，回到 Cloudflare，在 DNS 记录中添加以下内容。

#table(
  columns: 3,
  align: (left, left, left),
  table.header([类型], [名称], [内容]),
  table.hline(),
  [A], [`@`], [`185.199.108.153`],
  [A], [`@`], [`185.199.109.153`],
  [A], [`@`], [`185.199.110.153`],
  [A], [`@`], [`185.199.111.153`],
  [CNAME], [`www`], [`yousa-mirage.github.io`],
)

其中 `@` 表示根域名，四个 IP 地址来自 #link("https://docs.github.com/en/pages/configuring-a-custom-domain-for-your-github-pages-site/managing-a-custom-domain-for-your-github-pages-site")[GitHub Pages 官方文档]。建议第一次配置时，先将这些记录设置为「仅 DNS」，方便 GitHub 检查 DNS 记录并签发 HTTPS 证书。

配置完成后，GitHub Pages 就可以处理根域名与 `www` 子域名之间的重定向。也就是说，#link("https://yousa-mirage.com")[`yousa-mirage.com`] 现在就开始指向我的个人网站了，同时也保持了原来链接的兼容性。

#figure(image("images/github-pages-domain.png", alt: "GitHub Pages 的自定义域名设置，显示 DNS 检查成功并已强制 HTTPS"))

=== 软件包文档网站

以我开发的 #link("https://github.com/Yousa-Mirage/ggtypst")[ggtypst] 包为例，之前的访问链接是挂靠在 `github.io` 下的。我希望将其变为 `ggtypst.yousa-mirage.com`。

在 ggtypst 仓库中，同样进入 `Settings → Pages → Custom domain`，设置自定义域名 `ggtypst.yousa-mirage.com`。然后在 Cloudflare 中添加一条 CNAME 记录。

#table(
  columns: 3,
  align: (left, left, left),
  table.header([类型], [名称], [内容]),
  table.hline(),
  [CNAME], [`ggtypst`], [`yousa-mirage.github.io`],
)

这里有一个细节，CNAME 的目标依然是 `yousa-mirage.github.io`。不需要添加 `/ggtypst/`，也不需要填写完整的 HTTPS 地址。GitHub Pages 会根据访问时使用的域名，将请求分配给对应的仓库。以后每增加一个独立的包文档网站，都可以采用类似的方式。

自定义域名完全生效可能需要等待十几分钟，背后在进行着 DNS 解析生效、GitHub Pages 识别自定义域名和 HTTPS 证书签发 等一系列过程。在此之前，新域名都可能无法访问或被浏览器警告拦截。当时我一顿排查，最后发现解决这个问题最有效的方法其实是先去吃饭😅。

== Cloudflare Workers

除了 GitHub Pages 之外，我之前还在 Cloudflare 上部署过几个 Pages 项目。既然有了新的域名，干脆也一起迁移到目前使用的账户下。

重新创建项目时才发现，Cloudflare 现在已经可以直接通过 Workers 托管静态网站甚至简单的动态网站了。将 Workers 与 GitHub 仓库关联，设置生产分支为 `main` 并开启自动部署后，每次向 `main` 推送更新，都可以自动触发构建和部署。

绑定自定义域名也非常方便。只需要在对应的 Worker 的域页面添加域名即可。直接填写 `tufted-blog.yousa-mirage.com`，Cloudflare 就会自动#link("https://developers.cloudflare.com/workers/configuration/routing/custom-domains/")[创建相应的 DNS 记录并配置证书]，非常简单。

此外，这里也可能会遇到 DNS 缓存问题，导致部署好的子域名一直打不开。解决办法同上，耐心等待即可。

== 终于可以创建存储桶了

绕了一大圈，终于回到了今天最初的目的。

进入 Cloudflare 控制台，找到 *R2 对象存储（R2 Object Storage）*。虽然 R2 提供免费额度，但首次开通时仍然需要绑定支付方式，授权 Cloudflare 在使用量超出免费额度时进行扣费。因此，即使打算一直使用免费额度，也建议关注一下账户的实际用量。这里依然绑定的是上面那张招行万事达卡，并且设置了超出额度 0.5 美元后就自动发邮件提醒（虽然对于个人用途来说这几乎不会遇到）。

=== 创建两个独立的存储桶

我决定将图床和笔记同步分开管理，因为两者的访问需求恰好相反。图床中的图片需要允许任何读者访问，而笔记中的内容显然应该保持私有。使用两个独立的存储桶，可以更加清晰地管理权限，也能够减少误操作带来的风险。

#table(
  columns: 3,
  align: (left, left, left),
  table.header([配置], [个人图床], [笔记同步]),
  table.hline(),
  [Bucket 名称（示例）], [`yousa-images`], [`yousa-notes`],
  [存储类型], [Standard], [Standard],
  [存储位置], [自动], [自动],
  [公开访问], [允许], [禁止],
  [自定义域名], [`img.yousa-mirage.com`], [无],
  [API 密钥], [独立], [独立],
)

在 R2 控制台中点击*创建存储桶*，分别创建两个桶，其他选项保持默认即可。

=== 为图床绑定自定义域名

进入图床对应的存储桶，依次打开 `Settings → Custom Domains → Add`，填写 `img.yousa-mirage.com`。确认后，Cloudflare 会自动添加对应的 DNS 记录。等待域名激活后，假设存储桶中存在一个对象，其路径为 `yousa-images/2026/12/hatsune-miku.png`，那么这张图片就可以通过下面的地址公开访问：

```text
https://img.yousa-mirage.com/2026/12/hatsune-miku.png
```

在 Markdown 中引用也很简单#footnote[可惜我常用的 Typst 没法直接使用图片链接。]：

```markdown
![初音未来](https://img.yousa-mirage.com/2026/12/hatsune-miku.png)
```

至于笔记同步使用的存储桶，保持默认的私有状态即可，不需要绑定任何公开域名。

=== 创建 R2 API 密钥

为了让本地的 Markdown 编辑器能够上传图片和同步笔记，还需要创建 S3 访问凭据。

进入 R2 的概述页面，在账户详细信息中找到 API Tokens，点击 Manage。

创建两个独立的 API Token，分别用于图床和笔记同步。建议选择每个 API Token 仅对指定存储桶生效的对象读写权限，避免直接授予整个 R2 账户的管理权限。

创建成功后，可以获得 `Access Key ID` 和 `Secret Access Key`。同时还可以在控制台中找到 S3 API Endpoint：

```text
https://<ACCOUNT_ID>.r2.cloudflarestorage.com
```

=== 配置图床和同步

接下来就可以打开编辑器，选择 S3 对象存储作为图床服务。

#table(
  columns: 2,
  align: (left, left),
  table.header([配置项], [填写内容]),
  table.hline(),
  [Endpoint], [`https://<ACCOUNT_ID>.r2.cloudflarestorage.com`],
  [Region], [`auto`],
  [Bucket], [`yousa-images`],
  [Access Key ID], [图床对应的 Access Key ID],
  [Secret Access Key], [图床对应的 Secret Access Key],
  [对象路径前缀], [`{year}/{month}`],
  [公开访问域名], [`https://img.yousa-mirage.com`],
)

Endpoint 用于编辑器通过 S3 API 对存储桶进行读写操作；而*“公开访问域名”*用于生成最终插入 Markdown 文档中的图片链接。对象路径前缀则可以根据自己的习惯设置，我比较喜欢按照年月组织图片，方便日后查找和管理。配置完成后，每当直接在 Markdown 文档中粘贴图片时，ArcMD 都会自动将这张图片上传到 `https://img.yousa-mirage.com/{year}/{month}/xxx.png`，并且插入一个图片引用链接。

笔记同步的配置与图床基本一致。只需要配置好 `yousa-notes` 存储桶，就可以实现自动同步。ArcMD 默认使用了 `ArcMD` 作为前缀，从而我们可以有 `yousa-notes/ArcMD`、`yousa-notes/Obsidian` 等各自独立的笔记同步存储。在其他设备上配置相同的存储桶和远端目录前缀，就可以通过编辑器提供的同步功能管理这些笔记。

至此，今天最初的两个需求终于全部解决了。

== 开启网站访问统计

既然已经把网站都接入了 Cloudflare，自然还想知道究竟有多少人在访问我的个人主页，以及自己开发的包文档有没有人看。于是想起了 #link("https://www.cloudflare.com/web-analytics/")[Cloudflare Web Analytics]。之前之所以要给 Tufted 博客模板添加上自定义 JS 参数，就是因为有人要插入 Cloudflare 的 Web Analytics 功能。它提供了一种比较轻量的访问统计方案，不使用 Cookie 和 localStorage 追踪访客，也不会通过浏览器指纹识别个人。能统计如 页面浏览量、访问次数、访问来源、浏览器、操作系统、设备类型、热门页面 等数据。

对于已经开启 Cloudflare 代理的网站，配置过程也很简单。进入 #link("https://dash.cloudflare.com/?to=/:account/web-analytics")[Web Analytics 控制台]，选择 `yousa-mirage.com` 域名，在真实用户度量中选择「启用」。Cloudflare 会自动向符合条件的 HTML 页面注入统计脚本，#link("https://developers.cloudflare.com/web-analytics/faq/")[默认规则还会覆盖同一域名区域下经过代理的子域名]。之后可以通过 Host 筛选器分别查看不同网站的访问情况。整个过程甚至完全不需要修改网站源码。

为了验证统计功能是否正常工作，我打开了 Firefox 的开发者工具，在网络请求中搜索 `beacon`，果然看到了 Cloudflare 注入的脚本，但是。。。

#figure(image("images/beacon-blocked.png", width: 70%, alt: "Firefox 开发者工具中，两个 beacon 请求显示被隐私獾拦截"))

好吧，我开了 Firefox 增强型跟踪保护 + 隐私獾 + uBlock，看来还是有效果的。。。即使不使用 Cookie，统计脚本依然可能被浏览器或者广告拦截插件拦截。看来 Web Analytics 提供的访问量也只能作为参考，说不定连我自己贡献的访问量都统计不到 ( ´ ▽ \` )。

== 总结

总之，折腾了大半天，除了花了 45 块买了一年域名外，其他的服务开销都是 0，包括：Cloudflare DNS、Cloudflare CDN、Cloudflare SSL/TLS、GitHub Pages、Cloudflare Workers、Cloudflare R2、Cloudflare Web Analytics 等等。Cloudflare 真不愧是赛博大善人！

后续主要的固定开销就是每年的域名续费，在 Cloudflare 续费大概每年 75 块钱。其他服务的免费额度应该能够满足相当长一段时间（也可能是永远）的需求。

#line()

折腾下来最大的感受其实是，早就应该给自己买一个域名了。

过去，我的个人网站托管在 GitHub Pages 上，地址里就都带着 `github.io`。另外几个项目部署在 Cloudflare Pages 上，地址里又带着 `pages.dev`。如果有一天决定更换托管平台，之前散落在各个地方的链接就需要重新考虑。

现在有了自己的域名，事情就简单了许多。个人主页可以继续放在 GitHub Pages，博客可以迁移到 Workers，图片可以存储在 R2，未来如果想在自己的服务器上部署一些小工具，也可以为它们分配独立的子域名。至于这些服务背后究竟运行在哪里，访问网站的人并不需要关心。只要我继续持有这个域名，就可以尽可能地保持对外地址的稳定。这对于长期维护个人博客和开源项目而言，或许才是购买域名最有价值的地方。

而且我以前以为一个域名一年最起码也要几百块，没想到只要 $45 + 75 * ("year" - 1)$ 元。早知道这么便宜，我早就买了！

#line()

当然，回顾一下今天的折腾过程，还是觉得有些难绷。

我原本只是想找个地方存几张图片，

结果现在连以后还没写出来的工具该用什么子域名都想好了。
