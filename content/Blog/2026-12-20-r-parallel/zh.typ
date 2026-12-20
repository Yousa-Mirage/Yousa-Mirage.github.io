#import "../index.typ": template, tufted
#import "@preview/theorion:0.6.0": quote-block
#show: template.with(
  title: "R 语言并行计算：跑完 1011 次测试之后，我们了解了什么",
  author: "天然純真",
  description: "parallel、future、mirai、purrr、mizu 与 mori 的实测比较",
  date: datetime(year: 2026, month: 12, day: 20),
  tags: ("R", "Benchmark"),
)

#tufted.margin-note[
  #link("./")[The English version is available here.]
]

= R 语言并行计算：跑完 1011 次测试之后，我们了解了什么

假如你在 R 里写了一个自定义计算函数，使用 `lapply()` 将它应用到一组数据上，结果发现它要跑一整晚。R 默认是单核单进程计算的。你知道电脑有 8 个核、服务器有 72 个核，于是开始搜索"R 并行"。

然后你会被一堆包淹没：`parallel`、`foreach`、`future`、`furrr`，近年来又出现了 `futurize`、`mirai`、`purrr::in_parallel()`、`mizu` 和 `mori`。每个包都说自己简单又高效，那么*它们到底有什么区别？我该用哪个？该怎么最简单地让我的任务并行化？*

这篇文章用实际测试来回答这个问题。我设计了几类典型任务（重计算、大量小任务、耗时不均、共享大数据等），用 7 种常见的并行写法，从 1 到 32 个 worker 做了上千次计时，并以单进程 `lapply()` 作为对照。整体结论是：

#quote-block[
  *在大多数普通的并行计算任务里，这些包几乎一样快。*真正拉开差距的不是包本身，而是三件经常被忽略的事：*任务怎么切、任务怎么分、数据怎么传*。

  大多数情况，只需要给原来的代码后加一行 `futurize()`，就能实现并行化。如果任务之间耗时不均，那么推荐使用 `mirai_map()` 或 `purrr::in_parallel()`。如果是在大型数据上运行并行计算，那么使用 `mori::share()` 共享内存可以避免复制数据的大量开销。
]

== 一、五分钟上手：同一件事的几种写法

假设我们有一个慢函数，要对 1 到 8 分别调用一次：

```r
slow_sqrt <- function(x) {
  Sys.sleep(1)   # 假装这里有一秒钟的计算
  sqrt(x)
}

lapply(1:8, slow_sqrt)   # 单进程：8 秒
```

=== base R 的 parallel：最经典，开箱即用

`parallel` 随 R 一起安装，提供两条路径。第一条是 *fork*：直接复制当前 R 进程，子进程天然继承所有变量和已加载的包，所以写起来和 `lapply()` 一模一样。代价是 Windows 不支持 fork。

```r
library(parallel)
mclapply(1:8, slow_sqrt, mc.cores = 4)  # Linux / macOS 上 2 秒
```

第二条是 *socket 集群（PSOCK）*：启动若干个全新的 R 进程，通过网络连接和它们通信。它跨平台，但新进程是"一张白纸"，需要的包和变量都要你自己送过去（`clusterExport()`、`clusterEvalQ()`）。

```r
cl <- makeCluster(4)
parLapply(cl, 1:8, slow_sqrt)
stopCluster(cl)
```

从 R 4.5 开始，`mirai` 正式进入了 base R 中。只要写成 `makeCluster(4, type = "MIRAI")`，底层就会换成 mirai 的通信层，其余代码不用改。

=== futureverse：在原来的代码后面接一个 `futurize()`

`future` 的核心思想是把“做什么”和“在哪做”分开。代码里只描述要并行的计算，后端由 `plan()` 决定。它最大的卖点是*自动识别依赖*：函数里用到了哪些全局变量和包，future 会自己找出来、一起送到每个 worker 上。

过去用 future 要记住一套"对应函数"：`lapply()` 换成 `future.apply::future_lapply()`，`purrr::map()` 换成 `furrr::future_map()`，`foreach` 要配 doFuture。2026 年，future 的作者推出了 *futurize*，把这一步也简化了：*原来的代码一个字不改，只需要在后面接一个 `futurize()` 就能实现并行化*。

```r
library(futurize)                      # 会自动加载 future
plan(multisession, workers = 4)        # 后台启动 4 个 R 进程

y <- lapply(1:8, slow_sqrt) |> futurize()
y <- purrr::map(1:8, slow_sqrt) |> futurize()
```

