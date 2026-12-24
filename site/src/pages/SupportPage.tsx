import { useState } from "react";
import { SiteLayout } from "../components/SiteLayout.tsx";
import { SITE_CONFIG, useApp } from "../lib/appContext.tsx";

interface FaqItem {
  q: string;
  a: string;
}

export function SupportPage() {
  const { lang } = useApp();
  const isZh = lang === "zh";
  const [openIndex, setOpenIndex] = useState<number | null>(0);

  const setupSteps = isZh
    ? [
        {
          step: "1",
          title: "导入 1 条全能快捷指令（推荐通知触发）",
          detail:
            "打开 CodeDrop，在引导页或「设置 → 快捷指令 → 自动收码快捷指令」中导入模板，并在系统「快捷指令 → 自动化」中打开开关。仅需这 1 条自动化，即可同时支持自动收码、45 秒自动复制、灵动岛点按免跳转复制与到期自动收起。",
        },
        {
          step: "2",
          title: "设为「立即运行」并勾选监听 App",
          detail:
            "在系统「快捷指令 → 自动化」中编辑该通知自动化并设为「立即运行」。除默认的「信息」外，可按需多勾选 Apple 邮件、Gmail、Outlook、银行或社交 App；若不开启通知预览，也可在设置中改用 12 语言短信关键词兼容方案。",
        },
        {
          step: "3",
          title: "保持权限开启并发送测试码",
          detail:
            "确认「实时活动」与「备用通知」权限已开启（后者用于兜底提醒，以及免跳转复制与到期自动收起通道）。在引导页或设置中发送一条测试验证码，确认灵动岛正常弹出且点按复制不跳回 App。",
        },
        {
          step: "4",
          title: "开启系统自动填充（无剪贴板，推荐）",
          detail:
            "前往 iPhone「设置 → 通用 → 自动填充与密码」开启「CodeDrop」。可与 Apple 密码、1Password 同时开启，由系统键盘栏直接填入验证码，全程不碰剪贴板，数据存于硬件加密的本机共享钥匙串。",
        },
      ]
    : [
        {
          step: "1",
          title: "Import One Unified Automation (Notification Trigger)",
          detail:
            "Open CodeDrop, import the template from onboarding or Settings → Shortcuts → Auto-Receive Shortcut, and enable it under Apple Shortcuts → Automation. That single automation handles auto-capture, 45-second auto-copy, zero-jump Dynamic Island copy, and automatic expiry dismissal.",
        },
        {
          step: "2",
          title: "Set “Run Immediately” & Choose Your Apps",
          detail:
            'In Apple Shortcuts → Automation, set the automation to "Run Immediately" and select Messages plus Apple Mail, Gmail, Outlook, banking, or social apps. If you keep notification previews hidden, a 12-language SMS keyword fallback is also available in Settings.',
        },
        {
          step: "3",
          title: "Keep Permissions On & Test Live Copy",
          detail:
            "Keep Live Activities and fallback notification permissions enabled—notifications power fallback alerts plus the zero-jump copy and expiry-dismissal channel inside your single automation. Send a test code to verify Dynamic Island and tap-to-copy without switching apps.",
        },
        {
          step: "4",
          title: "Enable System AutoFill (Zero Clipboard, Recommended)",
          detail:
            "Open iPhone Settings → General → AutoFill & Passwords and turn on CodeDrop. It works alongside Apple Passwords and 1Password to fill OTP fields straight from the keyboard bar using hardware-encrypted, device-only Keychain storage—never touching the clipboard.",
        },
      ];

  const faqs: FaqItem[] = isZh
    ? [
        {
          q: "除了短信，CodeDrop 还支持邮件、银行或社交 App 的验证码吗？",
          a: "支持。推荐使用统一的「通知触发」自动化：系统会将通知的标题、副标题与正文一并传入 CodeDrop，因此 Apple 邮件、Gmail、Outlook、银行与社交 App 推送的验证码（包括邮件副标题里的数字）只要勾选对应 App 即可跨 28+ 种语言自动识别，无需维护关键词。",
        },
        {
          q: "需要配置几条快捷指令？收码自动复制、灵动岛点按复制和系统自动填充有什么区别？",
          a: "只需要配置 1 条通知快捷指令自动化。这一条自动化同时承担自动收码、收码自动复制（默认开启，可在「设置 → 剪贴板」关闭，写入剪贴板 45 秒自动过期）、灵动岛或桌面小组件点按免跳转复制，以及到期自动收起。若希望完全不经过剪贴板，可在 iPhone「设置 → 通用 → 自动填充与密码」开启 CodeDrop，直接由系统键盘栏填入验证码，且可与 Apple 密码、1Password 同时使用。",
        },
        {
          q: "没有 Apple Intelligence 的 iPhone 能用吗？识别原理是什么？",
          a: "完全可以。CodeDrop 的主识别引擎由确定性规则、单遍 UTF-8 词典自动机（Aho-Corasick）与约 24 KB 的纯 Swift 端侧 GBDT 候选评分器组成，微秒级完成推理、零冷启动开销，原生覆盖 28+ 种语言与分组码（如 123-456）。Apple Intelligence（FoundationModels）仅作为可选的灰区歧义兜底，调用前会先以 [C1]、[C2] 占位符脱敏并限制输出格式。",
        },
        {
          q: "为什么某条邮件或银行通知没有自动提取到验证码？",
          a: "常见原因有三类：（1）对应 App 尚未添加到系统「快捷指令」的通知自动化监听列表中；（2）该 App 关闭了通知预览（横幅仅显示「您有一条新消息」），系统传入的文本不含数字；（3）正文中存在多个冲突候选数字，为避免误填 CodeDrop 会严格拒识，此时可通过 App 内的手动粘贴或拖入入口处理。",
        },
        {
          q: "为什么 CodeDrop 不能自动扫描我的信息或邮件收件箱？",
          a: "受限于 iOS 隐私架构，也符合 CodeDrop 的零扫描设计原则，App 不会也不可能读取您的信息或邮件收件箱。只有当您自行启用的系统「快捷指令」自动化传入单条新通知或短信，或您在 App 内手动粘贴文本时，CodeDrop 才会在本机内存中完成提取并立即丢弃正文。",
        },
        {
          q: "如何把 iPhone 收到的验证码直接粘贴到 Mac 或 iPad？",
          a: "为保护隐私，跨设备复制默认关闭（仅限本机剪贴板）。如需通过 Apple 通用剪贴板同步到附近已登录同一 Apple 账户的 Mac 或 iPad，请前往「设置 → 剪贴板」开启「允许跨设备粘贴」。开启后仅对后续新复制的验证码生效，且同样遵守 45 秒自动过期。",
        },
        {
          q: "如何调整灵动岛停留时长、删除单条记录或清空历史？",
          a: "前往「设置 → 灵动岛与实时活动 → 灵动岛停留时长」，可选择 9 档预设或自定义 30 秒至 60 分钟；到期后实时活动会自动收起，App 内与历史记录仍可随时复制。在首页打开「全部历史」，向左轻扫可删除单条记录，点右上角清空按钮可一键清空全部历史、自动填充缓存与当前验证码。",
        },
      ]
    : [
        {
          q: "Does CodeDrop work with email (Gmail / Mail) and other app notifications?",
          a: "Yes. With the unified Notification automation, iOS passes the notification’s Title, Subtitle, and Body together to CodeDrop. Apple Mail, Gmail, Outlook, banking, and social apps work across 28+ languages automatically as long as those apps are checked in your Shortcuts automation—no keyword list required.",
        },
        {
          q: "How many Shortcuts do I need, and how do Auto-Copy, Dynamic Island tap-to-copy, and System AutoFill differ?",
          a: "Just 1 unified Notification automation. It handles auto-capture, Auto-Copy on Receive (on by default, toggleable under Settings → Clipboard, with a 45-second clipboard expiry), zero-jump tap-to-copy from Dynamic Island or widgets, and automatic expiry dismissal. If you prefer zero clipboard usage, enable CodeDrop under iPhone Settings → General → AutoFill & Passwords to fill OTP fields directly from the keyboard bar alongside Apple Passwords or 1Password.",
        },
        {
          q: "Does CodeDrop require Apple Intelligence? How does recognition work?",
          a: "No—CodeDrop works in full on any iPhone running iOS 26+. Its primary on-device engine combines deterministic rules, a single-pass UTF-8 Aho-Corasick lexicon automaton, and an ultra-lightweight (~24 KB) pure-Swift GBDT candidate scorer that runs in microseconds with zero cold-start lag across 28+ languages and grouped codes (like 123-456). Optional on-device Apple Intelligence (FoundationModels) is invoked only for ambiguous gray-zone messages, with entity-masked placeholders ([C1], [C2]) and constrained output.",
        },
        {
          q: "Why wasn’t a specific email or app notification detected?",
          a: "Three common causes: (1) that app hasn’t been added to your Shortcuts Notification automation yet; (2) the app hides notification previews (showing only “New message”), leaving no digits in the text; or (3) the message contained competing candidate numbers, which CodeDrop strictly declines rather than guessing—you can always use manual paste inside the app.",
        },
        {
          q: "Why doesn’t CodeDrop scan my Messages or Mail inbox automatically?",
          a: "Both iOS privacy architecture and CodeDrop’s zero-scanning design prevent apps from reading your inboxes. CodeDrop only inspects a single notification or SMS in memory when passed by your own Apple Shortcuts automation or manually pasted by you, then discards the body immediately.",
        },
        {
          q: "Can I paste copied codes onto my Mac or iPad?",
          a: "Universal Clipboard (Handoff across nearby devices signed into your Apple Account) is OFF by default (local-only) for privacy. To enable it for subsequent copies, open Settings → Clipboard and turn on Allow Cross-Device Paste. Copied codes still expire after 45 seconds.",
        },
        {
          q: "How do I change Live Activity duration or clear history?",
          a: "Open Settings → Dynamic Island & Live Activities → Live Activity Duration for 9 presets or custom 30s–60m timers; codes dismiss automatically from Dynamic Island when the timer ends while remaining available in-app. Open All History from the home screen, then swipe left to delete one record or tap Clear to remove all history, AutoFill cache, and active codes.",
        },
      ];

  return (
    <SiteLayout active="support">
      <div className="mx-auto max-w-4xl px-4 pt-9 pb-14 sm:px-8 sm:pt-16 sm:pb-16">
        <div className="inline-flex items-center gap-2 rounded-full bg-[var(--soft)] px-3.5 py-1 text-[12px] font-semibold text-[var(--action)]">
          <span>{isZh ? "帮助与支持 · App Store Support" : "Help & Support"}</span>
        </div>

        <h1 className="mt-4 text-[28px] font-bold tracking-[-0.03em] text-[var(--ink)] sm:text-[42px]">
          {isZh ? "配置指南与常见问题" : "Setup Guide & FAQ"}
        </h1>

        <p className="mt-3 max-w-2xl text-[16px] leading-[1.65] text-[var(--ink-secondary)]">
          {isZh
            ? "只需约一分钟配置 1 条「快捷指令」自动化，此后收到短信、邮件或各类 App 通知中的验证码，都能自动识别、复制并呈现在灵动岛上。"
            : "Set up one Shortcuts automation in about a minute, and verification codes from SMS, email, and app notifications will surface automatically in Dynamic Island."}
        </p>

        {/* Step-by-Step Setup */}
        <section className="mt-10">
          <h2 className="text-[22px] font-bold tracking-[-0.02em] text-[var(--ink)]">
            {isZh
              ? "配置 1 条全能通知自动化与系统自动填充"
              : "Setting Up Unified Automation & System AutoFill"}
          </h2>
          <div className="mt-5 grid gap-4 sm:grid-cols-2">
            {setupSteps.map((item) => (
              <div key={item.step} className="surface-card rounded-[24px] p-6">
                <div className="flex items-center gap-3">
                  <span className="inline-flex h-8 w-8 shrink-0 items-center justify-center rounded-full bg-[var(--soft)] font-code text-[13px] font-bold text-[var(--action)]">
                    {item.step}
                  </span>
                  <h3 className="m-0 text-[16px] font-bold text-[var(--ink)]">{item.title}</h3>
                </div>
                <p className="mt-3 mb-0 text-[14px] leading-[1.7] text-[var(--ink-secondary)]">
                  {item.detail}
                </p>
              </div>
            ))}
          </div>
        </section>

        {/* Interactive FAQ */}
        <section className="mt-14">
          <h2 className="text-[22px] font-bold tracking-[-0.02em] text-[var(--ink)]">
            {isZh ? "常见问题" : "Frequently Asked Questions"}
          </h2>

          <div className="surface-card mt-5 divide-y divide-[var(--hairline)] overflow-hidden rounded-[26px]">
            {faqs.map((item, idx) => {
              const isOpen = openIndex === idx;
              return (
                <div key={item.q}>
                  <button
                    type="button"
                    onClick={() => setOpenIndex(isOpen ? null : idx)}
                    aria-expanded={isOpen}
                    aria-controls={`faq-${idx}`}
                    className="flex w-full items-center justify-between gap-3 px-4 py-4 sm:px-6 sm:py-5 text-left cursor-pointer hover:bg-[var(--bg-canvas)]/50 transition-colors"
                  >
                    <span className="text-[14px] sm:text-[15px] font-semibold text-[var(--ink)]">
                      {item.q}
                    </span>
                    <svg
                      className={`shrink-0 text-[var(--ink-secondary)] transition-transform duration-200 ease-out ${
                        isOpen ? "rotate-180" : ""
                      }`}
                      width="18"
                      height="18"
                      viewBox="0 0 24 24"
                      fill="none"
                      stroke="currentColor"
                      strokeWidth="2"
                      strokeLinecap="round"
                      strokeLinejoin="round"
                    >
                      <path d="m6 9 6 6 6-6" />
                    </svg>
                  </button>
                  <div
                    id={`faq-${idx}`}
                    className="faq-panel"
                    data-open={isOpen ? "true" : "false"}
                  >
                    <div>
                      <div className="px-4 pb-4 sm:px-6 sm:pb-5 pt-0 text-[14px] leading-[1.75] text-[var(--ink-secondary)]">
                        {item.a}
                      </div>
                    </div>
                  </div>
                </div>
              );
            })}
          </div>
        </section>

        {/* System Requirements & Direct Contact */}
        <section className="mt-14 grid gap-4 md:grid-cols-2">
          <div className="surface-card rounded-[24px] p-6">
            <h2 className="m-0 text-[17px] font-bold text-[var(--ink)]">
              {isZh ? "系统要求与版本信息" : "System Requirements"}
            </h2>
            <dl className="mt-4 space-y-2.5 text-[14px]">
              <div className="flex justify-between gap-4">
                <dt className="text-[var(--ink-secondary)]">{isZh ? "适用设备" : "Device"}</dt>
                <dd className="m-0 font-medium text-[var(--ink)]">iPhone</dd>
              </div>
              <div className="flex justify-between gap-4">
                <dt className="text-[var(--ink-secondary)]">
                  {isZh ? "最低系统版本" : "Minimum OS"}
                </dt>
                <dd className="m-0 font-medium text-[var(--ink)]">{SITE_CONFIG.minIOS}+</dd>
              </div>
              <div className="flex justify-between gap-4">
                <dt className="text-[var(--ink-secondary)]">{isZh ? "当前版本" : "Version"}</dt>
                <dd className="m-0 font-code font-medium text-[var(--ink)]">
                  v{SITE_CONFIG.version}
                </dd>
              </div>
              <div className="flex flex-wrap justify-between gap-x-4 gap-y-1">
                <dt className="text-[var(--ink-secondary)]">Bundle ID</dt>
                <dd className="m-0 font-code text-[13px] text-[var(--ink)] break-all">
                  {SITE_CONFIG.bundleId}
                </dd>
              </div>
            </dl>
          </div>

          <div className="surface-card flex flex-col justify-between rounded-[24px] p-6">
            <div>
              <h2 className="m-0 text-[17px] font-bold text-[var(--ink)]">
                {isZh ? "联系开发者与问题反馈" : "Contact & Bug Reports"}
              </h2>
              <p className="mt-2.5 text-[14px] leading-[1.65] text-[var(--ink-secondary)]">
                {isZh
                  ? "遇到未识别的通知或短信格式、灵动岛显示异常或功能建议？请将真实验证码替换为占位数字后发送样本，我们会尽快跟进。"
                  : "Found an unrecognized notification or SMS format, or a bug? Replace real verification digits with placeholders before sending a sample."}
              </p>
            </div>
            <div className="mt-5 flex flex-wrap gap-2.5">
              <a
                href={`mailto:${SITE_CONFIG.supportEmail}?subject=CodeDrop%20Support`}
                className="pressable inline-flex min-h-[44px] items-center rounded-full bg-[var(--action-fill)] px-4 text-[13px] font-semibold text-white hover:bg-[var(--action-fill-hover)] no-underline"
              >
                {SITE_CONFIG.supportEmail}
              </a>
              <a
                href={SITE_CONFIG.issuesUrl}
                target="_blank"
                rel="noreferrer"
                className="pressable inline-flex min-h-[44px] items-center rounded-full border border-[var(--hairline-strong)] px-4 text-[13px] font-medium text-[var(--ink)] hover:border-[var(--action)] no-underline"
              >
                GitHub Issues
              </a>
            </div>
          </div>
        </section>
      </div>
    </SiteLayout>
  );
}
