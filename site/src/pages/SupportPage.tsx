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
          title: "导入快捷指令模板",
          detail:
            "打开 CodeDrop，在「概览」点击「设置快捷指令」（或前往「设置」→「快捷指令」），选择短信语言并点击「添加快捷指令」，在分享菜单中选取「快捷指令」完成导入。",
        },
        {
          step: "2",
          title: "启用「信息」自动化",
          detail:
            "打开系统「快捷指令」App →「自动化」标签页，确认或新建「收到信息」个人自动化，将触发条件设为包含「验证码」等关键词，并开启「立即运行」。",
        },
        {
          step: "3",
          title: "绑定识别操作与锁屏权限",
          detail:
            "手动创建时，添加 CodeDrop 的「识别验证码短信」操作，将「短信正文」绑定到「自动化输入」中的信息内容；如需在锁屏时接收提醒，在快捷指令隐私设置中允许「锁定时运行」。",
        },
        {
          step: "4",
          title: "开启实时活动与备用通知",
          detail:
            "在 CodeDrop「设置」→「通知状态」中确认已启用「实时活动」与「备用通知」。设置完成后，日常收到验证码短信时灵动岛将自动弹出，无需再打开 App。",
        },
      ]
    : [
        {
          step: "1",
          title: "Import the Shortcut Template",
          detail:
            'Open CodeDrop, tap "Set Up Shortcuts" in Overview (or Settings → Shortcuts), choose your SMS keyword language, and share the template to the Apple Shortcuts app.',
        },
        {
          step: "2",
          title: "Enable Messages Automation",
          detail:
            'Open the Apple Shortcuts app → Automation tab. Enable the "Message" personal automation matching keywords such as "code" or "OTP", and select "Run Immediately".',
        },
        {
          step: "3",
          title: "Bind Message Content & Lock Screen Option",
          detail:
            'If creating manually, add CodeDrop’s "Recognize Verification Code SMS" action and bind "Message Text" to the Automation Input. Allow "Run While Locked" in the shortcut’s privacy settings if desired.',
        },
        {
          step: "4",
          title: "Allow Live Activities & Fallback Notifications",
          detail:
            "Check Settings → Notification Status in CodeDrop to confirm Live Activities and Fallback Notifications are enabled. New verification codes will appear directly in Dynamic Island.",
        },
      ];

  const faqs: FaqItem[] = isZh
    ? [
        {
          q: "为什么 CodeDrop 不能自动读取我的所有历史短信？",
          a: "出于 iOS 系统隐私模型与 CodeDrop 的零扫描设计原则，App 无法直接访问您的短信收件箱。只有当系统「快捷指令」在收到匹配关键词的新短信时主动传入正文，或您手动输入/粘贴短信时，CodeDrop 才会进行本机提取。",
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
          q: "为什么某条验证码短信没有触发自动识别？",
          a: "常见原因包括：（1）短信正文未包含您所选自动化模板的触发关键词，可在系统「快捷指令」中为常见用语补充「收到信息」条件，或点首页右上角书写图标手动粘贴 / 拖入短信；（2）正文中同时存在两个冲突的验证码，为避免误复制，CodeDrop 会主动放弃选择并保留原文供您手动确认。",
        },
        {
          q: "如何调整验证码的可复制时长或配置后台自动到期收起？",
          a: "前往「设置」→「灵动岛样式」→「可复制时长」，可选择 9 档预设或自定义 30 秒至 60 分钟（新时长从下一条验证码起生效）。若希望在使用其他 App 时到期自动收起灵动岛，可在「设置」→「快捷指令」→「更多选项」中开启「后台到期收起」并导入对应模板。",
        },
        {
          q: "如何删除某条记录或彻底清空本地历史？",
          a: "在底部切换到「历史」标签页，向左轻扫即可删除单条验证码；点击右上角的清除按钮并确认，可立即清空全部历史记录与当前有效验证码。短信完整正文从不写入历史。",
        },
      ]
    : [
        {
          q: "Why doesn’t CodeDrop scan my Messages inbox automatically?",
          a: "Both iOS privacy architecture and CodeDrop’s on-device design prevent apps from reading your SMS inbox. CodeDrop only receives a single message when your Apple Shortcuts automation triggers on matching keywords, or when you manually paste or drop text into the composer.",
        },
        {
          q: "How does zero-jump copy from Dynamic Island work?",
          a: "On iOS 27+, tapping Copy in Dynamic Island writes directly to your clipboard in the background, verifies the write, displays a green checkmark, and dismisses the activity. If a system state blocks background pasteboard access, you can import the optional Backup Copy template under Settings → Shortcuts → More Options.",
        },
        {
          q: "Can I paste copied codes onto my Mac or iPad?",
          a: "Cross-Device Copy (Apple Universal Clipboard via Handoff) is OFF by default for privacy. To enable it for future copies, open Settings → Clipboard and turn on Cross-Device Copy.",
        },
        {
          q: "Why wasn’t a specific SMS automatically detected?",
          a: "Two common reasons: (1) the message did not match your Shortcut automation keyword trigger — you can add another keyword in Shortcuts or use the manual composer / drag-and-drop in CodeDrop; or (2) the message contained two conflicting candidate codes, in which case CodeDrop safely declines rather than guessing.",
        },
        {
          q: "How do I change the copyable duration or auto-dismiss expired activities?",
          a: "Go to Settings → Dynamic Island Style → Copyable Duration to pick from 9 presets or set a custom duration between 30 seconds and 60 minutes (applies to new codes). To dismiss expired Live Activities while using other apps, enable Background Auto-Dismiss under Settings → Shortcuts → More Options.",
        },
        {
          q: "How do I delete individual codes or clear all history?",
          a: "Open the History tab and swipe left on any row to remove a single record, or tap the trash button in the top-right corner to clear all history and active codes. Full SMS text is never saved.",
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
            ? "只需两分钟完成一次「快捷指令」自动化配置，此后每次收到验证码短信都会自动出现在灵动岛上。"
            : "Spend two minutes setting up Messages automation once, and every future verification code surfaces automatically in Dynamic Island."}
        </p>

        {/* Step-by-Step Setup */}
        <section className="mt-10">
          <h2 className="text-[22px] font-bold tracking-[-0.02em] text-[var(--ink)]">
            {isZh ? "接入 iPhone 短信自动化" : "Setting Up iPhone Messages Automation"}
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