`futurize()` 会把前面的调用改写成对应的并行版本再执行。它支持的不只是 `lapply()` 和 `map()` 这类循环函数，还有 `foreach`、`plyr`、`pbapply`、BiocParallel，以及一批领域包。比如 boot 包的 bootstrap 也能直接加速：

```r
b <- boot(city, ratio, R = 999, stype = "w") |> futurize()
```

caret、glmnet、lme4、mgcv、DESeq2 等几十个包也在支持列表里。完整列表可以用 `futurize_supported_packages()` 查看。如果你本来就在用这些包，这大概是让代码并行起来最省事的办法。

想换成 fork 或 mirai 做底层，只需把 `plan()` 改成 `plan(multicore)` 或 `plan(future.mirai::mirai_multisession)`，计算代码完全不用改。

=== mirai：轻、快、显式

`mirai` 是近两年发展最快的并行框架。它用 `daemons()` 启动一组常驻的后台进程，任务由主进程中一个叫 dispatcher 的调度线程分发给它们：

```r
library(mirai)
daemons(4)

m <- mirai_map(1:8, slow_sqrt)
m[]          # 等待并取回结果（列表）
m[.flat]     # 或者直接拍平成向量

daemons(0)   # 关闭
```

`mirai_map()` 会立刻返回一个任务对象，计算则在后台进行，`[]` 才是"等结果"的那一步。和 future 最大的不同是：*mirai 不会替你猜依赖*。函数里用到的外部变量必须显式传进去，否则 worker 上根本找不到：

```r
shift <- 10
mirai_map(1:8, function(x) x + shift)[]
#> Error: object 'shift' not found

mirai_map(
  1:8,
  function(x, shift) x + shift,
  .args = list(shift = shift)
)[]
```

这看起来麻烦，但换来的是更可控，传给子 worker 的就是你显式指定的数据。

=== `purrr::in_parallel()`：把 mirai 装进 `map()`

purrr 1.3 正式支持了 `in_parallel()`，并将 mirai 作为直接依赖引入。它的底层就是 mirai，写法则完全是 purrr 的：

```r
library(purrr)
mirai::daemons(4)

map(1:8, in_parallel(\(x) slow_sqrt(x), slow_sqrt = slow_sqrt))
map_dbl(1:8, in_parallel(\(x) x + shift, shift = shift))
```

和 mirai 一样，依赖的外部定义的变量要显式传，函数需要的东西都要作为 `in_parallel()` 的命名参数写出来。

=== mizu：新来的共享内存进程池

`mizu` 是最近才出现的新包。它的 worker 通过共享内存交换任务，空闲的 worker 会去"偷"别人队列里的活（work-stealing）。

```r
pool <- mizu::mizu_pool(n_workers = 4)
m <- mizu::mizu_map(.pool = pool, .x = 1:8, .f = slow_sqrt)
mizu::mizu_collect(m)
mizu::mizu_pool_stop(pool)
```

=== mori：不做计算，而是"别再复制数据了"

`mori` 本身不做并行计算，它只做一件事：把一个大对象放进共享内存，让所有并行 worker 直接读同一份数据，而不是各自复制一份。用法只有一个函数：

```r
big <- mori::share(big_data_frame)   # 之后像普通数据框一样使用

mirai_map(
  1:8,
  function(i, d) sum(d[[i]]),
  .args = list(d = big)
)[]
```

`share()` 返回的对象可以照常传给 mirai、future 或 PSOCK 集群等并行后端。

=== 小结

#figure(caption: [各方案的基本特点])[
  #table(
    columns: 4,
    align: left,
    table.header([方案], [worker 从哪来], [依赖怎么到 worker], [默认怎么分任务]),
    table.hline(),
    [`mclapply()`], [fork 当前进程], [自动继承], [轮流分配（预分配）],
    [`parLapply()`], [新 R 进程], [手动 export], [按 worker 数切成连续大块],
    [futurize / future], [由 `plan()` 决定], [自动识别], [按 worker 数切成连续大块],
    [`mirai_map()`], [常驻后台进程], [显式 `.args`], [逐个元素动态分发],
    [`in_parallel()`], [常驻后台进程], [显式命名参数], [逐个元素动态分发],
    [mizu], [共享内存进程池], [函数参数], [工作窃取],
  )
] <tbl-summary>

