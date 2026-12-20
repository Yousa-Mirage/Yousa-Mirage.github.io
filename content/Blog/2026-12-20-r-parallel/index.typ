#import "../index.typ": template, tufted
#import "@preview/theorion:0.6.0": quote-block
#show: template.with(
  title: "Parallel Computing in R: What We Learned After Running 1011 Benchmarks",
  author: "Yousa Mirage",
  description: "A hands-on comparison of parallel, future, mirai, purrr, mizu and mori",
  date: datetime(year: 2026, month: 12, day: 20),
  tags: ("R", "Benchmark"),
  lang: "en",
  extra-info: "This English version is translated by AI from the Chinese original.",
)

#tufted.margin-note[
  #link("./zh.html")[中文版在这里。]
]

= Parallel Computing in R: What We Learned After Running 1011 Benchmarks

Suppose you have written a custom function in R and used `lapply()` to apply it to a set of data, only to find that it takes all night to run. By default, R computes on a single core in a single process. You know your computer has 8 cores and your server has 72, so you start searching for "R parallel".

Then you are buried under a pile of packages: `parallel`, `foreach`, `future`, `furrr`, and, in recent years, `futurize`, `mirai`, `purrr::in_parallel()`, `mizu` and `mori`. Every package says it is simple and efficient, so *what actually sets them apart? Which one should I use? What is the simplest way to parallelize my task?*

This post answers these questions with real benchmarks. I designed several typical kinds of tasks (heavy computation, many small tasks, uneven durations, shared large data, and so on), timed 7 common ways of writing parallel code more than a thousand times with 1 to 32 workers, and used single-process `lapply()` as the baseline. The overall conclusion is:

#quote-block[
  *In most ordinary parallel computing tasks, these packages are almost equally fast.* What really makes the difference is not the package itself but three often-overlooked things: *how tasks are chunked, how tasks are distributed, and how data is transferred*.

  In most cases, adding a single `futurize()` after your existing code is enough to parallelize it. If task durations vary, `mirai_map()` or `purrr::in_parallel()` is recommended. If you run parallel computations on large data, sharing memory with `mori::share()` avoids the heavy cost of copying the data.
]

== 1. Getting started in five minutes: several ways to do the same thing

Suppose we have a slow function that we need to call once for each of 1 to 8:

```r
slow_sqrt <- function(x) {
  Sys.sleep(1)   # pretend there is one second of computation here
  sqrt(x)
}

lapply(1:8, slow_sqrt)   # single process: 8 seconds
```

=== parallel in base R: the classic, ready out of the box

`parallel` ships with R and offers two paths. The first is *fork*: it copies the current R process directly, and the child processes naturally inherit all variables and loaded packages, so the code looks exactly like `lapply()`. The price is that Windows does not support fork.

```r
library(parallel)
mclapply(1:8, slow_sqrt, mc.cores = 4)  # 2 seconds on Linux / macOS
```

The second is the *socket cluster (PSOCK)*: it starts several brand-new R processes and communicates with them over network connections. It is cross-platform, but the new processes are "blank slates", so you have to send over the packages and variables they need yourself (`clusterExport()`, `clusterEvalQ()`).

```r
cl <- makeCluster(4)
parLapply(cl, 1:8, slow_sqrt)
stopCluster(cl)
```

Since R 4.5, `mirai` has officially become part of base R. Just write `makeCluster(4, type = "MIRAI")` and the underlying layer switches to mirai's communication layer, with no changes to the rest of the code.

=== futureverse: add a `futurize()` after your existing code

The core idea of `future` is to separate "what to do" from "where to do it". The code only describes the computation to parallelize, and the backend is decided by `plan()`. Its biggest selling point is *automatic dependency detection*: future works out which global variables and packages a function uses and sends them along to every worker.

In the past, using future meant remembering a set of "counterpart functions": `lapply()` becomes `future.apply::future_lapply()`, `purrr::map()` becomes `furrr::future_map()`, and `foreach` needs doFuture. In 2026, the author of future released *futurize*, which simplifies this step as well: *without changing a single character of your existing code, just append a `futurize()` to parallelize it*.

