# @makechart/calendar-heatmap

行事曆熱力圖: 每一天一格, 依數值上色 ( 像 GitHub 的貢獻圖 ). 色階、色條與 heatmap 相同.


## 資料

| 維度 | 型別 | 說明 |
| --- | --- | --- |
| `date` | TONR | 日期 |
| `value` | R | 那一天的值. 沒綁時是那一天的列數 |

日期的寫法與 gantt 相同: `2026-01-05`、`2026/1/5`、`2026年1月5日`、試算表的日期序號、epoch 毫秒等. 帶時間的取那一天;
帶時區的先換成 UTC 的那一刻再取日期. 只寫到年或月的列略過. 一律用 UTC 算, 看的人在哪個時區都不會差一天.

同一天有好幾列時依 `aggregate` 合併 ( `sum` / `mean` / `count` / `min` / `max`, 預設 `sum` ).


## 設定

 - `range`: `year` ( 整個年度, 一年一塊, 預設 ) 或 `data` ( 從資料的第一天到最後一天, 畫成一塊 )
 - `direction`: `horizontal` ( 一週一欄, 由左往右 ) 或 `vertical` ( 一週一列, 由上往下, 適合窄的版面 )
 - `week-start`: 每週從星期日或星期一開始
 - `heat`: 色階, 同 heatmap. 沒有資料的日子是 `heat.empty`
 - `cell`: `shape`, `gap`, `radius`, `max` ( 格子最大多大, 範圍短的時候才不會整張圖都是大格子 )
 - `month`: 月份名稱與每個月的邊框 ( `border` ); `weekday.label`: 星期名稱 ( 隔一天 / 全部 / 不標 ); `year.label`: 年份
 - `legend`: 色條, 預設在下方

月份、星期的名稱依頁面語言 ( 中文: `1月`、`一`; 其他: `Jan`、`Mon` ). 格子小到字會疊在一起時不標星期.

點一天會對其他圖發 `date` 的 filter ( 那一天在資料裡的原始值, 再點一次取消 ), 其他日子變淡.


## 開發

    npm run build      # src/index.pug -> dist/index.html
    npm test           # mctest, 跟 test/snapshot 比對
    npm run test:serve # 開 UI 看圖