== 二、测试说明

测试跑在一台 Slurm 服务器集群的计算节点上，节点配有两颗 Intel Xeon Platinum 8452Y，我们的测试作业使用其中 36 个核心和 64 GB 内存。每种写法、每个任务规模都在全新的 R 进程里运行，启动 worker 和正式计算分开计时，正式计时重复 3 到 5 次取中位数。每个后端都使用自己的默认行为，不做额外调优。

== 三、测试一：重计算任务，大家都一样

这是最典型的"值得并行"的场景：每个任务都要算上好一会儿，任务之间互相独立。比如 bootstrap 的上千次重抽样，交叉验证的每一折，模拟研究里的每组参数，或者对每个基因各拟合一个模型等任务。

*测试方案：*128 个完全相同的纯 R 计算任务，每个在单核上运行约 0.95 秒，单进程总共约 121 秒。然后让各个方案分别用 1、2、4、8、16、32 个 worker 来跑。

#figure(caption: [重计算任务的加速比。虚线是理想情况（加速比 = worker 数）。])[
  #image("images/heavy-zh.svg")
]

无论用什么并行后端，worker 数和加速比都几乎线性增长。8 个 worker 时所有方案都加速 7.9 到 8.0 倍，16 个时 15.3 到 15.9 倍。到了 32 个 worker，大家一起掉到 26 到 28 倍左右。这部分损失可能来自服务器共享节点上的其他负载，以及跨 CPU 的多核调度问题，和包本身无关。32 个 worker 下，最快的 mizu（4.35 秒）和最慢的 purrr（4.73 秒）相差不到 9%。

等待型的任务也是一样，例如调用网络 API 或查询数据库。使用 400 个各等 10 毫秒的任务来模拟：8 个 worker 的理想耗时是 0.5 秒，所有方案都落在 0.51 到 0.59 秒之间。

#quote-block[
  *测试一的结论：*任务够重、够均匀时，选用起来最简单的那个包就行。并行开销被长时间的计算完全淹没了。
]

== 四、测试二：十万个小任务，开销现形

有时任务本身很轻，只是数量多：对十万行数据各做一次小变换，对每个用户算一个简单指标，或者把一个只需几微秒的函数套在一个长向量上。很多人的第一反应是"任务多，正好并行"。

*测试方案：*对 10 万个数字各做一次 `x + 1`。单进程 `lapply()` 只需要 *0.04 秒*，也就是每个元素约 0.4 微秒。我们用 8 个 worker，分别测试两种写法：直接把 10 万个元素交给并行函数（"默认"），以及先手动切成 8 块、每个 worker 处理一整块（"手动分块"）。

#figure(caption: [10 万个微小任务，8 个 worker。横轴是对数刻度；竖线是单进程 lapply 的耗时。])[
  #image("images/tiny-zh.svg")
]

结果有趣起来了。用 `mirai_map()` 和 `purrr::in_parallel()` 的默认写法，这个单进程 0.04 秒的任务要跑 8 秒多，比单进程慢了 *200 倍*。

原因藏在#link(<tbl-summary>)[开头小结表格]的最后一列。mirai 默认逐个元素分发任务，10 万个元素就是 10 万次"打包、发送、计算、打包、送回"。每一次往返大约 80 微秒，是计算本身的 200 倍。这种分发方式在测试一中毫无代价，因为 80 微秒相对 1 秒的任务可以忽略不计，到了这里却成了全部的开销。

future 和 `parLapply()` 的默认表现好得多（0.06 到 0.2 秒），因为它们默认就会按 worker 数把任务切成大块。

解决办法很简单：*自己分块*。把 10 万个元素切成 8 份，每个 worker 拿一整份，在 worker 内部用普通的 `lapply()` 处理：

```r
chunks <- split(x, cut(seq_along(x), 8, labels = FALSE))
res <- mirai_map(
  chunks,
  function(chunk, f) lapply(chunk, f),
  .args = list(f = f)
)[]
res <- unlist(res, recursive = FALSE)
```

分块之后，mirai 和 purrr 从最慢一跃成为最快的一组（约 0.015 秒），是单进程的 2.5 到 3 倍快。

mizu 在这一关表现亮眼：*不分块也只要 0.03 秒*。它通过共享内存传递任务，每个任务的通信开销远低于走 socket，这正是它的设计初衷。

