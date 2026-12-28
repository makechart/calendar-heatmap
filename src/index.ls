module.exports =
  pkg:
    name: '@makechart/calendar-heatmap', version: '0.0.1'
    # lite: 不帶 d3 的 base. 補間走 chart.anim, 可以逐格錄影 ( 見 @plotdb/chart utils/anim )
    extend: {name: "@makechart/base", version: "^0.2.2", path: "lite/index.html"}
    dependencies: []
    i18n:
      "zh-TW":
        "count": "筆數"
        "date": "日期"
        "steps": "步數"
  init: ({root, context, t, pubsub}) ->
    pubsub.fire \init, mod: mod {context, t}

svgns = "http://www.w3.org/2000/svg"
DAY = 864e5
mk = (p, tag, cls) ->
  n = document.createElementNS svgns, tag
  if cls => n.setAttribute \class, cls
  p.appendChild n
  n

palettes =
  sequential: {name: "greens", colors: <[#d6f0d0 #9be9a8 #40c463 #30a14e #216e39]>}
  diverging: {name: "rdbu", colors: <[#2166ac #67a9cf #f7f7f7 #ef8a62 #b2182b]>}

# 給編輯器看的: 格子一律依數值上色, 頂層 palette 沒有作用, 顏色由 heat 的色票決定
pal-inactive = <[diverging sequential]>.map (hm) ->
  when: if hm == \diverging => {cfg: {'heat.mode': \diverging}} else {}
  use: "heat.#hm"
  reason:
    en: "cells are colored by value, so their colors come from heat / #hm; this palette has no effect"
    "zh-TW": "依數值上色，顏色由 heat 的 #hm 色票決定；這組色盤沒有作用"

# ---------------------------------------------------------------- 時間
#
# 一律用 UTC 算 ( 同 gantt ): 資料裡的日期是「牆上的時間」, 不該因為看的人在哪個時區就差一天.

# Date.UTC 會把 0 ~ 99 年當成 1900 年代, 所以年份另外設
mkdate = (y, m = 0, d = 1) ->
  t = new Date 0
  t.setUTCFullYear y, m, d
  t.setUTCHours 0, 0, 0, 0
  t.getTime!

# 回傳那一天 0 時的毫秒, 認不得或只寫到年 / 月的回傳 null
from-number = (n) ->
  if !isFinite(n) => return null
  # 試算表的日期序號 ( 1900 系統 ): 20000 ~ 80000 約是 1954 ~ 2119 年
  if n >= 20000 and n < 80000 => return Math.floor(n - 25569) * DAY
  # epoch 毫秒
  if Math.abs(n) >= 1e11 => return Math.floor(n / DAY) * DAY
  null
parse-day = (v) ->
  if !(v?) => return null
  if v instanceof Date => return (if isNaN(v.getTime!) => null else mkdate(v.getFullYear!, v.getMonth!, v.getDate!))
  if typeof(v) == \number => return from-number v
  s = "#v".trim!
  if !s => return null
  if /^-?\d+(\.\d+)?$/.test(s) => return from-number +s
  # 中文寫法: 2026年1月5日 -> 2026-1-5
  s = s.replace(/\s*年\s*/, '-').replace(/\s*月\s*/, '-').replace(/\s*[日號号]\s*/, ' ').trim!.replace(/-$/, '')
  m = /^(-?\d{1,6})[-\/.](\d{1,2})[-\/.](\d{1,2})(?:(?:T|\s+)(\d{1,2}):(\d{2})(?::(\d{2})(?:\.\d+)?)?)?\s*(Z|[+-]\d{2}:?\d{2})?$/i.exec s
  if m and +m.2 <= 12 and +m.3 <= 31 =>
    # 帶時區的時間先換成 UTC 的那一刻再取日期; 沒帶時區的就是那一天
    if m.4? and m.7 and m.7.toUpperCase! != \Z =>
      z = /([+-])(\d{2}):?(\d{2})/.exec m.7
      t = mkdate(+m.1, +m.2 - 1, +m.3) + (+m.4 * 60 + +m.5) * 6e4
      t -= (if z.1 == '-' => -1 else 1) * (+z.2 * 60 + +z.3) * 6e4
      return Math.floor(t / DAY) * DAY
    return mkdate +m.1, +m.2 - 1, +m.3
  # 只寫到年或月的不是某一天
  if /^-?\d{1,6}(?:[-\/.]\d{1,2})?$/.test(s) => return null
  d = new Date s
  if isNaN(d.getTime!) => return null
  mkdate d.getFullYear!, d.getMonth!, d.getDate!

ymd = (t) -> d = new Date(t); [d.getUTCFullYear!, d.getUTCMonth!, d.getUTCDate!, d.getUTCDay!]
pad2 = (v) -> if v < 10 => "0#v" else "#v"
MONTH = en: <[Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec]>
WEEKDAY = en: <[Sun Mon Tue Wed Thu Fri Sat]>, zh: <[日 一 二 三 四 五 六]>

# ---------------------------------------------------------------- 顏色 ( 與 heatmap 相同 )
to-rgb = (c, ldcolor) ->
  c = c.value or c
  if typeof(c) == \string and m = /^#([0-9a-f]{3}|[0-9a-f]{6})$/i.exec c.trim! =>
    h = m.1
    if h.length == 3 => h = h.split('').map(-> it + it).join('')
    return [0 1 2].map (i) -> parseInt h.substr(i * 2, 2), 16
  try
    o = ldcolor.rgb c
    return [o.r, o.g, o.b].map -> Math.round it
  catch e
    return [128, 128, 128]
rgb-str = (c) -> "rgb(#{c.map(-> Math.round(it) >? 0 <? 255).join(',')})"
ramp = (cs) -> (t) ->
  if !(cs and cs.length) => return [200, 200, 200]
  if cs.length == 1 => return cs.0
  t = (if isNaN(t) => 0 else t) >? 0 <? 1
  x = t * (cs.length - 1)
  i = Math.floor(x) <? (cs.length - 2)
  f = x - i
  [0 1 2].map (k) -> cs[i][k] + (cs[i + 1][k] - cs[i][k]) * f
rank = (vs) -> (x) ->
  n = vs.length
  if n < 2 => return 0.5
  if x <= vs.0 => return 0
  if x >= vs[n - 1] => return 1
  [lo, hi] = [0, n - 1]
  while hi - lo > 1
    m = (lo + hi) .>>. 1
    if vs[m] <= x => lo = m else hi = m
  a = lo
  while a > 0 and vs[a - 1] == vs[lo] => a--
  b = lo
  while b < n - 1 and vs[b + 1] == vs[lo] => b++
  i = if vs[lo] == x => (a + b) / 2 else lo + (x - vs[lo]) / ((vs[lo + 1] - vs[lo]) or 1)
  i / (n - 1)
unrank = (vs) -> (t) ->
  n = vs.length
  if !n => return 0
  if n == 1 => return vs.0
  x = (t >? 0 <? 1) * (n - 1)
  i = Math.floor(x) <? (n - 2) >? 0
  vs[i] + (vs[i + 1] - vs[i]) * (x - i)
heat = (vs, c, ldcolor) ->
  if !vs.length => return null
  e = c.exponent or 0.5
  tf = switch c.scale
  | \log => (x) -> (if x < 0 => -1 else 1) * Math.log10(1 + Math.abs(x))
  | \pow => (x) -> (if x < 0 => -Math.pow(-x, e) else Math.pow(x, e))
  | \quantile => rank vs
  | otherwise => (x) -> x
  [lo, hi] = [vs.0, vs[* - 1]]
  div = c.mode == \diverging
  cc = c.center or {}
  center = if !div => null
  else if cc.mode == \manual => (cc.value or 0)
  else if cc.mode == \mean => vs.reduce(((a, b) -> a + b), 0) / vs.length
  else
    m = vs.length / 2
    if vs.length % 2 => vs[Math.floor m] else (vs[m - 1] + vs[m]) / 2
  if div and c.symmetric != false =>
    r = Math.max(Math.abs(tf(hi) - tf(center)), Math.abs(tf(center) - tf(lo)))
    [tlo, thi] = [tf(center) - r, tf(center) + r]
  else [tlo, thi] = [tf(lo), tf(hi)]
  tc = if div => tf(center) else null
  steps = Math.round(c.steps or 0)
  t = (v) ->
    x = tf v
    r = if !div => (if thi == tlo => 0.5 else (x - tlo) / (thi - tlo))
    else if x < tc => 0.5 * (x - tlo) / ((tc - tlo) or 1)
    else 0.5 + 0.5 * (x - tc) / ((thi - tc) or 1)
    r = r >? 0 <? 1
    if steps > 1 => r = Math.min(steps - 1, Math.floor(r * steps)) / (steps - 1)
    r
  pal = if div => c.diverging else c.sequential
  cs = ((pal and pal.colors and pal.colors.length and pal.colors) or palettes[if div => \diverging else \sequential].colors)
    .map -> to-rgb it, ldcolor
  inv = switch c.scale
  | \log => (x) -> (if x < 0 => -1 else 1) * (Math.pow(10, Math.abs(x)) - 1)
  | \pow => (x) -> (if x < 0 => -1 else 1) * Math.pow(Math.abs(x), 1 / e)
  | \quantile => unrank vs
  | otherwise => (x) -> x
  {t, color: ramp(cs), div, inv, tlo, thi, tc, steps}
luma = (c) -> (0.299 * c.0 + 0.587 * c.1 + 0.114 * c.2) / 255

aggregate = (vs, how) ->
  if how == \count => return vs.length
  vs = vs.filter -> typeof(it) == \number and isFinite(it)
  if !vs.length => return null
  switch how
  | \mean => vs.reduce(((a, b) -> a + b), 0) / vs.length
  | \min => Math.min.apply Math, vs
  | \max => Math.max.apply Math, vs
  | otherwise => vs.reduce(((a, b) -> a + b), 0)

# 固定種子的亂數 ( mulberry32 ), 範例資料每次都一樣
rand = (seed) -> ->
  seed := (seed + 0x6D2B79F5) .|. 0
  t = seed
  t = Math.imul(t .^. (t .>>>. 15), t .|. 1)
  t = t .^. (t + Math.imul(t .^. (t .>>>. 7), t .|. 61))
  ((t .^. (t .>>>. 14)) .>>>. 0) / 4294967296

mod = ({context, t}) ->
  {chart, ldcolor} = context
  {format, anim: {join}} = chart.utils
  # 跟 chart._lng 同一套 ( 見 gantt ): i18n module -> <html lang> -> en
  lng = ->
    i = if block? and block.i18n and block.i18n.module => block.i18n.module else null
    (if i => (i.language or i.lng) else null) or
      (if document? => document.documentElement.lang else '') or \en
  is-zh = -> /^zh/i.test(lng!)

  # 一年每天的步數: 週末多、冬天少, 偶爾整天沒記錄
  sample: ->
    r = rand 11
    raw = []
    start = mkdate 2025, 0, 1
    for i from 0 til 365
      d = start + i * DAY
      [y, m, day, wd] = ymd d
      if r! < 0.04 => continue
      season = 0.75 + 0.25 * Math.sin((i / 365 - 0.2) * 2 * Math.PI)
      week = if wd in [0 6] => 1.35 else 1
      o = {}
      o[t \date] = "#y-#{pad2 m + 1}-#{pad2 day}"
      o[t \steps] = Math.round(8000 * season * week * (0.5 + r!))
      raw.push o
    raw: raw
    binding:
      date: {key: t(\date)}
      value: {key: t(\steps)}

  styles:
    * id: \default, name: {en: "Default", "zh-TW": "預設"}, config: {}
    # 依名次分成 5 級 ( 像 GitHub 的貢獻圖 )
    * id: \classes, name: {en: "Classes", "zh-TW": "分級"}
      config: heat: {scale: \quantile, steps: 5}
    # 圓點, 畫出月份的邊界
    * id: \dots, name: {en: "Dots", "zh-TW": "圓點"}
      config: cell: {shape: \circle}, month: {border: {show: true}}
    # 直式: 一週一列, 由上往下, 適合窄的版面
    * id: \vertical, name: {en: "Vertical", "zh-TW": "直式"}
      config: direction: \vertical
  config: chart.utils.config.from({
    preset: \default
    tip: \tip
  }) <<< {
    palette: {} <<< chart.utils.config.preset.default.palette <<< {inactive: pal-inactive}
    aggregate: type: \choice, values: <[sum mean count min max]>, default: \sum, desc: {en: "how several rows on the same day are combined; without a value field, days count rows", "zh-TW": "同一天有好幾列時如何合併；沒有綁數值時，每天的值是列數"}
    range: type: \choice, values: <[year data]>, default: \year, desc: {en: "year: whole calendar years, one block per year; data: one block from the first to the last day in the data", "zh-TW": "year：整個年度，一年一塊；data：從資料的第一天到最後一天，畫成一塊"}
    direction: type: \choice, values: <[horizontal vertical]>, default: \horizontal, desc: {en: "horizontal: weeks run left to right; vertical: weeks run top to bottom, for narrow layouts", "zh-TW": "horizontal：一週一欄，由左往右；vertical：一週一列，由上往下，適合窄的版面"}
    week-start: type: \choice, values: <[sunday monday]>, default: \sunday, desc: {en: "first day of the week", "zh-TW": "每週的第一天"}
    heat:
      mode: type: \choice, values: <[sequential diverging]>, default: \sequential, desc: {en: "sequential: one ramp from low to high; diverging: two colors on either side of a center value", "zh-TW": "sequential：由低到高一條色階；diverging：以中點分成兩側，各用一種顏色"}
      scale: type: \choice, values: <[linear log pow quantile]>, default: \linear, desc: {en: "how values map to colors; quantile uses ranks, so skewed data still spreads over the whole ramp", "zh-TW": "數值對應到顏色的方式；quantile 依名次，偏斜的資料也會用到整條色階"}
      exponent: type: \number, default: 0.5, min: 0.1, max: 5, step: 0.1, desc: {en: "exponent of the pow scale", "zh-TW": "pow 色階的指數"}
      center:
        mode: type: \choice, values: <[median mean manual]>, default: \median, desc: {en: "center of the diverging colors: the median, the mean, or the value below ( manual )", "zh-TW": "雙極色階的中點：中位數、平均，或用下面指定的值 ( manual )"}
        value: type: \number, default: 0, desc: {en: "center value when the center mode is manual", "zh-TW": "中點設為 manual 時的中點數值"}
      symmetric: type: \boolean, default: true, desc: {en: "use the same distance on both sides of the center, so equal shades mean equally far from it", "zh-TW": "中點兩側用相同的距離，同樣深的顏色代表離中點一樣遠"}
      steps: type: \number, default: 0, min: 0, max: 12, step: 1, desc: {en: "number of color classes; 0 keeps the colors continuous", "zh-TW": "色階分成幾級；0 表示連續"}
      sequential: type: \palette, default: palettes.sequential, desc: {en: "colors used in sequential mode", "zh-TW": "sequential 模式用的色票"}
      diverging: type: \palette, default: palettes.diverging, desc: {en: "colors used in diverging mode", "zh-TW": "diverging 模式用的色票"}
      empty: type: \color, default: \#ebedf0, desc: {en: "color of days without data; transparent leaves them blank", "zh-TW": "沒有資料的日子的顏色；transparent 表示留白"}
    cell:
      shape: type: \choice, values: <[rect circle]>, default: \rect, desc: {en: "shape of the day cells", "zh-TW": "每一天的格子形狀"}
      gap: type: \number, default: 2, min: 0, max: 20, step: 0.5, desc: {en: "space between days ( px )", "zh-TW": "日子之間的間距 ( px )"}
      radius: type: \number, default: 2, min: 0, max: 50, step: 0.5, desc: {en: "corner radius of the day cells ( px )", "zh-TW": "格子的圓角半徑 ( px )"}
      max: type: \number, default: 40, min: 4, max: 200, step: 1, desc: {en: "largest size of a day cell ( px ), so short ranges don't fill the whole chart with huge cells", "zh-TW": "格子最大多大 ( px )，範圍短的時候格子才不會大到佔滿整張圖"}
    month:
      label: type: \boolean, default: true, desc: {en: "show month names", "zh-TW": "顯示月份名稱"}
      border:
        show: type: \boolean, default: false, desc: {en: "outline each month", "zh-TW": "畫出每個月的邊界"}
        color: type: \color, default: \currentColor
        width: type: \number, default: 1, min: 0, max: 10, step: 0.5
    weekday:
      label: type: \choice, values: <[alternate all none]>, default: \alternate, desc: {en: "weekday names: alternate shows every other day, all shows all seven, none hides them", "zh-TW": "星期的名稱：alternate 隔一天標一個，all 全部標，none 不標"}
    year:
      label: type: \boolean, default: true, desc: {en: "show the year of each block", "zh-TW": "顯示每一塊的年份"}
    font: chart.utils.config.from({preset: \font})
    legend:
      enabled: type: \boolean, default: true, desc: {en: "show the color scale", "zh-TW": "顯示色條"}
      position: type: \choice, values: <[bottom right]>, default: \bottom
      format: type: \format, default: \.3s, desc: {en: "number format of the color scale labels", "zh-TW": "色條刻度的數值格式"}
  }
  tabinfo: chart.utils.config.tabinfo({tip: \tip}) <<<
    heat: desc: {en: "the color scale that turns values into day colors", "zh-TW": "把數值轉成每天顏色的色階"}
    "heat/center": desc: {en: "the center value of the diverging color scale", "zh-TW": "雙極 ( diverging ) 色階的中點"}
    cell: desc: {en: "shape, size and spacing of the day cells", "zh-TW": "每天的格子的形狀、大小與間距"}
    month: desc: {en: "month names and borders", "zh-TW": "月份名稱與邊界"}
    "month/border": desc: {en: "lines around each month", "zh-TW": "每個月外圍的邊線"}
    weekday: desc: {en: "weekday names", "zh-TW": "星期的名稱"}
    year: desc: {en: "the year of each block", "zh-TW": "每一塊的年份"}
    font: desc: {en: "font of the month, weekday and year labels", "zh-TW": "月份、星期與年份標籤的字型"}
    legend: desc: {en: "the color scale", "zh-TW": "色條"}
  dimension:
    # 有 N 才不會被核心當成數字解析掉 ( 2026-01-05 會變成 2026 ); 日期由 parse 自己讀
    date: {type: \TONR, name: "date", priority: 1}
    value: {type: \R, name: "value", priority: 2}

  init: ->
    @g = Object.fromEntries <[view scale]>.map ~> [it, @layout.get-group it]
    @g.cell = mk @g.view, \g, \cells
    @g.border = mk @g.view, \g, \borders
    @g.border.style.pointerEvents = \none
    @g.text = mk @g.view, \g, \labels
    @g.text.style.pointerEvents = \none
    @tip = new chart.utils.tip {
      root: @root
      accessor: ({evt}) ~>
        d = evt.target and evt.target.__data__
        if !(d and d.day?) => return null
        f = format.from(@cfg.tip.format or '.3s')
        b = @binding.value
        [y, m, day, wd] = ymd d.day
        date = if is-zh! => "#y-#{pad2 m + 1}-#{pad2 day} ( 週#{WEEKDAY.zh[wd]} )" else "#{WEEKDAY.en[wd]}, #y-#{pad2 m + 1}-#{pad2 day}"
        name = if b => (b.name or b.key) else t(\count)
        v = if d.v? => "#{f d.v}#{(b or {}).unit or ''}" else '-'
        {group: date, name: name, value: v, value-alt: (if d.n > 1 and b => "#{t \count}: #{d.n}" else '')}
      range: ~> @layout.get-node \view .getBoundingClientRect!
    }

  destroy: -> @tip.destroy!

  # 點一天對其他圖發 date 的 filter ( 那一天的原始值; 再點一次取消 )
  filter-dims: -> if @binding.date => <[date]> else []
  interactions: -> click: @filter-dims!
  filter: (filters, internal) ->

  parse: ->
    how = if @binding.value => (@cfg.aggregate or \sum) else \count
    kd = (@binding.date or {}).key
    # 從 raw 重新解析: 核心的 subset 依第一個非數值維度對齊, 這裡同一天可能有好幾列
    group = (rows) ->
      hash = {}
      for r in rows
        if !((day = parse-day r.date)?) => continue
        (hash[day] ?= {day, vs: [], keys: []})
          ..vs.push r.value
          ..keys.push (r._raw or {})[kd]
      hash
    all = group @_parse-rows(@raw or [])
    sub = if @_subset => group(@_parse-rows @_subset) else null
    @days = for k, c of all
      d = {day: c.day, v: aggregate(c.vs, how), n: c.vs.length, keys: c.keys}
      if sub =>
        s = sub[k]
        d.sub = if s => aggregate(s.vs, how) else null
        d.in = !!s
      d
    @days.sort (a, b) -> a.day - b.day

  bind: ->

  resize: ->
    cfg = @cfg
    @root.querySelector('.pdl-layout').classList.toggle \legend-bottom, (cfg.legend.position == \bottom)
    @tip.toggle(if cfg.tip.enabled? => cfg.tip.enabled else true)
    shrink = @_subset and @subset.mode! == \shrink
    @days.map (d) -> d.cv = if shrink => d.sub else d.v
    vs = @days.map(-> it.cv).filter(-> it? and isFinite(it)).sort (a, b) -> a - b
    @heat = heat vs, cfg.heat, ldcolor
    @show-scale = !!(@heat and cfg.legend.enabled != false)
    @layout.get-node \scale .style.display = if @show-scale => '' else \none
    @layout.update false
    @local.blocks!
    @local.geometry!

  render: ->
    {cfg, heat, geo} = @
    tween = (n, attrs, opt = {}) ~> @anim.tween n, attrs, {duration: 350} <<< opt
    @g.text.textContent = ''
    @g.border.textContent = ''
    if !geo => @g.cell.textContent = ''; return @local.draw-scale!
    s = geo.s
    gap = (cfg.cell.gap or 0) <? (s / 4)
    cs = (s - gap) >? 0.5
    empty = cfg.heat.empty or \#ebedf0
    circle = cfg.cell.shape == \circle
    dim = ((cfg.common or {}).subset or {}).opacity ? 0.2
    fd = ((@binding.date or {}).filter or {}).value
    op = (d) ~>
      if fd and !(d.keys and d.keys.some((k) -> k in fd)) => return dim
      if @_subset and @subset.mode! != \shrink and d.n and !d.in => return dim
      1
    color = (d) -> if heat and d.cv? and isFinite(d.cv) => heat.color(heat.t d.cv) else null
    by-day = {}
    @days.map -> by-day[it.day] = it
    cells = []
    for b in geo.blocks
      for day from b.start to b.end by DAY
        d = by-day[day] or {day, v: null, cv: null, n: 0}
        [x, y] = @local.pos b, day
        cells.push d <<< {x: x + gap / 2, y: y + gap / 2}
    tag = if circle => \circle else \rect
    if @_tag != tag => @g.cell.textContent = ''; @_tag = tag
    ctx = @
    cj = join root: @g.cell, tag: tag, cls: \day, data: cells, key: (.day)
    cj.exit.map (n) -> tween n, {"style:opacity": 0}, {duration: 200, remove: true}
    cj.update.map (n) ~> @anim.interrupt n
    cj.enter.map (n) ->
      d = n.__data__
      n.style.opacity = 0
      n.style.cursor = \pointer
      n.addEventListener \click, (evt) -> ctx.local.click evt, n.__data__
    cj.nodes.map (n) ->
      d = n.__data__
      c = color d
      fill = if c => rgb-str(c) else empty
      if circle =>
        n.setAttribute \cx, d.x + cs / 2
        n.setAttribute \cy, d.y + cs / 2
        n.setAttribute \r, cs / 2
      else
        n.setAttribute \x, d.x
        n.setAttribute \y, d.y
        n.setAttribute \width, cs
        n.setAttribute \height, cs
        n.setAttribute \rx, ((cfg.cell.radius or 0) <? cs / 2)
        n.setAttribute \ry, ((cfg.cell.radius or 0) <? cs / 2)
      tween n, {fill, "style:opacity": op(d)}
    @local.draw-labels!
    if (cfg.month.border or {}).show => @local.draw-borders!
    @local.draw-scale!

  local:
    # 一塊一年 ( range: year ), 或整段資料一塊 ( range: data ). 每塊記第一天、最後一天與第一週的起點
    blocks: ->
      ws = if @cfg.week-start == \monday => 1 else 0
      @ws = ws
      if !@days.length => return @blocks = []
      [first, last] = [@days.0.day, @days[* - 1].day]
      list = if @cfg.range == \data => [{start: first, end: last, label: ''}]
      else
        [y0, y1] = [ymd(first).0, ymd(last).0]
        [{start: mkdate(y, 0, 1), end: mkdate(y, 11, 31), label: "#y"} for y from y0 to y1]
      if @cfg.range == \data =>
        [ya, yb] = [ymd(first).0, ymd(last).0]
        list.0.label = if ya == yb => "#ya" else "#ya – #yb"
      for b in list
        # 第一週從 week-start 那天開始
        b.week0 = b.start - ((ymd(b.start).3 - ws + 7) % 7) * DAY
        b.weeks = Math.floor((b.end - b.week0) / DAY / 7) + 1
      @blocks = list

    # 一天在塊內的 ( 週, 星期 ) -> 座標. horizontal: 週往右、星期往下; vertical 反過來
    cr: (b, day) ->
      k = Math.round((day - b.week0) / DAY)
      [Math.floor(k / 7), k % 7]
    pos: (b, day) ->
      [w, r] = @local.cr b, day
      @local.xy b, w, r
    xy: (b, w, r) ->
      g = @geo
      if g.vertical => [b.ox + r * g.s, b.oy + w * g.s] else [b.ox + w * g.s, b.oy + r * g.s]

    # 字量: 探針掛在標籤的 group 裡, 字型才跟畫出來的一樣
    measure: ->
      g = @g.text
      fz = @cfg.font or {}
      base = parseFloat(getComputedStyle(@layout.get-node \view).fontSize) or 14
      m = /^\s*([\d.]+)\s*(em|px)?/.exec("#{fz.size or ''}")
      size = if !m => base * 0.75 else if m.2 == \px => +m.1 else base * 0.75 * +m.1
      g.style.fontSize = "#{size}px"
      g.setAttribute \class, "labels #{(fz.family or {}).className or ''}".trim!
      probe = mk g, \text
      w = (s) -> probe.textContent = s; probe.getComputedTextLength!
      ret = {size, w}
      ret.done = -> if probe.parentNode => probe.parentNode.removeChild probe
      ret

    month-name: (m) -> if is-zh! => "#{m + 1}月" else MONTH.en[m]
    weekday-name: (wd) -> if is-zh! => WEEKDAY.zh[wd] else WEEKDAY.en[wd]
    # 要標的星期 ( 0 ~ 6 是塊內的列 )
    weekday-rows: ->
      switch @cfg.weekday.label
      | \none => []
      | \all => [0 til 7]
      | otherwise => [1 3 5]

    # 格子大小與每塊的位置
    geometry: ->
      cfg = @cfg
      @geo = null
      if !@blocks.length => return
      box = @layout.get-box \view
      vertical = cfg.direction == \vertical
      mt = @local.measure!
      fs = mt.size
      # 底下留一點, 不要貼著色條
      box = {width: box.width, height: (box.height - fs * 0.6) >? 0}
      wdw = Math.max.apply(Math, [0] ++ @local.weekday-rows!map ~> mt.w(@local.weekday-name((it + @ws) % 7)))
      mw = if cfg.month.label != false => Math.max.apply(Math, [0] ++ [0 til 12].map ~> mt.w(@local.month-name it)) else 0
      mt.done!
      yh = if cfg.year.label != false => fs * 1.6 else 0
      weeks = Math.max.apply Math, @blocks.map(-> it.weeks)
      nb = @blocks.length
      if !vertical =>
        # 左: 星期; 上: 年份 + 月份. 塊由上往下疊
        left = if wdw => wdw + 6 else 0
        head = yh + (if cfg.month.label != false => fs * 1.5 else 0)
        sep = fs
        s = Math.min((box.width - left) / weeks, (box.height - nb * head - (nb - 1) * sep) / (7 * nb))
        s = (s <? (cfg.cell.max or 40)) >? 1
        for b, i in @blocks
          b.ox = left
          b.oy = i * (head + 7 * s + sep) + head
      else
        # 上: 年份 + 星期; 左: 月份. 塊由左往右排
        left = if mw => mw + 6 else 0
        head = yh + (if wdw => fs * 1.5 else 0)
        sep = fs * 1.5
        s = Math.min((box.width - nb * left - (nb - 1) * sep) / (7 * nb), (box.height - head) / weeks)
        s = (s <? (cfg.cell.max or 40)) >? 1
        for b, i in @blocks
          b.ox = i * (left + 7 * s + sep) + left
          b.oy = head
      # 整個日曆置中 ( 格子有上限, 範圍短的時候畫面會有空 )
      [w, h] = if !vertical => [left + weeks * s, nb * (head + 7 * s) + (nb - 1) * sep]
      else [nb * (left + 7 * s) + (nb - 1) * sep, head + weeks * s]
      [dx, dy] = [((box.width - w) / 2) >? 0, ((box.height - h) / 2) >? 0]
      for b in @blocks => b <<< ox: b.ox + dx, oy: b.oy + dy
      @geo = {s, vertical, fs, yh, blocks: @blocks}

    draw-labels: ->
      cfg = @cfg
      g = @g.text
      {s, vertical, fs, yh} = @geo
      text = (txt, x, y, anchor = \start, base = \central) ->
        n = mk g, \text
        n.textContent = txt
        n.setAttribute \x, x
        n.setAttribute \y, y
        n.setAttribute \text-anchor, anchor
        n.setAttribute \dominant-baseline, base
        n.setAttribute \fill, \currentColor
        n
      mt = @local.measure!
      # 星期標籤最寬的字 ( vertical 時橫排在塊的上方, 要跟它比 )
      rows = @local.weekday-rows!
      wdw = Math.max.apply(Math, [0] ++ rows.map ~> mt.w(@local.weekday-name((it + @ws) % 7)))
      mt.done!
      # 隔一天標的時候兩格才放一個字, 格子小到字會疊在一起就不標
      step = (if rows.length == 7 => s else 2 * s)
      if rows.length and (if vertical => step < wdw + fs * 0.3 else step < fs * 1.1) => rows = []
      for b in @blocks
        # 年份: 塊的左上
        if cfg.year.label != false and b.label =>
          n = text b.label, (if vertical => b.ox else b.ox), b.oy - (if vertical and cfg.weekday.label != \none => fs * 1.5 else if !vertical and cfg.month.label != false => fs * 1.5 else 0) - yh / 2, \start
          n.setAttribute \font-weight, \bold
        # 星期
        for r in rows
          name = @local.weekday-name((r + @ws) % 7)
          if vertical => text name, b.ox + (r + 0.5) * s, b.oy - fs * 0.75, \middle
          else text name, b.ox - 6, b.oy + (r + 0.5) * s, \end
        # 月份: 標在該月第一天所在的那一週; 跟前一個標籤太近 ( 例如塊的第一週只有幾天 ) 就略過
        if cfg.month.label != false =>
          [y0, m0] = ymd b.start
          last = -99
          minw = fs * 2.2 / s
          d = mkdate y0, m0, 1
          while d <= b.end
            [y, m] = ymd d
            day = if d < b.start => b.start else d
            [w, r] = @local.cr b, day
            # 該月的第一天不在週初時, 標籤往後挪到第一個完整的週
            if r > 0 and day == d => w = w + 1
            if w - last >= minw and w < b.weeks =>
              if vertical => text @local.month-name(m), b.ox - 6, b.oy + (w + 0.5) * s, \end
              else text @local.month-name(m), b.ox + w * s, b.oy - fs * 0.75, \start
              last = w
            d = mkdate y, m + 1, 1

    # 每個月的外框 ( 同 d3 calendar 的 pathMonth ): 從第一天的右上角繞一圈到最後一天
    draw-borders: ->
      c = @cfg.month.border
      {s} = @geo
      for b in @blocks
        [y0, m0] = ymd b.start
        d = mkdate y0, m0, 1
        while d <= b.end
          [y, m] = ymd d
          a = if d < b.start => b.start else d
          e = Math.min(mkdate(y, m + 1, 0), b.end)
          [w0, d0] = @local.cr b, a
          [w1, d1] = @local.cr b, e
          pts = [[w0 + 1, d0], [w0, d0], [w0, 7], [w1, 7], [w1, d1 + 1], [w1 + 1, d1 + 1], [w1 + 1, 0], [w0 + 1, 0]]
          p = pts.map ([w, r]) ~> @local.xy(b, w, r).join(',')
          n = mk @g.border, \path
          n.setAttribute \d, "M#{p.join 'L'}Z"
          n.setAttribute \fill, \none
          n.setAttribute \stroke, (c.color or \currentColor)
          n.setAttribute \stroke-width, (if c.width? => c.width else 1)
          n.setAttribute \stroke-linejoin, \round
          d = mkdate y, m + 1, 1

    click: (evt, d) ->
      if !@binding.date or !d.keys => return
      fd = ((@binding.date or {}).filter or {}).value
      same = fd and fd.length == d.keys.length and d.keys.every((k) -> k in fd)
      @filter {date: (if same => undefined else {type: \index, value: Array.from(new Set d.keys)})}, true

    # 色條 ( 連續 / 分級; 雙極時標出中點 )
    draw-scale: ->
      g = @g.scale
      g.textContent = ''
      s = @heat
      if !(@show-scale and s) => return
      box = @layout.get-box \scale
      bottom = @cfg.legend.position == \bottom
      f = format.from(@cfg.legend.format or '.3s')
      unit = (@binding.value or {}).unit or ''
      id = "calheat-grad-#{Math.random!toString(36).substring(2)}"
      grad = mk mk(g, \defs), \linearGradient
      grad.setAttribute \id, id
      if bottom => grad.setAttribute \x2, '100%'
      else
        grad.setAttribute \x2, '0'
        grad.setAttribute \y1, '100%'
        grad.setAttribute \y2, '0'
      steps = s.steps
      n = if steps > 1 => steps else 24
      for i from 0 til n
        for e in (if steps > 1 => [i / n, (i + 1) / n] else [i / (n - 1)])
          st = mk grad, \stop
          st.setAttribute \offset, "#{(e * 100).toFixed(2)}%"
          st.setAttribute \stop-color, rgb-str(s.color(if steps > 1 => i / (steps - 1) else i / (n - 1)))
      th = 10
      len = (if bottom => (box.width - 20) <? 240 else box.height - 30) >? 20
      rect = mk g, \rect
      rect.setAttribute \fill, "url(##id)"
      [rx, ry, rw, rh] = if bottom => [10, 0, len, th] else [0, 10, th, len]
      for k, v of {x: rx, y: ry, width: rw, height: rh} => rect.setAttribute k, v
      val = (t) ->
        x = if !s.div => s.tlo + (s.thi - s.tlo) * t
        else if t < 0.5 => s.tlo + (s.tc - s.tlo) * t * 2
        else s.tc + (s.thi - s.tc) * (t - 0.5) * 2
        s.inv x
      for t in [0 0.5 1]
        n = mk g, \text
        n.textContent = "#{f val(t)}#{if t == 1 => unit else ''}"
        n.setAttribute \font-size, '0.75em'
        n.setAttribute \fill, \currentColor
        if bottom =>
          n.setAttribute \x, 10 + len * t
          n.setAttribute \y, th + 14
          n.setAttribute \text-anchor, \middle
        else
          n.setAttribute \x, th + 4
          n.setAttribute \y, 10 + len * (1 - t)
          n.setAttribute \dominant-baseline, \central
