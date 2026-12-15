import { BrandMark } from "../components/BrandMark.tsx";
import { DynamicIslandShowcase } from "../components/DynamicIslandShowcase.tsx";
import { SiteLayout } from "../components/SiteLayout.tsx";
import { SITE_CONFIG, useApp } from "../lib/appContext.tsx";

export function HomePage() {
  const { lang } = useApp();
  const isZh = lang === "zh";

  const steps = isZh
    ? [
        {
          num: "01",
          title: "短信自动化触发",
          desc: "通过 iPhone 系统「快捷指令」的「信息」自动化传入新短信。CodeDrop 绝不扫描或读取你的收件箱。",
        },
        {
          num: "02",
          title: "本机毫秒级识别",
          desc: "结合规则引擎、Core ML 与可选端侧 Apple Intelligence，支持 12 种语言与前导零，自动排除歧义数字。",
        },
        {
          num: "03",
          title: "灵动岛一键复制",
          desc: "验证码直达灵动岛与实时活动，无需切换 App 即可复制，剪贴板最多保留 45 秒后自动失效。",
        },
      ]
    : [
        {
          num: "01",
          title: "Shortcuts Automation Trigger",
          desc: "iPhone Messages automation passes incoming verification SMS directly to CodeDrop. Your inbox is never scanned.",
        },
        {
          num: "02",
          title: "On-Device Extraction",
          desc: "Combines heuristic rules, Core ML, and optional on-device Apple Intelligence across 12 languages while preserving leading zeros.",
        },
        {
          num: "03",
          title: "Zero-Jump Island Copy",
          desc: "Tap Copy straight from Dynamic Island or Live Activity without leaving your app. Clipboard entries auto-expire in 45 seconds.",
        },
      ];

  const features = isZh
    ? [
        {
          eyebrow: "灵动岛与锁屏",
          title: "抬眼可见，锁屏隐匿",
          desc: "提供「并排」与「大字」两种灵动岛布局，六位和八位数字自动分组。锁屏卡片默认隐藏明文数字，解锁后方可复制。",
          points: [
            "收起态显示水滴与连续数字",
            "长按展开显示服务名与一键复制",
            "确认写入剪贴板后才亮起绿色勾号",
          ],
        },
        {
          eyebrow: "精准多语言识别",
          title: "懂前导零，也懂拒绝歧义",
          desc: "支持 4–8 位验证码、分组数字、不同文字十进制数及 @域名 #验证码 标准格式；当正文存在多个冲突数字时主动放弃误选。",
          points: [
            "内建 12 种语言快捷指令模板",
            "可选开启端侧 Apple Intelligence（数字脱敏推理）",
            "未触发自动化时支持手动粘贴或拖入短信",
          ],
        },
        {
          eyebrow: "卡包式概览与本地历史",
          title: "只存验证码，不存短信正文",
          desc: "首页可循环切换最近 10 条验证码，历史页支持按日期查看、按状态筛选和搜索最多 200 条记录；支持 30 秒至 60 分钟自定义可复制时长。",
          points: [
            "短信原文绝不写入历史记录",
            "向左轻扫单条删除，右上角一键清空",
            "9 档时长预设 + 任意分秒自定义",
          ],
        },
        {
          eyebrow: "剪贴板安全与跨设备接力",
          title: "45 秒自动过期，跨设备默认关闭",
          desc: "每次复制最多保留 45 秒且不超过该码的有效期。需要粘贴到 Mac 或 iPad 时，可在设置中主动开启「跨设备复制」（通用剪贴板）。",
          points: [
            "默认仅限本机剪贴板（localOnly）",
            "通知绝不携带验证码或短信正文",
            "受保护临时复制请求最多存活 30 秒",
          ],
        },
      ]
    : [
        {
          eyebrow: "Dynamic Island & Lock Screen",
          title: "Visible when active. Hidden when locked.",
          desc: "Switch between Inline and Large grouped layouts for 6- and 8-digit codes. On the Lock Screen, digits stay masked until you unlock.",
          points: [
            "Compact pill shows droplet + code",
            "Expanded view shows service name & Copy button",
            "Green checkmark only after verified clipboard write",
          ],
        },
        {
          eyebrow: "12-Language On-Device Parser",
          title: "Preserves leading zeros. Rejects ambiguity.",
          desc: "Handles 4–8 digit codes, grouped numbers, non-Latin numerals, and @domain #code format — and safely declines when multiple codes conflict.",
          points: [
            "Localized Shortcut templates in 12 languages",
            "Optional on-device Apple Intelligence with masked digits",
            "Manual paste or drag-and-drop fallback anytime",
          ],
        },
        {
          eyebrow: "Wallet Deck & Local History",
          title: "Keeps codes. Never stores SMS bodies.",
          desc: "Cycle through your 10 most recent codes on Home, or search and filter up to 200 local records. Configure copyable duration from 30s to 60m.",
          points: [
            "Full SMS text is never written to history",
            "Swipe to delete individual codes or clear all",
            "9 quick presets plus custom minute/second timer",
          ],
        },
        {
          eyebrow: "Clipboard Hygiene & Handoff",
          title: "45-second auto-expiry. Local by default.",
          desc: "Copied codes automatically expire within 45 seconds. Opt in to Cross-Device Copy whenever you want to paste straight onto your Mac or iPad.",
          points: [
            "Universal Clipboard is OFF by default",
            "Notifications never include codes or SMS content",
            "One-time local copy requests expire within 30s",
          ],
        },
      ];

  const privacyBadges = isZh
    ? [
        { label: "数据收集", value: "不收集任何数据" },
        { label: "网络请求", value: "零联网 / 无服务器" },
        { label: "第三方追踪", value: "无广告 · 无分析 SDK" },
        { label: "短信正文存储", value: "永不写入历史" },
      ]
    : [
        { label: "Data Collection", value: "Data Not Collected" },
        { label: "Network Access", value: "Zero Servers / Offline" },
        { label: "Tracking", value: "No Ads · No Analytics" },
        { label: "SMS Body Storage", value: "Never Saved" },
      ];

  return (
    <SiteLayout active="home">
      {/* Hero Section */}
      <section className="relative overflow-hidden pt-10 pb-16 sm:pt-16 sm:pb-24">
        <div
          aria-hidden="true"
          className="pointer-events-none absolute inset-x-0 top-0 -z-10 h-[520px] opacity-60 dark:opacity-35"
          style={{
            background:
              "radial-gradient(64% 58% at 50% 0%, rgba(0, 102, 214, 0.16) 0%, rgba(112, 214, 255, 0.06) 45%, transparent 100%)",
          }}
        />

        <div className="mx-auto max-w-6xl px-4 sm:px-8">
          <div className="grid items-center gap-10 sm:gap-12 lg:grid-cols-[1.08fr_0.92fr] lg:gap-14">
            {/* Editorial Copy Column */}
            <div className="min-w-0">
              <div className="hero-pill inline-flex max-w-full items-center gap-2 rounded-full border border-[var(--hairline-strong)] bg-[var(--bg-surface)] px-3 py-1.5 text-[12px] font-medium text-[var(--ink-secondary)] shadow-xs">
                <BrandMark size={16} variant="droplet" className="shrink-0" />
                <span className="truncate">
                  {isZh
                    ? `专为 iPhone ${SITE_CONFIG.minIOS}+ 设计 · 100% 端侧隐私`
                    : `Crafted for iPhone ${SITE_CONFIG.minIOS}+ · 100% On-Device`}
                </span>
              </div>

              <h1 className="hero-lead mt-5 text-[32px] font-bold leading-[1.12] tracking-[-0.03em] text-[var(--ink)] sm:mt-6 sm:text-[44px] lg:text-[52px] lg:leading-[1.08]">
                {isZh ? (
                  <>
                    验证码一到，
                    <br />
                    <span className="text-[var(--action)]">灵动岛即刻可复制。</span>
                  </>
                ) : (
                  <>
                    Verification codes,
                    <br />
                    <span className="text-[var(--action)]">ready in Dynamic Island.</span>
                  </>
                )}
              </h1>

              <p className="hero-support-1 mt-4 max-w-xl text-[15px] leading-[1.68] text-[var(--ink-secondary)] sm:mt-5 sm:text-[17px]">
                {isZh
                  ? "CodeDrop 通过 iPhone「信息」自动化在后台即时提取短信验证码，并呈现在灵动岛与实时活动中。日常收码无需打开 App，零网络请求，绝不保存短信原文。"
                  : "CodeDrop uses iPhone Messages automation to extract one-time verification codes completely on-device and surface them in Dynamic Island and Live Activities. Zero app switching, zero servers, zero SMS text stored."}
              </p>

              {/* CTA Buttons */}
              <div className="hero-support-2 mt-7 flex flex-col gap-3 sm:mt-8 sm:flex-row sm:flex-wrap sm:items-center sm:gap-3.5">
                <a
                  href={SITE_CONFIG.appStoreReady ? SITE_CONFIG.appStoreUrl : "#download"}
                  target={SITE_CONFIG.appStoreReady ? "_blank" : undefined}
                  rel={SITE_CONFIG.appStoreReady ? "noreferrer" : undefined}
                  className="pressable inline-flex min-h-[52px] w-full sm:w-auto items-center justify-center gap-3 rounded-2xl bg-[var(--ink)] px-6 text-[15px] font-semibold text-[var(--bg-canvas)] shadow-sm hover:opacity-90 no-underline"
                >
                  <svg
                    width="20"
                    height="20"
                    viewBox="0 0 24 24"
                    fill="currentColor"
                    aria-hidden="true"
                  >
                    <path d="M18.71 19.5c-.83 1.24-1.71 2.45-3.05 2.47-1.34.03-1.77-.79-3.29-.79-1.53 0-2 .77-3.27.82-1.31.05-2.3-1.32-3.14-2.53C4.25 17 2.94 12.45 4.7 9.39c.87-1.52 2.43-2.48 4.12-2.51 1.28-.02 2.5.87 3.29.87.78 0 2.26-1.07 3.81-.91.65.03 2.47.26 3.64 1.98-.09.06-2.17 1.28-2.15 3.81.03 3.02 2.65 4.03 2.68 4.04-.03.07-.42 1.44-1.38 2.83M15.97 6.33c.64-.78 1.08-1.86.96-2.94-.93.04-2.06.62-2.72 1.4-.58.68-1.1 1.78-.96 2.84 1.04.08 2.08-.52 2.72-1.3z" />
                  </svg>
                  <span className="flex flex-col text-left leading-tight">
                    <span className="text-[10px] font-medium opacity-75">
                      {SITE_CONFIG.appStoreReady
                        ? isZh
                          ? "前往下载"
                          : "Download on the"
                        : isZh
                          ? "即将登陆"
                          : "Coming Soon on"}
                    </span>
                    <span className="text-[15px] font-semibold">App Store</span>
                  </span>
                </a>

                <a
                  href="/support/"
                  className="pressable inline-flex min-h-[52px] w-full sm:w-auto items-center justify-center gap-2 rounded-2xl border border-[var(--hairline-strong)] bg-[var(--bg-surface)] px-5 text-[15px] font-semibold text-[var(--ink)] hover:border-[var(--action)] no-underline"
                >
                  <span>{isZh ? "快捷指令配置指南" : "Shortcuts Setup Guide"}</span>
                  <svg
                    width="16"
                    height="16"
                    viewBox="0 0 24 24"
                    fill="none"
                    stroke="currentColor"
                    strokeWidth="2"
                    strokeLinecap="round"
                    strokeLinejoin="round"
                  >
                    <path d="M5 12h14M12 5l7 7-7 7" />
                  </svg>
                </a>
              </div>

              {/* Trust Strip */}
              <div className="mt-7 grid grid-cols-3 gap-2.5 sm:mt-8 sm:gap-3 border-t border-[var(--hairline)] pt-5 sm:pt-6 max-w-lg">
                <div>
                  <div className="text-[17px] sm:text-[18px] font-bold text-[var(--ink)] font-code">
                    0 KB
                  </div>
                  <div className="mt-0.5 text-[11px] sm:text-[12px] text-[var(--ink-secondary)]">
                    {isZh ? "数据上传" : "Data uploaded"}
                  </div>
                </div>
                <div>
                  <div className="text-[17px] sm:text-[18px] font-bold text-[var(--ink)] font-code">
                    45 s
                  </div>
                  <div className="mt-0.5 text-[11px] sm:text-[12px] text-[var(--ink-secondary)]">
                    {isZh ? "剪贴板自动过期" : "Clipboard expiry"}
                  </div>
                </div>
                <div>
                  <div className="text-[17px] sm:text-[18px] font-bold text-[var(--ink)] font-code">
                    12
                  </div>
                  <div className="mt-0.5 text-[11px] sm:text-[12px] text-[var(--ink-secondary)]">
                    {isZh ? "种语言支持" : "Languages"}
                  </div>
                </div>
              </div>
            </div>

            {/* Interactive Phone & Dynamic Island Demo */}
            <div className="hero-showcase flex min-w-0 justify-center lg:justify-end">
              <DynamicIslandShowcase />
            </div>
          </div>
        </div>
      </section>

      {/* How It Works */}
      <section className="py-12 sm:py-20">
        <div className="mx-auto max-w-6xl px-4 sm:px-8">
          <div className="max-w-2xl">
            <p className="m-0 text-[13px] font-semibold uppercase tracking-[0.06em] text-[var(--action)]">
              {isZh ? "工作方式" : "How It Works"}
            </p>
            <h2 className="mt-2 text-[24px] font-bold tracking-[-0.025em] text-[var(--ink)] sm:text-[36px]">
              {isZh ? "三步无感接管，日常无需打开 App" : "Set up once. Stay in your flow."}
            </h2>
          </div>

          <div className="mt-8 sm:mt-10 grid gap-4 sm:gap-5 md:grid-cols-3">
            {steps.map((step) => (
              <div
                key={step.num}
                className="surface-card card-interactive rounded-[24px] sm:rounded-[26px] p-5 sm:p-7"
              >
                <span className="inline-flex h-9 w-9 items-center justify-center rounded-full bg-[var(--soft)] font-code text-[13px] font-bold text-[var(--action)]">
                  {step.num}
                </span>
                <h3 className="mt-4 sm:mt-5 text-[18px] sm:text-[19px] font-bold tracking-[-0.015em] text-[var(--ink)]">
                  {step.title}
                </h3>
                <p className="mt-2.5 m-0 text-[14px] sm:text-[15px] leading-[1.65] text-[var(--ink-secondary)]">
                  {step.desc}
                </p>
              </div>
            ))}
          </div>
        </div>
      </section>

      {/* Capabilities Grid */}
      <section className="py-12 sm:py-20">
        <div className="mx-auto max-w-6xl px-4 sm:px-8">
          <div className="max-w-2xl">
            <p className="m-0 text-[13px] font-semibold uppercase tracking-[0.06em] text-[var(--action)]">
              {isZh ? "核心设计" : "Capabilities"}
            </p>
            <h2 className="mt-2 text-[24px] font-bold tracking-[-0.025em] text-[var(--ink)] sm:text-[36px]">
              {isZh ? "克制、精准、为每一个验证码细节打磨" : "Engineered for every OTP edge case."}
            </h2>
          </div>

          <div className="mt-8 sm:mt-10 grid gap-4 sm:gap-5 md:grid-cols-2">
            {features.map((item) => (
              <article
                key={item.title}
                className="surface-card card-interactive rounded-[24px] sm:rounded-[28px] p-5 sm:p-8 flex flex-col justify-between"
              >
                <div>
                  <div className="text-[12px] font-semibold tracking-[0.02em] text-[var(--action)]">
                    {item.eyebrow}
                  </div>
                  <h3 className="mt-2 text-[22px] font-bold tracking-[-0.02em] text-[var(--ink)]">
                    {item.title}
                  </h3>
                  <p className="mt-3 text-[15px] leading-[1.68] text-[var(--ink-secondary)]">
                    {item.desc}
                  </p>
                </div>

                <ul className="mt-6 space-y-2.5 border-t border-[var(--hairline)] pt-5 list-none p-0 m-0">
                  {item.points.map((point) => (
                    <li
                      key={point}
                      className="flex items-start gap-2.5 text-[14px] text-[var(--ink)]"
                    >
                      <svg
                        className="mt-0.5 shrink-0 text-[var(--success-text)]"
                        width="16"
                        height="16"
                        viewBox="0 0 24 24"
                        fill="currentColor"
                        aria-hidden="true"
                      >
                        <path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm-1.2 14.2-3.5-3.5 1.4-1.4 2.1 2.1 5.3-5.3 1.4 1.4-6.7 6.7z" />
                      </svg>
                      <span>{point}</span>
                    </li>
                  ))}
                </ul>
              </article>
            ))}
          </div>
        </div>
      </section>

      {/* App Store Privacy Nutrition Label Card */}
      <section className="py-12 sm:py-20">
        <div className="mx-auto max-w-6xl px-4 sm:px-8">
          <div className="surface-card rounded-[26px] sm:rounded-[32px] p-5 sm:p-10">
            <div className="flex flex-col gap-7 sm:gap-8 lg:flex-row lg:items-center lg:justify-between">
              <div className="max-w-xl min-w-0">
                <div className="inline-flex items-center gap-2 rounded-full bg-[var(--soft)] px-3 py-1 text-[12px] font-semibold text-[var(--action)]">
                  <svg
                    width="14"
                    height="14"
                    viewBox="0 0 24 24"
                    fill="none"
                    stroke="currentColor"
                    strokeWidth="2.2"
                    strokeLinecap="round"
                    strokeLinejoin="round"
                  >
                    <path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z" />
                  </svg>
                  <span>{isZh ? "App Store 隐私声明" : "App Store Privacy Label"}</span>
                </div>

                <h2 className="mt-4 text-[24px] font-bold tracking-[-0.025em] text-[var(--ink)] sm:text-[34px]">
                  {isZh ? "隐私不是开关，而是架构本身。" : "Privacy by architecture, not a toggle."}
                </h2>
                <p className="mt-3 text-[14px] sm:text-[15px] leading-[1.7] text-[var(--ink-secondary)]">
                  {isZh
                    ? "验证码关乎你的账户安全。CodeDrop 在代码层面不含任何网络请求、账号系统、统计分析或第三方 SDK。你收到的每一条短信都在你的 iPhone 本机完成解析并即时丢弃正文。"
                    : "Verification codes guard your accounts. CodeDrop contains zero network code, zero user accounts, zero analytics, and zero third-party SDKs. Every message stays strictly inside your iPhone and its full text is discarded immediately after extraction."}
                </p>

                <div className="mt-6 flex flex-col sm:flex-row sm:flex-wrap gap-2.5 sm:gap-3">
                  <a
                    href="/privacy/"
                    className="pressable inline-flex min-h-[44px] w-full sm:w-auto items-center justify-center gap-2 rounded-full bg-[var(--action)] px-5 text-[14px] font-semibold text-white hover:bg-[var(--action-hover)] no-underline"
                  >
                    <span>{isZh ? "阅读完整隐私政策" : "Read Full Privacy Policy"}</span>
                  </a>
                  <a
                    href="/terms/"
                    className="pressable inline-flex min-h-[44px] w-full sm:w-auto items-center justify-center rounded-full border border-[var(--hairline-strong)] px-5 text-[14px] font-medium text-[var(--ink)] hover:border-[var(--action)] no-underline"
                  >
                    {isZh ? "使用条款" : "Terms of Use"}
                  </a>
                </div>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 lg:min-w-[340px]">
                {privacyBadges.map((item) => (
                  <div
                    key={item.label}
                    className="rounded-2xl border border-[var(--hairline)] bg-[var(--bg-canvas)] p-4"
                  >
                    <div className="text-[12px] text-[var(--ink-secondary)]">{item.label}</div>
                    <div className="mt-1.5 text-[15px] font-semibold text-[var(--ink)]">
                      {item.value}
                    </div>
                  </div>
                ))}
              </div>
            </div>
          </div>
        </div>
      </section>

      {/* Bottom Download / Compatibility Banner */}
      <section id="download" className="pb-6 pt-4">
        <div className="mx-auto max-w-6xl px-4 sm:px-8">
          <div className="surface-card rounded-[26px] sm:rounded-[32px] px-5 py-9 text-center sm:px-12 sm:py-14">
            <div className="mx-auto flex justify-center">
              <BrandMark size={64} className="rounded-[16px] shadow-md" />
            </div>
            <h2 className="mt-5 text-[24px] font-bold tracking-[-0.025em] text-[var(--ink)] sm:text-[36px]">
              {isZh
                ? "准备好迎接更顺手的收码体验了吗？"
                : "Ready for effortless verification codes?"}
            </h2>
            <p className="mx-auto mt-3 max-w-xl text-[14px] sm:text-[15px] leading-[1.65] text-[var(--ink-secondary)]">
              {isZh
                ? `适用于运行 ${SITE_CONFIG.minIOS} 或更新版本的 iPhone。开源透明，欢迎查看源码、反馈建议或前往支持页面了解快捷指令配置。`
                : `Requires iPhone running ${SITE_CONFIG.minIOS} or later. Transparent architecture — explore the source on GitHub or read our setup guide.`}
            </p>

            <div className="mt-7 flex flex-col sm:flex-row sm:flex-wrap items-center justify-center gap-3">
              {SITE_CONFIG.appStoreReady ? (
                <a
                  href={SITE_CONFIG.appStoreUrl}
                  target="_blank"
                  rel="noreferrer"
                  className="pressable inline-flex min-h-[48px] w-full sm:w-auto items-center justify-center rounded-full bg-[var(--action)] px-6 py-2.5 text-[14px] sm:text-[15px] font-semibold text-white hover:bg-[var(--action-hover)] no-underline"
                >
                  {isZh ? "在 App Store 获取 CodeDrop" : "Get CodeDrop on the App Store"}
                </a>
              ) : (
                <a
                  href={SITE_CONFIG.githubUrl}
                  target="_blank"
                  rel="noreferrer"
                  className="pressable inline-flex min-h-[48px] w-full sm:w-auto items-center justify-center gap-2 rounded-full bg-[var(--action)] px-6 py-2.5 text-center text-[14px] sm:text-[15px] font-semibold text-white hover:bg-[var(--action-hover)] no-underline"
                >
                  <span>
                    {isZh
                      ? "在 GitHub 查看项目（App Store 审核中）"
                      : "View on GitHub (App Store Coming Soon)"}
                  </span>
                </a>
              )}

              <a
                href="/support/"
                className="pressable inline-flex min-h-[48px] w-full sm:w-auto items-center justify-center rounded-full border border-[var(--hairline-strong)] bg-[var(--bg-canvas)] px-6 py-2.5 text-[14px] sm:text-[15px] font-medium text-[var(--ink)] hover:border-[var(--action)] no-underline"
              >
                {isZh ? "帮助与常见问题" : "Support & FAQ"}
              </a>
            </div>
          </div>
        </div>
      </section>
    </SiteLayout>
  );
}