#quote-block[
  *测试二的结论：*如果单个任务只需要几毫秒甚至更短，并行的通信开销就会喧宾夺主。用 mirai 或 `in_parallel()` 时，记得先手动分块。当然，这种任务也许根本不需要并行。
]

== 五、测试三：有快有慢的任务，调度决定胜负

真实任务的耗时往往参差不齐。按组拟合模型时，有的组一万行，有的组十行；参数扫描时，某些参数组合要迭代很久才收敛；批量处理文件时，文件有大有小。并且，这些任务经常是*排过序的*：组按样本量排好，文件按大小排好，参数网格按 n 从小到大排好。

*测试方案：*256 个任务，耗时服从指数分布（少数任务很长，多数很短），并且按耗时从短到长排列。单进程总共约 130 秒。

先用一张示意图看看问题出在哪。假设有 4 个 worker、32 个这样的任务：

#figure(
  caption: [示意图：32 个按耗时升序排列的任务分给 4 个 worker。柱子越高，这个 worker 越晚收工；整体耗时取决于最高的那根。],
)[
  #image("images/sched-demo-zh.svg")
]

按顺序连续切块时，最后一个 worker 拿到了所有的大任务，其他三个早早收工，干等着它。轮流分配会把大任务打散，动态分发则让空闲的 worker 随时领取下一个任务。

实测结果和示意图结果相似：

#figure(caption: [有快有慢的任务：加速比随 worker 数的变化。虚线是根据任务耗时直接算出的理论值。])[
  #image("images/unbalanced-zh.svg")
]

各种后端方案被分成两组：

- *按顺序连续切块*的 future 和 `parLapply()`：32 个 worker 只得到 *6.4 倍*加速，用 32 个核干了 6 个核的活。
- *轮流分配或动态分发*的 `mclapply()`、`mirai_map()`、`purrr::in_parallel()` 和 mizu：32 个 worker 得到 *16 到 18 倍*加速。

实测点几乎都落在理论虚线上，说明这里的差距完全来自调度方式，和包的实现质量无关。`mclapply()` 的好成绩其实有运气成分：它按任务顺序依次分配给几个 worker，恰好把排好序的大任务打散了。动态分发也没有达到 32 倍，因为最大的任务排在最后，开始得太晚。如果把大任务排到前面提交，按任务耗时计算，则几乎能把 32 个 worker 同时填满，进一步接近理论效果。

好消息是，每个框架都有现成的开关：

```r
# futurize / future：每个元素单独调度
lapply(x, f) |> futurize(scheduling = Inf)
future_lapply(x, f, future.scheduling = Inf)
future_map(x, f, .options = furrr_options(scheduling = Inf))

# parallel：负载均衡版本。注意 parLapplyLB() 默认也会按 worker 数切块，
# 必须显式设 chunk.size = 1 才真正起作用
parLapplyLB(cl, x, f, chunk.size = 1)

# 任何动态分发的框架：大任务先提交
o <- order(expected_cost, decreasing = TRUE)
res <- mirai_map(x[o], f)[]
res <- res[order(o)]
```

#quote-block[
  *测试三的结论：*任务耗时不均匀时，"怎么分"比"用谁分"重要得多。用 futurize 或 future 时打开 `scheduling = Inf`；用 mirai 等动态分发框架时，尽量把大任务放在前面。
]

== 六、测试四：一份大数据，八份拷贝

假如有一个 1 GB 的数据框，想按列、按组或按参数对它做很多次分析，每个任务都要读这份数据。这是数据分析里常见的并行场景。

*测试方案：*16 个任务，每个任务对数据框的某一列求和。计算本身很轻，单进程处理 1 GB 数据只要 0.29 秒，所以这个测试几乎只测"把数据送到 worker"的代价。我们用 8 个 worker，每个方案都分别测普通传数据和先用 `mori::share()` 共享两种方式。

#figure(
  caption: [1 GB 数据，16 个任务，8 个 worker。红点：直接传数据；蓝点：先用 `mori::share()` 共享。横轴是对数刻度；竖线是单进程耗时。],
)[
  #image("images/data-zh.svg")
]

直接传数据时，0.29 秒的计算变成了 6 到 12 秒：PSOCK 集群要 12 秒，mirai 和 purrr 约 9 秒，future 约 6 到 8 秒。这些时间几乎全部花在序列化 1 GB 数据、通过 socket 发出去、再在 worker 上反序列化。mizu 本身通过共享内存交换数据，直接传也只要 0.8 秒，但内存并没有省下来。