```r
library(futurize)                      # loads future automatically
plan(multisession, workers = 4)        # start 4 R processes in the background

y <- lapply(1:8, slow_sqrt) |> futurize()
y <- purrr::map(1:8, slow_sqrt) |> futurize()
```

`futurize()` rewrites the preceding call into its parallel counterpart and then runs it. It supports not only loop functions such as `lapply()` and `map()`, but also `foreach`, `plyr`, `pbapply`, BiocParallel and a number of domain-specific packages. For example, bootstraps from the boot package can be sped up directly:

```r
b <- boot(city, ratio, R = 999, stype = "w") |> futurize()
```

Dozens of packages such as caret, glmnet, lme4, mgcv and DESeq2 are also on the supported list. The full list is available from `futurize_supported_packages()`. If you already use these packages, this is probably the easiest way to make your code run in parallel.

To switch to fork or mirai underneath, just change `plan()` to `plan(multicore)` or `plan(future.mirai::mirai_multisession)`, and the computation code does not need to change at all.

=== mirai: light, fast, explicit

`mirai` is the fastest-growing parallel framework of the past two years. It uses `daemons()` to start a set of persistent background processes, and tasks are distributed to them by a scheduling thread in the main process called the dispatcher:

```r
library(mirai)
daemons(4)

m <- mirai_map(1:8, slow_sqrt)
m[]          # wait for and retrieve the results (a list)
m[.flat]     # or flatten them straight into a vector

daemons(0)   # shut down
```

`mirai_map()` immediately returns a task object while the computation runs in the background, and `[]` is the step that "waits for the results". The biggest difference from future is this: *mirai does not guess dependencies for you*. External variables used in the function must be passed in explicitly, otherwise the worker simply cannot find them:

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

This looks like a hassle, but in return you get more control, since what is passed to the child workers is exactly the data you specified.

=== `purrr::in_parallel()`: mirai inside `map()`

purrr 1.3 formally supports `in_parallel()` and brings in mirai as a direct dependency. Underneath it is mirai, while the syntax is entirely purrr's:

```r
library(purrr)
mirai::daemons(4)

map(1:8, in_parallel(\(x) slow_sqrt(x), slow_sqrt = slow_sqrt))
map_dbl(1:8, in_parallel(\(x) x + shift, shift = shift))
```

As with mirai, externally defined variables it depends on must be passed explicitly, and everything the function needs has to be written out as named arguments to `in_parallel()`.

=== mizu: the new shared-memory process pool

`mizu` is a new package that appeared only recently. Its workers exchange tasks through shared memory, and idle workers "steal" work from other workers' queues (work-stealing).

```r
pool <- mizu::mizu_pool(n_workers = 4)
m <- mizu::mizu_map(.pool = pool, .x = 1:8, .f = slow_sqrt)
mizu::mizu_collect(m)
mizu::mizu_pool_stop(pool)
```

=== mori: no computation, just "stop copying the data"

`mori` itself does no parallel computation, it does only one thing: it puts a large object into shared memory so that all parallel workers read the same copy of the data instead of each making its own. Its usage comes down to a single function:

```r
big <- mori::share(big_data_frame)   # then use it like an ordinary data frame

mirai_map(
  1:8,
  function(i, d) sum(d[[i]]),
  .args = list(d = big)
)[]
```

The object returned by `share()` can be passed as usual to parallel backends such as mirai, future or PSOCK clusters.

=== Summary

#figure(caption: [Basic characteristics of each approach])[
  #table(
    columns: 4,
    align: left,
    table.header([Approach], [Where workers come from], [How dependencies reach workers], [Default task distribution]),
    table.hline(),
    [`mclapply()`], [Fork of the current process], [Inherited automatically], [Round-robin (pre-assigned)],
    [`parLapply()`], [New R processes], [Exported manually], [Contiguous chunks, one per worker],
    [futurize / future], [Decided by `plan()`], [Detected automatically], [Contiguous chunks, one per worker],
    [`mirai_map()`], [Persistent background processes], [Explicit `.args`], [Dynamic, element by element],
    [`in_parallel()`], [Persistent background processes], [Explicit named arguments], [Dynamic, element by element],
    [mizu], [Shared-memory process pool], [Function arguments], [Work-stealing],
  )
] <tbl-summary>

