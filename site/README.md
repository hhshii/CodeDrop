# CodeDrop Site

CodeDrop 的 App Store 官方站点（使用 **Vite+ (`vite-plus`) + Bun + React + Tailwind CSS v4** 构建，多页静态输出，部署在 **Cloudflare Pages**）。

- 线上地址：`https://codedrop-app.pages.dev`

## 页面与 App Store Connect 对应关系

| App Store Connect 字段             | 线上路径                                  | 构建产物                  |
| ---------------------------------- | ----------------------------------------- | ------------------------- |
| 营销网址（Marketing URL）          | `https://codedrop-app.pages.dev/`         | `dist/index.html`         |
| 隐私政策网址（Privacy Policy URL） | `https://codedrop-app.pages.dev/privacy/` | `dist/privacy/index.html` |
| 技术支持网址（Support URL）        | `https://codedrop-app.pages.dev/support/` | `dist/support/index.html` |
| 使用条款（Terms of Use）           | `https://codedrop-app.pages.dev/terms/`   | `dist/terms/index.html`   |

上线 App Store 后，在 `src/lib/appContext.tsx` 中更新 `SITE_CONFIG`（`appStoreUrl`、`appStoreReady: true`、`supportEmail`）。

## 本地开发

```sh
cd site
bun install
bun run dev
```

## 构建与校验

```sh
bun run check   # Vite+ 格式化、Lint 与类型检查
bun run build   # 输出静态站点到 dist/
bun run preview # 本地预览生产产物
```

## 自动部署与 CI

- **自动部署（Cloudflare Pages）**：项目 `codedrop-app` 已直接关联 GitHub 仓库 `hhshii/CodeDrop`（`main` 分支自动发布生产环境，PR 自动生成预览环境），构建参数为 `root_dir: site`、`bun install --frozen-lockfile && bun run build`、`dist`。
- **持续集成（GitHub Actions）**：`.github/workflows/deploy-site.yml` 会在 `site/**` 变更时自动执行 `bun run check`、`tsc --noEmit` 与 `bun run build`。