内存的代价更直观：

#figure(caption: [直接传 1 GB 数据时的额外内存占用（PSS，相对启动后的基线）])[
  #table(
    columns: 3,
    align: (left, right, right),
    table.header([方案], [耗时（秒）], [额外内存（GB）]),
    table.hline(),
    [purrr::in\_parallel], [9.67], [12.4],
    [mirai\_map], [9.31], [12.3],
    [future (mirai 后端)], [8.09], [11.1],
    [mizu], [0.81], [10.2],
    [future (multisession)], [5.90], [7.3],
    [parLapply (PSOCK)], [12.13], [7.1],
  )
]

8 个 worker 各拿一份数据拷贝，额外内存最少也有 7 GB，mirai 和 purrr 超过 12 GB。fork 是例外：`mclapply()` 只要 0.06 秒，额外内存接近零，因为 fork 出来的子进程直接共享父进程的内存。这是 fork 在 Linux 上的独特优势。

*mori 的出现让其他方案也能享受到共享内存的好处。*先花约 0.26 秒执行一次 `mori::share()`，之后基于 socket 的方案都降到 0.04 到 0.13 秒，和 fork 相当，比直接传数据快几十到三百多倍。额外内存也基本归零，worker 拿到的只是共享内存的引用，内存中的真实数据仍然只有一份。代码上的改动只有一行：

```r
data <- mori::share(data)   # 其余代码不变
```

它对 mirai、future 和 PSOCK 集群都有效，不需要换并行框架。

#quote-block[
  *测试四的结论：*数据越大，"传数据"的成本越容易超过计算本身。在大部分场景下，使用 `mori::share()` 是现在最省事的办法，仅需一行代码就能实现多进程间的共享内存，从而大大降低传数据的代价。
]

== 七、看不见的成本：启动 worker

前面所有的计时都*不包括*启动 worker 的时间，因为它是一次性的开销，和任务本身无关。我在 MacBook Air M5 上对这笔开销进行了单独测试：每种写法启动 2、4、8 个 worker 并跑完一个空任务，每次都在全新的 R 进程里进行，重复 5 次取中位数。

#figure(caption: [在 MacBook Air M5 上启动 worker 并完成一个空任务所需的时间（5 次的中位数）。])[
  #image("images/setup-zh.svg")
]

fork 几乎是免费的：`mclapply()` 启动 8 个 worker 只要 0.01 秒，因为它只是复制当前进程。其他写法都要启动全新的 R 进程并加载所需的包，8 个 worker 时，PSOCK 和 mizu 约 0.13 到 0.15 秒，mirai 约 0.2 秒，`in_parallel()` 约 0.23 秒，future 约 0.3 到 0.43 秒。

不到 1 秒的开销，对于长时间计算任务来说可以不必在意。但如果把启动 worker 写进了一个会被反复调用的函数里，比如每次调用都 `plan()` 一次再关掉，这笔开销就会被乘以调用次数。所以推荐：

- *启动一次，反复使用。*在主脚本开头调用 `daemons()` 或 `plan()`，不要在循环或频繁调用的函数里反复启停。
- 规划资源时*算上 worker 本身的内存*：每个空闲 worker 约占 45 到 75 MB。

需要注意的是，在服务器或集群上，如果 R 包装在网络文件系统上，每个 worker 都要通过网络加载包，启动开销可能会大得多。

== 八、两种会让代码悄悄变慢的写法

R 会在函数运行前自动把它编译成字节码（JIT 编译），纯 R 循环因此能快好几倍。这件事完全自动，平时没人会注意到它。但在下面两种很常见的并行写法里，自动编译不会发生：代码照样能跑、结果也正确，只是慢了好几倍，而且没有任何提示。

注意，只有*自己写的、包含大量 R 层面循环的函数*会受影响，比如模拟研究、自定义迭代算法、逐元素处理的代码。主要调用向量化函数（`sum()`、`sort()`）或包里函数（`lm()`、glmnet、lme4）的代码不受影响，因为时间本来就花在已编译的代码里。PSOCK、futurize、mirai、mizu 的 worker 是全新的 R 进程，也不受影响。

=== 情况一：fork 后端中直接运行自定义函数

我们定义好一个循环函数，直接交给 `mclapply()`，或者把匿名函数直接写在 `mclapply()` 里。这是最自然的写法。future 的 `multicore` 后端同样基于 fork，情况相同。例如这样的代码：

