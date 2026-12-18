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
          title: "只配 1 条全能通知自动化",
          desc: "1 条系统「快捷指令」自动化即可覆盖信息、邮件、银行与社交 App，包揽自动收码、自动复制、免跳转复制与到期自动收起，绝不扫描收件箱。",
        },
        {
          num: "02",
          title: "微秒级本机精准提取",
          desc: "联合读取标题、副标题与正文，跨 28+ 种语言精准提取 4–8 位与分组验证码，保留前导零并主动排除订单号、金额与取件码。",
        },
        {
          num: "03",
          title: "自动复制，或键盘无剪贴板直填",
          desc: "收码即自动写入剪贴板（45 秒自动清除）并浮现于灵动岛；开启系统自动填充后，更可直接从键盘栏一键填码，全程不碰剪贴板。",
        },
      ]
    : [
        {
          num: "01",
          title: "One Unified Automation",
          desc: "A single Apple Shortcuts automation covers Messages, Mail, Gmail, Outlook, banking, and social apps—handling capture, auto-copy, zero-jump copy, and expiry cleanup without ever scanning your inbox.",
        },
        {
          num: "02",
          title: "Microsecond On-Device Parsing",
          desc: "Reads Title, Subtitle, and Body together across 28+ languages to extract 4–8 digit and grouped codes, preserving leading zeros while rejecting order IDs, amounts, and delivery PINs.",
        },
        {
          num: "03",
          title: "Auto-Copy or Zero-Clipboard AutoFill",
          desc: "Incoming codes auto-copy with a 45-second expiry while surfacing in Dynamic Island—or turn on System AutoFill to insert codes straight from the keyboard bar without touching the clipboard.",
        },
      ];

  const features = isZh
    ? [
        {
          eyebrow: "短信 · 邮件 · 任意通知 App",
          title: "1 条自动化，接住所有通知验证码",
          desc: "通过系统「通知」自动化同时传入标题、副标题与正文，兼容信息、Apple 邮件、Gmail、Outlook、银行与社交 App；自动收码、45 秒自动复制、免跳转复制与到期收起一次配齐。",
          points: [
            "1 条通知自动化包揽收码、自动复制、免跳转复制与到期收起",
            "联合读取标题、副标题与正文，适配邮件与金融推送格式",
            "同时保留 12 语言短信关键词兼容方案与手动粘贴入口",
          ],
        },
        {
          eyebrow: "灵动岛 · 锁屏 · 主屏幕小组件",
          title: "抬眼可见，锁屏自动隐匿",
          desc: "灵动岛按位分组展示验证码与一键复制按钮，点按即可原地写入剪贴板无需切回 App；锁屏界面默认隐藏数字，仅在解锁后可见，保护周围视线隐私。",
          points: [
            "支持 4–8 位、分组码（123-456）、前导零及标准 @域名 #码",
            "确认写入剪贴板后才亮起绿色勾号，复制结果一目了然",
            "锁屏实时活动与备用通知绝不暴露明文数字或消息正文",
          ],
        },
        {
          eyebrow: "系统自动填充 · 剪贴板安全",
          title: "键盘栏无剪贴板直填，跨设备默认关闭",
          desc: "在 iPhone「设置 → 通用 → 自动填充与密码」开启 CodeDrop 后，可与 Apple 密码、1Password 同时使用，验证码存于硬件加密的本机共享钥匙串。剪贴板通道默认 45 秒自动清除且仅限本机。",
          points: [
            "系统键盘上方一键填入标准验证码框，全程不经过剪贴板",
            "硬件加密、仅限本机的共享钥匙串，与现有密码管理器并存",
            "45 秒剪贴板自动过期，跨设备通用剪贴板默认关闭按需开启",
          ],
        },
        {
          eyebrow: "卡包式概览与本地历史",
          title: "只留验证码，不存任何短信原文",
          desc: "首页可流畅切换最近 10 条验证码，历史页支持按日期查看、状态筛选与搜索最多 200 条本地记录；灵动岛停留时长支持 30 秒至 60 分钟自由调节。",
          points: [
            "通知与短信完整正文只在内存中提取，绝不写入历史或磁盘",
            "向左轻扫删除单条记录，右上角一键清空历史与自动填充缓存",
            "9 档灵动岛停留时长预设 + 任意分秒自定义",
          ],
        },
      ]
    : [
        {
          eyebrow: "SMS · Email · Any Notification App",
          title: "One automation for every notification.",
          desc: "A single Notification automation passes Title, Subtitle, and Body together—covering Messages, Apple Mail, Gmail, Outlook, banking, and social apps while unifying capture, auto-copy, zero-jump copy, and expiry cleanup.",
          points: [
            "One shortcut covers capture, auto-copy, zero-jump copy & expiry cleanup",
            "Reads Title + Subtitle + Body (built for Gmail & Apple Mail)",
            "Also includes 12-language SMS keyword fallback & manual paste",
          ],
        },
        {
          eyebrow: "Dynamic Island · Lock Screen · Widgets",
          title: "Glanceable when active. Masked when locked.",
          desc: "Dynamic Island groups digits beside a one-tap Copy button so you never leave your current app, while Lock Screen Live Activities mask digits until unlocked.",
          points: [
            "Supports 4–8 digits, grouped codes (123-456), leading zeros & @domain #code",
            "Green check appears only after a verified clipboard write",
            "Lock Screen banners and fallback alerts never expose digits or message text",
          ],
        },
        {
          eyebrow: "System AutoFill · Clipboard Safety",
          title: "Zero-clipboard AutoFill. Local clipboard by default.",
          desc: "Enable CodeDrop under Settings → General → AutoFill & Passwords to fill codes straight from the keyboard bar alongside Apple Passwords and 1Password. Clipboard copies expire in 45 seconds and stay local-only until you opt in.",
          points: [
            "Fills standard OTP fields from the keyboard bar without touching the clipboard",
            "Hardware-encrypted, device-only shared Keychain; coexists with password managers",
            "45-second clipboard auto-expiry; Universal Clipboard is OFF by default",
          ],
        },
        {
          eyebrow: "Wallet Deck & Local History",
          title: "Keeps codes. Discards message bodies.",
          desc: "Flip through your 10 most recent codes on Home, or search and filter up to 200 local entries in History. Set Dynamic Island duration from 30 seconds to 60 minutes while keeping in-app codes accessible anytime.",
          points: [
            "Full SMS & notification text is processed in memory and never saved to disk",
            "Swipe to delete individual codes or clear history & AutoFill cache in one tap",
            "9 Live Activity duration presets plus custom minute/second timers",
          ],
        },
      ];

  const engineStages = isZh
    ? [
        {
          badge: "Stage 01",
          title: "确定性规则与 WebOTP",
          detail:
            "按 Unicode 脚本位掩码精准分流，毫秒级匹配 WebOTP（@域名 #码）与显式多语标签，严格拦截订单号、金额、卡尾号与并列冲突码。",
        },
        {
          badge: "Stage 02",
          title: "UTF-8 自动机 + 24 KB 纯 Swift GBDT",
          detail:
            "单遍无回溯 Aho-Corasick 扫描 1,470 条 28+ 语种词条，配合 48 棵纯 Swift 梯度提升树按 34 维候选特征打分，约 1.86 µs/条、零冷启动，无需 Apple Intelligence。",
        },
        {
          badge: "Stage 03",
          title: "可选灰区 Apple 智能兜底",
          detail:
            "仅在用户主动开启且候选置信度落入灰区时唤醒本机 FoundationModels；先将候选数字脱敏为 [C1]、[C2] 占位符并受限输出，绝不接触明文密码。",
        },
      ]
    : [
        {
          badge: "Stage 01",
          title: "Deterministic Rules & WebOTP",
          detail:
            "Script-mask fast paths resolve standard WebOTP (@domain #code) and explicit labels immediately while blocking order IDs, amounts, card suffixes, and conflicting codes.",
        },
        {
          badge: "Stage 02",
          title: "UTF-8 Automaton + 24 KB Pure-Swift GBDT",
          detail:
            "Single-pass Aho-Corasick scans 1,470 cues across 28+ languages, feeding 34 candidate features into 48 pure-Swift boosted trees (~1.86 µs/SMS, zero cold start, no Apple Intelligence needed).",
        },
        {
          badge: "Stage 03",
          title: "Optional Gray-Zone Apple Intelligence",
          detail:
            "Opt-in only for low-confidence gray-zone messages on supported devices. Replaces numbers with masked [C1]/[C2] placeholders under constrained on-device FoundationModels decoding.",
        },
      ];

  const engineStats = isZh
    ? [
        { value: "1.86 µs", label: "GBDT 候选打分" },
        { value: "24.5 KB", label: "纯 Swift 模型体积" },
        { value: "0", label: "留出集误报数" },
        { value: "323", label: "项自动回归校验" },
      ]
    : [
        { value: "1.86 µs", label: "GBDT scoring" },
        { value: "24.5 KB", label: "Pure-Swift model" },
        { value: "0", label: "Holdout false accepts" },
        { value: "323", label: "Automated checks" },
      ];

  const privacyBadges = isZh
    ? [
        { label: "数据收集", value: "不收集任何数据" },
        { label: "网络请求", value: "零联网 / 无服务器" },
        { label: "第三方追踪", value: "无广告 · 无分析 SDK" },
        { label: "原文存储", value: "永不写入历史" },
      ]
    : [
        { label: "Data Collection", value: "Data Not Collected" },
        { label: "Network Access", value: "Zero Servers / Offline" },
        { label: "Tracking", value: "No Ads · No Analytics" },
        { label: "Message Text", value: "Never Saved" },
      ];

  const supportedSources = isZh
    ? ["信息短信", "邮件 / Gmail / Outlook", "银行与金融", "社交与工作 App"]
    : ["Messages SMS", "Mail / Gmail / Outlook", "Banking", "Social & Work Apps"];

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
                    ? `专为 ${SITE_CONFIG.minIOS}+ 打造 · 100% 端侧隐私`
                    : `Crafted for ${SITE_CONFIG.minIOS}+ · 100% On-Device`}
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
                  ? "无论是短信、邮件（Apple 邮件 / Gmail / Outlook）还是银行与社交 App 通知，仅需 1 条 iPhone 快捷指令自动化，CodeDrop 即可在本机微秒级提取验证码，呈现在灵动岛或通过系统键盘无剪贴板直填。零网络请求，绝不保存原文。"
                  : "Whether a verification code arrives by SMS, email (Mail, Gmail, Outlook), or a banking or social app notification, one iPhone Shortcuts automation extracts it on-device in microseconds—ready in Dynamic Island or straight from System AutoFill with zero clipboard usage. Zero servers, zero stored message text."}
              </p>

              {/* Supported Sources Strip */}
              <div className="hero-support-1 mt-4 flex flex-wrap gap-1.5">
                {supportedSources.map((src) => (
                  <span
                    key={src}
                    className="inline-flex items-center rounded-full border border-[var(--hairline)] bg-[var(--bg-surface)]/80 px-2.5 py-1 text-[12px] font-medium text-[var(--ink-secondary)]"
                  >
                    {src}
                  </span>
                ))}
              </div>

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
              <div className="mt-7 grid grid-cols-2 sm:grid-cols-4 gap-3 sm:mt-8 border-t border-[var(--hairline)] pt-5 sm:pt-6 max-w-xl">
                <div>
                  <div className="text-[17px] sm:text-[18px] font-bold text-[var(--ink)] font-code">
                    {"< 2 µs"}
                  </div>
                  <div className="mt-0.5 text-[11px] sm:text-[12px] text-[var(--ink-secondary)]">
                    {isZh ? "本机识别打分" : "On-device scoring"}
                  </div>
                </div>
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
                    {isZh ? "剪贴板自动清除" : "Clipboard expiry"}
                  </div>
                </div>
                <div>
                  <div className="text-[17px] sm:text-[18px] font-bold text-[var(--ink)] font-code">
                    28+
                  </div>
                  <div className="mt-0.5 text-[11px] sm:text-[12px] text-[var(--ink-secondary)]">
                    {isZh ? "种语言识别" : "Languages"}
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

      {/* Three-Stage On-Device Engine Showcase */}
      <section className="py-12 sm:py-20">
        <div className="mx-auto max-w-6xl px-4 sm:px-8">
          <div className="surface-card rounded-[26px] sm:rounded-[32px] p-5 sm:p-10">
            <div className="flex flex-col gap-5 lg:flex-row lg:items-end lg:justify-between">
              <div className="max-w-2xl">
                <p className="m-0 text-[13px] font-semibold uppercase tracking-[0.06em] text-[var(--action)]">
                  {isZh ? "端侧识别架构" : "Under the Hood"}
                </p>
                <h2 className="mt-2 text-[24px] font-bold tracking-[-0.025em] text-[var(--ink)] sm:text-[34px]">
                  {isZh
                    ? "三阶段级联识别，快且零误报"
                    : "Three-stage cascade. Built for precision."}
                </h2>
                <p className="mt-2.5 mb-0 text-[14px] sm:text-[15px] leading-[1.68] text-[var(--ink-secondary)]">
                  {isZh
                    ? "完全摆脱传统大模型延迟与冷启动包袱。不具备 Apple Intelligence 的设备同样运行完整的 Stage 01 + 02 主引擎。"
                    : "No heavy runtime cold starts and no cloud calls. Every iOS 26+ device runs the full Stage 01 + 02 engine independently of Apple Intelligence."}
                </p>
              </div>

              <div className="grid grid-cols-2 sm:grid-cols-4 gap-2.5 lg:min-w-[420px]">
                {engineStats.map((stat) => (
                  <div
                    key={stat.label}
                    className="rounded-2xl border border-[var(--hairline)] bg-[var(--bg-canvas)] px-3.5 py-3"
                  >
                    <div className="font-code text-[16px] sm:text-[17px] font-bold text-[var(--ink)]">
                      {stat.value}
                    </div>
                    <div className="mt-0.5 text-[11px] text-[var(--ink-secondary)]">
                      {stat.label}
                    </div>
                  </div>
                ))}
              </div>
            </div>

            <div className="mt-7 grid gap-3.5 md:grid-cols-3">
              {engineStages.map((stage) => (
                <div
                  key={stage.badge}
                  className="rounded-[22px] border border-[var(--hairline)] bg-[var(--bg-canvas)] p-5"
                >
                  <span className="inline-flex rounded-full bg-[var(--soft)] px-2.5 py-0.5 font-code text-[11px] font-semibold text-[var(--action)]">
                    {stage.badge}
                  </span>
                  <h3 className="mt-3 text-[16px] font-bold tracking-[-0.015em] text-[var(--ink)]">
                    {stage.title}
                  </h3>
                  <p className="mt-2 mb-0 text-[13.5px] leading-[1.65] text-[var(--ink-secondary)]">
                    {stage.detail}
                  </p>
                </div>
              ))}
            </div>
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
                  {isZh ? "隐私从架构开始。" : "Private from the ground up."}
                </h2>
                <p className="mt-3 text-[14px] sm:text-[15px] leading-[1.7] text-[var(--ink-secondary)]">
                  {isZh
                    ? "验证码关乎账户安全。CodeDrop 在代码层面不含任何网络请求、账号系统、统计分析或第三方 SDK；收到的每一条短信或通知均在你的 iPhone 本机完成解析并即时丢弃正文。"
                    : "Verification codes protect your accounts. CodeDrop contains zero networking code, zero accounts, zero analytics, and zero third-party SDKs. Every SMS or notification is parsed on-device and its full body is discarded immediately."}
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
              {isZh ? "让每一次收码都恰到好处。" : "Verification codes, right when you need them."}
            </h2>
            <p className="mx-auto mt-3 max-w-xl text-[14px] sm:text-[15px] leading-[1.65] text-[var(--ink-secondary)]">
              {isZh
                ? `适用于运行 ${SITE_CONFIG.minIOS} 或更新版本的 iPhone（无需 Apple Intelligence）。开源透明，欢迎查看源码或前往支持页面配置 1 条快捷指令。`
                : `Works on any iPhone running ${SITE_CONFIG.minIOS} or later (no Apple Intelligence required). Explore the open-source code on GitHub or read our one-shortcut setup guide.`}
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