== 2. About the tests

The tests ran on a compute node of a Slurm server cluster. The node has two Intel Xeon Platinum 8452Y CPUs, and our test job used 36 of their cores and 64 GB of memory. Every approach and every task size ran in a fresh R process, starting the workers and the actual computation were timed separately, and the actual timing was repeated 3 to 5 times, taking the median. Every backend used its own default behaviour, with no extra tuning.

== 3. Test 1: heavy computation, everyone is equal

This is the most typical scenario that is "worth parallelizing": every task takes a good while to compute, and the tasks are independent of each other. Examples include the thousands of resamples of a bootstrap, each fold of cross-validation, each parameter set of a simulation study, or fitting one model per gene.

*Test design:* 128 identical pure-R computation tasks, each taking about 0.95 seconds on a single core, about 121 seconds in total in a single process. Each approach then ran them with 1, 2, 4, 8, 16 and 32 workers.

#figure(
  caption: [Speedup on heavy computation tasks. The dashed line is the ideal case (speedup = number of workers).],
)[
  #image("images/heavy-en.svg")
]

Whatever the parallel backend, the speedup grows almost linearly with the number of workers. With 8 workers every approach is 7.9 to 8.0 times faster, and with 16 it is 15.3 to 15.9 times faster. At 32 workers they all drop together to around 26 to 28 times. This loss probably comes from other load on the server's shared node and from scheduling cores across CPUs, and has nothing to do with the packages themselves. At 32 workers, the fastest, mizu (4.35 seconds), and the slowest, purrr (4.73 seconds), differ by less than 9%.

Waiting-type tasks behave the same way, for example calling a web API or querying a database. Simulated with 400 tasks that each wait 10 milliseconds: the ideal time with 8 workers is 0.5 seconds, and every approach lands between 0.51 and 0.59 seconds.

#quote-block[
  *Conclusion of test 1:* when tasks are heavy and even enough, just pick the package that is simplest to use. The parallel overhead is completely drowned out by the long computation.
]

== 4. Test 2: 100,000 small tasks, the overhead shows

Sometimes each task is light, there are just a lot of them: a small transformation on each of 100,000 rows, a simple metric for each user, or a function that takes only a few microseconds applied over a long vector. Many people's first reaction is "lots of tasks, perfect for parallelism".

*Test design:* apply `x + 1` to each of 100,000 numbers. Single-process `lapply()` needs only *0.04 seconds*, about 0.4 microseconds per element. We used 8 workers and tested two ways of writing it: handing the 100,000 elements directly to the parallel function ("default"), and first splitting them by hand into 8 chunks so that each worker processes one whole chunk ("manual chunking").

#figure(
  caption: [100,000 tiny tasks, 8 workers. The x-axis is on a log scale; the vertical line is the time of single-process lapply.],
)[
  #image("images/tiny-en.svg")
]

This is where the results get interesting. With the default usage of `mirai_map()` and `purrr::in_parallel()`, this task, which takes 0.04 seconds in a single process, runs for more than 8 seconds, *200 times* slower than a single process.

The reason is hidden in the last column of the #link(<tbl-summary>)[summary table at the start]. By default mirai dispatches tasks element by element, so 100,000 elements means 100,000 rounds of "pack, send, compute, pack, send back". Each round trip takes about 80 microseconds, 200 times the computation itself. This style of dispatch costs nothing in test 1, because 80 microseconds is negligible next to a 1-second task, but here it becomes the entire overhead.

The defaults of future and `parLapply()` do much better (0.06 to 0.2 seconds), because by default they cut the tasks into large chunks, one per worker.

The fix is simple: *chunk it yourself*. Cut the 100,000 elements into 8 parts, give each worker a whole part, and process it inside the worker with an ordinary `lapply()`:

```r
chunks <- split(x, cut(seq_along(x), 8, labels = FALSE))
res <- mirai_map(
  chunks,
  function(chunk, f) lapply(chunk, f),
  .args = list(f = f)
)[]
res <- unlist(res, recursive = FALSE)
```

After chunking, mirai and purrr leap from the slowest to the fastest group (about 0.015 seconds), 2.5 to 3 times faster than a single process.

