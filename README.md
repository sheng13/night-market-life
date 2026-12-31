# 夜市人生

一款以 Godot 4.4.1 和 GDScript 製作的七晚夜市經營原型。經營攤位、控制備貨和售價、替熟客和套餐客出餐，最後達成扣租後的現金目標。

## 開始玩

- [GitHub Releases](https://github.com/sheng13/night-market-life/releases) 提供最新版與歷史版本。歷史發行檔適用 Linux x86_64。
- 最新跨平台封裝提供 Windows x86_64、macOS Universal、Web 和 Linux x86_64。Web ZIP 解壓後需透過 HTTP 伺服器開啟 `index.html`。
- [瀏覽器遊戲](https://sheng13.github.io/night-market-life/) 提供相同最新版。瀏覽器的存檔存在目前瀏覽器的網站資料中。
- 用 Godot 4.4.1 開啟 `project.godot` 即可執行原始碼。各平台匯出設定在 `export_presets.cfg`。

v0.4.4 以既有的 v0.4.3 為基礎，改動限於跨平台封裝和字型。舊版 Linux 下載保留在各自的版本標籤。Windows 透過 Wine 驗證啟動。macOS 版沒有經過 Apple 公證，包裝與架構已檢查，仍需在 Mac 上驗收。Web 使用 WebGL 2。
