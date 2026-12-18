# CodeDrop Site

CodeDrop 的中英双语官方站点（使用 **Vite+ (`vite-plus`) + React 19 + Tailwind CSS v4** 构建，多页静态输出，部署在 **Cloudflare Pages**）。

- 线上地址：`https://codedrop-app.pages.dev`
- 核心亮点：交互式三界面 iPhone 演示机（**灵动岛 / 键盘自动填充 / 锁屏隐私** 手动切换与自动轮播）、三阶段端侧识别架构展示、App Store 隐私营养标签与 1 条全能自动化配置指南。

## 页面与 App Store Connect 对应关系

| App Store Connect 字段             | 线上路径                                  | 构建产物                  |
| ---------------------------------- | ----------------------------------------- | ------------------------- |
| 营销网址（Marketing URL）          | `https://codedrop-app.pages.dev/`         | `dist/index.html`         |
| 隐私政策网址（Privacy Policy URL） | `https://codedrop-app.pages.dev/privacy/` | `dist/privacy/index.html` |
| 技术支持网址（Support URL）        | `https://codedrop-app.pages.dev/support/` | `dist/support/index.html` |
| 使用条款（Terms of Use）           | `https://codedrop-app.pages.dev/terms/`   | `dist/terms/index.html`   |

上线 App Store 后，在 [src/lib/appContext.tsx](src/lib/appContext.tsx) 中更新 `SITE_CONFIG`（`appStoreUrl`、`appStoreReady: true`、`supportEmail`）。

## 本地开发与校验

推荐使用 Bun（也兼容 `npm run ...`）：

```sh
cd site
bun install
bun run dev     # 启动本地开发预览
bun run check   # Vite+ 格式化、Lint 与类型检查
bun run build   # 输出静态站点到 dist/
bun run preview # 本地预览生产构建产物
```

## 自动部署与 CI

- **自动部署（Cloudflare Pages）**：项目 `codedrop-app` 已关联 GitHub 仓库 `hhshii/CodeDrop`（`main` 分支自动发布生产环境，PR 自动生成预览环境），构建参数为 `root_dir: site`、`bun install --frozen-lockfile && bun run build`、`dist`。
- **持续集成（GitHub Actions）**：`.github/workflows/deploy-site.yml` 会在 `site/**` 变更时自动执行 `bun run check`、`tsc --noEmit` 与 `bun run build`。
