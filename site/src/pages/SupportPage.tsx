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
          title: "导入「通知触发」模板（推荐）",
          detail:
            "打开 CodeDrop，在引导页或「设置」→「快捷指令」中选择「通知触发」，点击添加模板并在分享菜单里选「快捷指令」保存。全语言通用，无需维护关键词。",
        },
        {
          step: "2",
          title: "勾选需要监听的 App（含邮件与银行）",
          detail:
            "在系统「快捷指令」→「自动化」中打开刚导入的通知自动化并设为「立即运行」。除默认的「信息」外，可按需多勾选 Apple 邮件、Gmail、Outlook、银行或社交 App。",
        },
        {
          step: "3",
          title: "备选：按短信关键词触发",
          detail:
            "如果只希望监听系统「信息」App，可在 CodeDrop 内切换到「短信关键词」模式，选择 12 种语言之一导入模板；手动新建时将通知的「标题 / 副标题 / 正文」传入「识别验证码短信」。",
        },
        {
          step: "4",
          title: "开启实时活动与通知预览",
          detail:
            "在 CodeDrop「设置」→「通知状态」中启用「实时活动」与「备用通知」，并确认目标 App 的系统通知预览可见正文。此后收到短信或邮件验证码时灵动岛将自动弹出。",
        },
      ]
    : [
        {
          step: "1",
          title: "Import Notification Trigger (Recommended)",
          detail:
            'Open CodeDrop, select "Notification Trigger" in onboarding or Settings → Shortcuts, and share the template to Apple Shortcuts. Works across all languages with no keyword list to maintain.',
        },
        {
          step: "2",
          title: "Pick Your Apps (Messages, Mail, Gmail & More)",
          detail:
            'In Apple Shortcuts → Automation, enable the automation and choose "Run Immediately". Alongside Messages, check Mail, Gmail, Outlook, banking, or social apps you want CodeDrop to monitor.',
        },
        {
          step: "3",
          title: "Alternative: SMS Keyword Trigger",
          detail:
            'Prefer Messages-only filtering? Switch to "SMS Keywords" in CodeDrop and import any of the 12 language templates. Manual Notification setups should pass Title, Subtitle, and Body to CodeDrop.',
        },
        {
          step: "4",
          title: "Enable Live Activities & Notification Previews",
          detail:
            "Allow Live Activities and Fallback Notifications in CodeDrop Settings, and keep notification previews visible for monitored apps so codes surface automatically in Dynamic Island.",
        },
      ];

  const faqs: FaqItem[] = isZh
    ? [
        {
          q: "除了短信，CodeDrop 还支持邮件、银行或社交 App 的验证码吗？",
          a: "支持！推荐使用「通知触发」模式：模板会自动把通知的标题、副标题与正文一并传入 CodeDrop，因此 Apple 邮件、Gmail、Outlook、银行与社交 App 只要推送的通知里包含验证码（包括放在副标题中的邮件验证码），在快捷指令自动化中勾选对应 App 后即可自动识别。",
        },
        {
          q: "为什么某条邮件或银行通知没有自动提取到验证码？",
          a: "常见原因有三类：（1）对应 App 尚未添加到系统「快捷指令」的通知自动化监听列表中；（2）该 App 关闭了通知预览（锁屏或横幅只显示「您有一条新消息」），导致系统传给快捷指令的文本里没有数字；（3）正文中存在两个冲突的验证码，为避免误复制 CodeDrop 会主动放弃猜测，此时可手动粘贴或拖入原文。",
        },
        {
          q: "为什么 CodeDrop 不能自动扫描我的信息或邮件收件箱？",
          a: "出于 iOS 系统隐私模型与 CodeDrop 的零扫描设计原则，App 无法直接读取您的短信或邮件收件箱。只有当您配置的系统「快捷指令」自动化传入单条新通知/短信，或您手动输入/粘贴文本时，CodeDrop 才会进行本机提取。",
        },
        {
          q: "如何在灵动岛里免跳转直接复制？备用复制路径是什么？",
          a: "在 iOS 27 及以上系统中，点击灵动岛上的「复制」按钮会优先在后台直接写入剪贴板，确认写入成功后亮起绿色勾号并收起。如果个别系统状态拒绝后台写入，可在「设置」→「快捷指令」→「更多选项」中导入「备用复制模板」并启用对应的通知自动化作为后备通道。",
        },
        {
          q: "如何把 iPhone 收到的验证码直接粘贴到 Mac 或 iPad？",
          a: "默认情况下「跨设备复制」处于关闭状态以保护剪贴板隐私。如需使用 Apple 通用剪贴板（接力），请前往「设置」→「剪贴板」开启「跨设备复制」。此开关仅对之后新复制的验证码生效。",
        },
        {
          q: "如何调整验证码的可复制时长、删除单条记录或清空历史？",
          a: "前往「设置」→「灵动岛样式」→「可复制时长」可选择 9 档预设或自定义 30 秒至 60 分钟。在底部「历史」页向左轻扫可删除单条记录，点右上角垃圾桶可清空全部历史与当前有效码。通知与短信完整正文从不写入历史。",
        },
      ]
    : [
        {
          q: "Does CodeDrop work with email (Gmail / Mail) and other app notifications?",
          a: "Yes! With the recommended Notification Trigger, CodeDrop receives the notification’s Title, Subtitle, and Body together—so Apple Mail, Gmail, Outlook, banking, and social apps work seamlessly as long as you select those apps in your Shortcuts Notification automation.",
        },
        {
          q: "Why wasn’t a specific email or app notification detected?",
          a: "Three common causes: (1) that app hasn’t been checked in your Shortcuts Notification automation yet; (2) the app hides notification previews (showing only “New message”), so no digits are present in the notification text; or (3) the message had two conflicting candidate codes, in which case CodeDrop safely declines instead of guessing—use manual paste anytime.",
        },
        {
          q: "Why doesn’t CodeDrop scan my Messages or Mail inbox automatically?",
          a: "Both iOS privacy architecture and CodeDrop’s zero-scanning design prevent apps from reading your inboxes. CodeDrop only processes a single notification or SMS text when passed by your own Apple Shortcuts automation or manually entered by you.",
        },
        {
          q: "How does zero-jump copy from Dynamic Island work?",
          a: "On iOS 27+, tapping Copy in Dynamic Island writes directly to your clipboard in the background, verifies the write, displays a green checkmark, and dismisses the activity. If a system state blocks background pasteboard access, import the optional Backup Copy template under Settings → Shortcuts → More Options.",
        },
        {
          q: "Can I paste copied codes onto my Mac or iPad?",
          a: "Cross-Device Copy (Apple Universal Clipboard via Handoff) is OFF by default for privacy. To enable it for future copies, open Settings → Clipboard and turn on Cross-Device Copy.",
        },
        {
          q: "How do I change copyable duration or clear history?",
          a: "Go to Settings → Dynamic Island Style → Copyable Duration for 9 presets or custom 30s–60m timers. In the History tab, swipe left to delete a single record or tap the trash button to clear all history and active codes. Full message text is never saved.",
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
            ? "只需两分钟完成一次「快捷指令」自动化配置，此后收到短信、邮件或各类 App 通知中的验证码都会自动出现在灵动岛上。"
            : "Spend two minutes setting up Shortcuts automation once, and verification codes from SMS, email, and supported app notifications will surface automatically in Dynamic Island."}
        </p>

        {/* Step-by-Step Setup */}
        <section className="mt-10">
          <h2 className="text-[22px] font-bold tracking-[-0.02em] text-[var(--ink)]">
            {isZh
              ? "接入 iPhone 通知与短信自动化"
              : "Setting Up Notification & Messages Automation"}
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
                  <div className="faq-panel" data-open={isOpen ? "true" : "false"}>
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
                  ? "遇到未识别的短信格式、灵动岛显示异常或功能建议？请附上脱敏后的短信模板（替换真实验证码数字），我们会尽快跟进。"
                  : "Found an unrecognized SMS format or a bug? Please replace real verification digits with placeholders before sending us a sample."}
              </p>
            </div>
            <div className="mt-5 flex flex-wrap gap-2.5">
              <a
                href={`mailto:${SITE_CONFIG.supportEmail}?subject=CodeDrop%20Support`}
                className="pressable inline-flex h-10 items-center rounded-full bg-[var(--action)] px-4 text-[13px] font-semibold text-white hover:bg-[var(--action-hover)] no-underline"
              >
                {SITE_CONFIG.supportEmail}
              </a>
              <a
                href={SITE_CONFIG.issuesUrl}
                target="_blank"
                rel="noreferrer"
                className="pressable inline-flex h-10 items-center rounded-full border border-[var(--hairline-strong)] px-4 text-[13px] font-medium text-[var(--ink)] hover:border-[var(--action)] no-underline"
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
