# 參與開發

需要 Godot 4.7。測試不需要模型、網路或其他外掛：

```bash
godot --headless --path . --import            # 第一次，或新增 class_name 之後
godot --headless --path . -s tests/run.gd
```

寫測試和手動測試的方法在 [tests/README.md](tests/README.md)。

不能放寬的原則：key 只從環境變數讀；不執行模型產生的任何程式碼，動作一律走白名單。

## 送 PR

- 先開 issue 談一下比較大的改動，免得白做。
- 一個 PR 做一件事，行為有變就要有測試。
- 和 [SPEC.md](SPEC.md) 不同時，兩邊一起改。
- 使用者看得到的改動，在 [CHANGELOG.md](CHANGELOG.md) 的「未發布」加一行。
- 說明文件用繁體中文，程式碼註解用英文。

## 更新 Godot 版本

1. 用新版本在本機跑匯入和測試，再打開範例村莊走一遍。
2. 改 `.github/workflows/ci.yml` 的 `GODOT`，寫法和 [Godot 的 release tag](https://github.com/godotengine/godot/releases) 一樣，例如 `4.7.1-stable`。CI 會用官方的 SHA512 檢查下載的檔案。
3. 最低版本有變時，一起改 `project.godot` 的 `config/features`、README 和[上架清單](docs/asset-library-checklist.md)。

GitHub Actions 鎖在 commit SHA，Dependabot 每週檢查一次。Godot 本身不在 Dependabot 的範圍，要手動更新。

安全性問題請看 [SECURITY.md](SECURITY.md)。