mizu shines in this round: *even without chunking it needs only 0.03 seconds*. It passes tasks through shared memory, so the communication overhead per task is far lower than going through sockets, which is exactly what it was designed for.

#quote-block[
  *Conclusion of test 2:* if a single task takes only a few milliseconds or less, the communication overhead of parallelism takes over. When using mirai or `in_parallel()`, remember to chunk by hand first. Of course, such tasks may not need parallelism at all.
]

== 5. Test 3: tasks of uneven length, scheduling decides the winner

The durations of real tasks are often uneven. When fitting models by group, some groups have ten thousand rows and others ten; in a parameter sweep, some parameter combinations take a long time to converge; in batch file processing, files come in all sizes. Moreover, these tasks are often *sorted*: groups by sample size, files by size, parameter grids by n from small to large.

*Test design:* 256 tasks with exponentially distributed durations (a few very long, most short), sorted from shortest to longest. About 130 seconds in total in a single process.

First, a schematic shows where the problem lies. Suppose there are 4 workers and 32 such tasks:

#figure(
  caption: [Schematic: 32 tasks sorted by ascending duration, distributed to 4 workers. The taller the bar, the later that worker finishes; the overall time depends on the tallest bar.],
)[
  #image("images/sched-demo-en.svg")
]

With sequential contiguous chunks, the last worker gets all the large tasks, while the other three finish early and sit idle waiting for it. Round-robin breaks up the large tasks, and dynamic dispatch lets idle workers pick up the next task at any time.

The measured results are similar to the schematic:

#figure(
  caption: [Uneven tasks: speedup as the number of workers changes. The dashed lines are theoretical values calculated directly from the task durations.],
)[
  #image("images/unbalanced-en.svg")
]

The backends fall into two groups:

- *Sequential contiguous chunking*, as in future and `parLapply()`: 32 workers give only a *6.4 times* speedup, using 32 cores to do the work of 6.
- *Round-robin or dynamic dispatch*, as in `mclapply()`, `mirai_map()`, `purrr::in_parallel()` and mizu: 32 workers give a *16 to 18 times* speedup.

The measured points fall almost exactly on the theoretical dashed lines, which shows that the gap here comes entirely from the scheduling method and has nothing to do with the quality of the packages' implementations. The good result of `mclapply()` actually involves some luck: it hands the tasks to the workers in turn, which happens to break up the sorted large tasks. Dynamic dispatch does not reach 32 times either, because the largest tasks come last and start too late. If the large tasks are submitted first, a calculation from the task durations shows that the 32 workers can be kept busy almost until they all finish together, getting closer to the theoretical result.

The good news is that every framework has a ready-made switch:

```r
# futurize / future: schedule each element separately
lapply(x, f) |> futurize(scheduling = Inf)
future_lapply(x, f, future.scheduling = Inf)
future_map(x, f, .options = furrr_options(scheduling = Inf))

# parallel: the load-balancing version. Note that parLapplyLB() also chunks by the
# number of workers by default, so chunk.size = 1 must be set explicitly for it to really work
parLapplyLB(cl, x, f, chunk.size = 1)

# any dynamic-dispatch framework: submit the large tasks first
o <- order(expected_cost, decreasing = TRUE)
res <- mirai_map(x[o], f)[]
res <- res[order(o)]
```

#quote-block[
  *Conclusion of test 3:* when task durations are uneven, "how tasks are distributed" matters far more than "who distributes them". With futurize or future, turn on `scheduling = Inf`; with dynamic-dispatch frameworks such as mirai, put the large tasks first wherever possible.
]

== 6. Test 4: one large dataset, eight copies

Suppose you have a 1 GB data frame and want to analyse it many times by column, by group or by parameter, with every task reading this data. This is a common parallel scenario in data analysis.

*Test design:* 16 tasks, each summing one column of the data frame. The computation itself is light, and a single process handles the 1 GB of data in only 0.29 seconds, so this test measures almost nothing but the cost of "sending the data to the workers". We used 8 workers and tested each approach in two ways, passing the data normally and sharing it first with `mori::share()`.