```r
loop1 <- function(n) {
  s <- 0
  for (i in seq_len(n)) {
    s <- s + sqrt(i)
  }
  s
}

mclapply(c(5e6, 5e6), loop1, mc.cores = 2)
```

*为什么会变慢：*函数要在第一次被调用时才会被编译，而用 `mclapply()` 时，第一次调用发生在 fork 出来的子进程里。#link("https://github.com/wch/r-source/blob/4bc70a1e0070259f2a548f5a068b55ac8124b8f5/src/library/parallel/R/unix/mcfork.R#L33-L36")[R 有意在 fork 的子进程中关闭了自动编译]，这是为了避免每个子进程重复编译同一批函数。结果函数在每个子进程里都以未编译的形式运行。在 MacBook Air 上实测，同一个循环函数因此慢了约 *5 倍*（0.44 秒对比 0.09 秒）。

绕开方式也很简单，在 fork 之前手动编译好函数即可。

```r
f <- compiler::cmpfun(f)        # 手动编译一次
mclapply(x, f, mc.cores = 8)
```

但如果 `f` 中还包含其他计算函数的调用，只编译 `f` 本身是不够的。此时可以手动在子 worker 中启用自动编译：

```r
g <- function(n) {
  s <- 0
  for (i in seq_len(n)) {
    s <- s + sqrt(i)
  }
  s
}
f <- function(n) g(n) + 1

mclapply(
  x,
  function(i) {
    compiler::enableJIT(3)
    f(i)
  },
  mc.cores = 8
)
```

在主进程里事先调用一次 `f` 也有同样的效果。如果函数来自一个已安装的包，它在安装时就已经编译好了，也不会有这个问题。

=== 情况二：`purrr::in_parallel()` 传入重计算的辅助函数

按 purrr 文档的写法，把一个包含大量循环的函数作为依赖传进 `in_parallel()`，并且每个元素只调用它一次，比如每个元素跑一次模拟：

```r
map(
  1:1000,
  in_parallel(
    \(i) run_sim(i),
    run_sim = run_sim
  )
)
```

*为什么会变慢：*`in_parallel()` 依靠 carrier 包把函数和它的依赖打包送到 worker。打包时，carrier 会把函数放进一个新的环境，而在 R 里，改变函数的环境会丢掉它已有的字节码。到了 worker 上，R 对这类函数要等到第二次调用才会编译，但每个元素都会拿到一份新拷贝，永远停在第一次调用。在笔记本上实测慢了约 *5 倍*（0.45 秒对比 0.08 秒）。

我认为这不是有意的设计，而是 carrier 打包方式带来的副作用。在修复之前，有两种绕开的写法：

```r
# 写法一：把函数装进 list 再传入，carrier 不会改动 list 里的函数
map(
  1:1000,
  in_parallel(
    \(i) f[[1]](i),
    f = list(run_sim)
  )
)

# 写法二：直接用 mirai_map()，它不会改动函数的环境
mirai_map(
  1:1000,
  \(i, run_sim) run_sim(i),
  .args = list(run_sim = run_sim)
)[]
```

前面测试的结果都避免了这两种意外情况的影响。

== 九、那么，到底该用哪个？

回到开头的问题，基于这些测试结果，我的结论是：*先看任务，再选写法。*

- *任务重、耗时均匀*（模拟、bootstrap、交叉验证等）：直接在原来的 `lapply()`、`map()` 或 `boot()` 后面加一个 `futurize()`，代码几乎不用改。
- *任务多而轻*：先想想是不是真的需要并行。如果真的需要，同样建议用 `futurize()`，它默认会把任务切成大块，不会被逐个分发的通信开销拖垮。
- *任务耗时不均*：用 mirai 系（`mirai_map()` 或 `purrr::in_parallel()`），让空闲的 worker 随时领取下一个任务；能预估耗时的话，把更重的任务排在前面提交。
- *共享一份大数据*：不管用哪种写法，都给需要共享的数据加一行 `mori::share()`。

总之，R 的并行计算已经足够成熟，它们之间的速度差距很小；真正决定快慢的，是你怎么切任务、怎么分任务、怎么传数据。

完整的测试脚本和原始数据：#link("https://github.com/Yousa-Mirage/r-parallel-test")[Yousa-Mirage/r-parallel-test]。
