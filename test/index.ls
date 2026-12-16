# calendar-heatmap 的 test case ( @makechart/viewer 的 mctest )
# 每份資料用自己的種子, 跟產生的先後順序無關
DAY = 864e5
pad2 = (v) -> if v < 10 => "0#v" else "#v"
iso = (t) -> d = new Date(t); "#{d.getUTCFullYear!}-#{pad2 d.getUTCMonth! + 1}-#{pad2 d.getUTCDate!}"

# 從 start 起 n 天, 每天一列 ( 有些天沒有 )
daily = (start, n, seed = 1, skip = 0.1) ->
  rnd = mctest.random seed
  t0 = Date.parse "#{start}T00:00:00Z"
  raw = []
  for i from 0 til n
    if rnd! < skip => continue
    raw.push {date: iso(t0 + i * DAY), v: Math.round(rnd! * 100)}
  raw: raw, binding: {date: {key: \date}, value: {key: \v, unit: \次}}

# 原始事件 ( 一天好幾筆 ), 不同的日期寫法
events = (seed = 2) ->
  rnd = mctest.random seed
  t0 = Date.parse "2026-03-01T00:00:00Z"
  fmts = [iso, ((t) -> iso(t).replace(/-/g, '/')), ((t) -> d = new Date(t); "#{d.getUTCFullYear!}年#{d.getUTCMonth! + 1}月#{d.getUTCDate!}日")]
  raw: [0 til 300].map (i) ->
    t = t0 + Math.floor(Math.pow(rnd!, 1.5) * 120) * DAY
    {when: fmts[i % 3](t), amt: Math.round(rnd! * 50)}
  binding: {date: {key: \when}, value: {key: \amt}}

mctest.suite do
  size: [640, 260]
  normalize: [[/calheat-grad-[a-z0-9]+/g, "calheat-grad-x"]]
  data:
    year: daily "2025-01-01", 365
    two: daily "2024-06-01", 540, 3
    short: daily "2026-01-20", 40, 4, 0
    events: events!
    count: -> d = events!; delete d.binding.value; d
  cases:
    * name: "year", data: \year
    * name: "monday", data: \year, config: {week-start: \monday}
    * name: "two-years", data: \two, size: [640, 400]
    * name: "range:data", data: \two, config: {range: \data}
    * name: "short:data", data: \short, config: {range: \data}
    * name: "events:mean", data: \events, config: {aggregate: \mean, range: \data}
    * name: "count", data: \count, config: {range: \data}
    * name: "classes", data: \year, config: {heat: {scale: \quantile, steps: 5}}
    * name: "legend:right", data: \year, config: {legend: {position: \right}}
    * name: "dots-border", data: \year, config: {cell: {shape: \circle}, month: {border: {show: true}}}
    * name: "vertical", data: \year, size: [320, 640], config: {direction: \vertical}
    * name: "vertical:two", data: \two, size: [480, 560], config: {direction: \vertical, month: {border: {show: true}}}
    * name: "labels:none", data: \year, config: {weekday: {label: \none}, month: {label: false}, year: {label: false}}
    * name: "weekday:all", data: \year, config: {weekday: {label: \all}}
    * name: "small", data: \year, size: [300, 120]
    # 圖表自己的範例資料 ( 說明卡與樣式縮圖用 )
    * name: "sample", data: (-> {raw: [], binding: {}}), steps: (c) -> d = c.mod.sample!; c.set-raw d.raw, d.binding
    * name: "empty", data: -> {raw: [], binding: {date: {key: \date}, value: {key: \v}}}
    * name: "update", data: \year, steps: (c) -> d = daily "2025-04-01", 90, 8; c.set-raw d.raw, d.binding
    * name: "click", data: \events, config: {range: \data}
      steps:
        * (c, ctx) -> ctx.root.querySelectorAll('.day')[20].dispatchEvent new MouseEvent(\click, {bubbles: true})
        * (c, ctx) -> ctx.wait 450