#figure(
  caption: [1 GB of data, 16 tasks, 8 workers. Red dots: passing the data directly; blue dots: sharing it first with `mori::share()`. The x-axis is on a log scale; the vertical line is the single-process time.],
)[
  #image("images/data-en.svg")
]

When the data is passed directly, the 0.29-second computation becomes 6 to 12 seconds: the PSOCK cluster takes 12 seconds, mirai and purrr about 9 seconds, and future about 6 to 8 seconds. Almost all of this time is spent serializing 1 GB of data, sending it out over sockets, and deserializing it on the workers. mizu itself exchanges data through shared memory and needs only 0.8 seconds even when the data is passed directly, but it does not save any memory.

The memory cost is even more striking:

#figure(caption: [Extra memory used when passing 1 GB of data directly (PSS, relative to the baseline after startup)])[
  #table(
    columns: 3,
    align: (left, right, right),
    table.header([Approach], [Time (s)], [Extra memory (GB)]),
    table.hline(),
    [purrr::in\_parallel], [9.67], [12.4],
    [mirai\_map], [9.31], [12.3],
    [future (mirai backend)], [8.09], [11.1],
    [mizu], [0.81], [10.2],
    [future (multisession)], [5.90], [7.3],
    [parLapply (PSOCK)], [12.13], [7.1],
  )
]

Each of the 8 workers gets its own copy of the data, so the extra memory is at least 7 GB, and over 12 GB for mirai and purrr. Fork is the exception: `mclapply()` needs only 0.06 seconds and almost no extra memory, because forked child processes share the parent process's memory directly. This is a unique advantage of fork on Linux.

*The arrival of mori lets the other approaches enjoy the benefits of shared memory too.* After spending about 0.26 seconds to run `mori::share()` once, the socket-based approaches all drop to 0.04 to 0.13 seconds, on a par with fork and tens to over three hundred times faster than passing the data directly. The extra memory also drops to essentially zero, since the workers only get a reference to the shared memory, and there is still only one copy of the actual data in memory. The code change is a single line:

```r
data <- mori::share(data)   # the rest of the code stays the same
```

It works with mirai, future and PSOCK clusters, with no need to switch parallel frameworks.

#quote-block[
  *Conclusion of test 4:* the larger the data, the more easily the cost of "passing the data" exceeds the computation itself. In most scenarios, `mori::share()` is currently the easiest option, achieving shared memory between processes with a single line of code and greatly reducing the cost of passing the data.
]

== 7. The invisible cost: starting workers

None of the timings so far *include* the time to start the workers, because it is a one-off cost unrelated to the tasks themselves. I tested this cost separately on a MacBook Air M5: each approach started 2, 4 and 8 workers and ran one empty task, each time in a fresh R process, repeated 5 times, taking the median.

#figure(caption: [Time to start the workers and complete one empty task on a MacBook Air M5 (median of 5 runs).])[
  #image("images/setup-en.svg")
]

Fork is almost free: `mclapply()` starts 8 workers in only 0.01 seconds, because it just copies the current process. All the other approaches start brand-new R processes and load the required packages. With 8 workers, PSOCK and mizu take about 0.13 to 0.15 seconds, mirai about 0.2 seconds, `in_parallel()` about 0.23 seconds and future about 0.3 to 0.43 seconds.

An overhead of under 1 second is nothing to worry about for long-running computations. But if starting the workers is written into a function that is called repeatedly, for example calling `plan()` and then shutting it down on every call, this overhead gets multiplied by the number of calls. So the recommendations are:

- *Start once, reuse many times.* Call `daemons()` or `plan()` at the top of the main script, and do not start and stop workers repeatedly inside loops or frequently called functions.
- When planning resources, *count the memory of the workers themselves*: each idle worker takes about 45 to 75 MB.

Note that on servers or clusters where the R packages are installed on a network file system, every worker has to load its packages over the network, and the startup overhead can be much larger.

== 8. Two ways of writing code that silently slow it down

R automatically compiles functions into bytecode before running them (JIT compilation), which makes pure-R loops several times faster. This happens completely automatically, and normally nobody notices it. But in the two very common parallel patterns below, automatic compilation does not happen: the code still runs and the results are still correct, it is just several times slower, without any warning.

Note that only *your own functions that contain many R-level loops* are affected, such as simulation studies, custom iterative algorithms, and element-by-element processing code. Code that mainly calls vectorized functions (`sum()`, `sort()`) or package functions (`lm()`, glmnet, lme4) is not affected, because its time is already spent in compiled code. The workers of PSOCK, futurize, mirai and mizu are brand-new R processes and are not affected either.

=== Case 1: running custom functions directly on a fork backend

We define a loop function and hand it directly to `mclapply()`, or write an anonymous function directly inside `mclapply()`. This is the most natural way to write it. The `multicore` backend of future is also based on fork, so the same applies. For example, code like this:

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

*Why it gets slower:* a function is only compiled when it is called for the first time, and with `mclapply()` the first call happens in the forked child process. #link("https://github.com/wch/r-source/blob/4bc70a1e0070259f2a548f5a068b55ac8124b8f5/src/library/parallel/R/unix/mcfork.R#L33-L36")[R deliberately turns off automatic compilation in forked child processes] to avoid every child process compiling the same functions again. As a result, the function runs uncompiled in every child process. Measured on a MacBook Air, the same loop function was about *5 times* slower because of this (0.44 seconds versus 0.09 seconds).

The workaround is simple as well, just compile the function by hand before forking.

```r
f <- compiler::cmpfun(f)        # compile it once by hand
mclapply(x, f, mc.cores = 8)
```

But if `f` also calls other computation functions, compiling only `f` itself is not enough. In that case you can enable automatic compilation in the child workers by hand:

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

Calling `f` once in the main process beforehand has the same effect. If the function comes from an installed package, it was already compiled when the package was installed, so this problem does not arise either.

=== Case 2: passing a heavy helper function to `purrr::in_parallel()`

Following the purrr documentation, you pass a function containing many loops into `in_parallel()` as a dependency and call it only once per element, for example running one simulation per element:

```r
map(
  1:1000,
  in_parallel(
    \(i) run_sim(i),
    run_sim = run_sim
  )
)
```

*Why it gets slower:* `in_parallel()` relies on the carrier package to package the function and its dependencies and send them to the workers. When packaging, carrier puts the function into a new environment, and in R, changing a function's environment discards its existing bytecode. On the worker, R only compiles such functions on their second call, but every element gets a fresh copy, which never gets past its first call. Measured on a laptop, it was about *5 times* slower (0.45 seconds versus 0.08 seconds).

I think this is not an intentional design but a side effect of how carrier packages functions. Until it is fixed, there are two ways to work around it:

```r
# Option 1: put the function in a list before passing it in; carrier does not modify functions inside a list
map(
  1:1000,
  in_parallel(
    \(i) f[[1]](i),
    f = list(run_sim)
  )
)

# Option 2: use mirai_map() directly, which does not change the function's environment
mirai_map(
  1:1000,
  \(i, run_sim) run_sim(i),
  .args = list(run_sim = run_sim)
)[]
```

All of the earlier test results avoided the effects of these two unexpected cases.

== 9. So which one should I use?

Back to the opening question. Based on these test results, my conclusion is: *look at the task first, then choose how to write it.*

- *Heavy tasks with even durations* (simulation, bootstrap, cross-validation, etc.): just add a `futurize()` after your existing `lapply()`, `map()` or `boot()`, with almost no changes to the code.
- *Many light tasks*: first ask whether you really need parallelism. If you really do, `futurize()` is again recommended, since by default it cuts the tasks into large chunks and is not dragged down by the communication overhead of dispatching them one by one.
- *Uneven task durations*: use the mirai family (`mirai_map()` or `purrr::in_parallel()`), so that idle workers can pick up the next task at any time; if you can estimate the durations, submit the heavier tasks first.
- *Sharing one large dataset*: whichever approach you use, add one line of `mori::share()` for the data to be shared.

In short, parallel computing in R is mature enough, and the speed differences between the packages are small; what really determines speed is how you chunk the tasks, how you distribute them, and how you transfer the data.

Full benchmark scripts and raw data: #link("https://github.com/Yousa-Mirage/r-parallel-test")[Yousa-Mirage/r-parallel-test].
