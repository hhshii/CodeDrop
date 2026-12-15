import { SiteLayout } from "../components/SiteLayout.tsx";
import { SITE_CONFIG, useApp } from "../lib/appContext.tsx";

interface PolicySection {
  id: string;
  title: string;
  paragraphs: string[];
  bullets?: string[];
}

export function PrivacyPage() {
  const { lang } = useApp();
  const isZh = lang === "zh";

  const sections: PolicySection[] = isZh
    ? [
        {
          id: "summary",
          title: "1. 核心承诺：不收集任何个人数据",
          paragraphs: [
            "CodeDrop 是一款完全在您的 iPhone 本机运行的验证码识别与复制工具，支持短信、邮件与各类 App 通知。我们不收集、不存储、不传输、不出售也不与任何第三方共享您的任何个人数据、通知或短信内容、验证码或使用习惯。",
            "对应 Apple App Store 的「App 隐私」标签，CodeDrop 的数据收集类别为：不收集任何数据（Data Not Collected）。",
          ],
        },
        {
          id: "sms",
          title: "2. 通知与短信内容如何被处理",
          paragraphs: [
            "CodeDrop 无法、也不会主动扫描或读取您的「信息」收件箱、邮件收件箱或其他 App 的通知历史。App 仅在以下由您主动触发的情况下，在设备内存中接收单条文本（例如通知标题、副标题与正文）：",
          ],
          bullets: [
            "您自行在系统「快捷指令」中配置并启用的「通知」个人自动化（如信息、邮件、银行、社交等您选定的 App）或「收到信息」个人自动化将对应文本传入 CodeDrop；",
            "您在 App 的手动识别入口中主动输入、粘贴或拖入包含验证码的文本。",
          ],
        },
        {
          id: "on-device",
          title: "3. 端侧识别、Core ML 与可选 Apple Intelligence",
          paragraphs: [
            "验证码的提取、服务名称识别与歧义判断全部在您的 iPhone 本机完成（结合本地规则引擎与本机 Core ML 模型）。",
            "若您的设备支持且您在设置中主动开启了 Apple Intelligence 辅助识别，CodeDrop 会先将文本中的非候选数字遮罩，并将候选验证码替换为占位符（例如 [C1]、[C2]），再调用系统本机的 FoundationModels（SystemLanguageModel）进行推理。整个过程均在设备端运行，不会将任何消息发送至开发者服务器。",
          ],
        },
        {
          id: "storage",
          title: "4. 本机存储与历史记录",
          paragraphs: [
            "为了在概览、灵动岛、小组件与历史记录中展示最近收到的验证码，CodeDrop 仅在您的设备受保护的本地容器 / 钥匙串（Keychain）中保存最多 200 条记录。每条记录仅包含：提取出的验证码、识别到的来源服务名（如有）、来源类型（快捷指令或手动）以及接收与到期时间。",
            "通知与短信完整正文绝不会被写入历史记录或持久化存储。您可以随时在「历史」页面向左轻扫删除单条记录，或点击右上角清除按钮一键清空所有历史与当前验证码；卸载 App 亦会移除本地数据。",
          ],
        },
        {
          id: "clipboard",
          title: "5. 剪贴板安全与跨设备复制",
          paragraphs: [
            "当您点击「复制」时，CodeDrop 会将验证码写入系统剪贴板，并设置自动过期时间：最长保留 45 秒，且不会超过该验证码的可复制时限。",
            "「跨设备复制」（通过 Apple 通用剪贴板共享至同一 Apple 账户下开启接力的附近设备）默认关闭（localOnly）。仅当您在「设置」→「剪贴板」中主动开启后，新复制的验证码才允许通过 Apple 系统级通用剪贴板同步。",
          ],
        },
        {
          id: "surfaces",
          title: "6. 实时活动、灵动岛与本地通知",
          paragraphs: [
            "锁屏界面的实时活动卡片会隐藏验证码明文，需要解锁后方可复制。备用本地通知仅用于提醒您收到验证码或执行受限的后台复制 / 到期收起流程，通知内容绝不包含验证码数字或短信正文。",
            "在使用备用快捷指令复制路径时，CodeDrop 会在本机受保护的缓存目录写入一次性请求标识文件，有效期不超过 30 秒且在读取后即刻失效，不包含明文短信。",
          ],
        },
        {
          id: "network",
          title: "7. 零网络请求与无第三方 SDK",
          paragraphs: [
            "CodeDrop 不包含任何远程服务器接口、不发起网络请求、不需要注册账号，且未集成任何第三方分析、崩溃上报或广告追踪 SDK。",
          ],
        },
        {
          id: "children-updates",
          title: "8. 儿童隐私与政策更新",
          paragraphs: [
            "由于 CodeDrop 不收集任何个人数据，因此也不会收集未满 13 周岁（或当地法定年龄）儿童的任何信息。",
            "如果未来版本因新增功能而需要调整本隐私政策，我们会在本页面更新修订内容并标注最新生效日期。",
          ],
        },
        {
          id: "contact",
          title: "9. 联系我们",
          paragraphs: [
            `如您对本隐私政策或 CodeDrop 的数据处理方式有任何疑问，请通过 GitHub Issues 或支持邮箱 ${SITE_CONFIG.supportEmail} 与开发者联系。`,
          ],
        },
      ]
    : [
        {
          id: "summary",
          title: "1. Core Commitment: Data Not Collected",
          paragraphs: [
            "CodeDrop is an on-device verification code utility built for iPhone supporting SMS, email, and app notifications. We do not collect, transmit, store on external servers, sell, or share any personal data, messages, notification text, verification codes, or usage analytics.",
            'For the Apple App Store "App Privacy" nutrition label, CodeDrop falls under: Data Not Collected.',
          ],
        },
        {
          id: "sms",
          title: "2. How Notification & SMS Text Is Processed",
          paragraphs: [
            "CodeDrop cannot and does not scan or read your Messages inbox, Mail inbox, or other apps’ notification history. Text (such as a notification’s Title, Subtitle, and Body) is processed strictly in memory on your iPhone only when explicitly provided by you through:",
          ],
          bullets: [
            "A personal Notification automation (for Messages, Mail, Gmail, banking, social, or other apps you choose) or Messages automation that you configure and enable in Apple Shortcuts; or",
            "Text you manually type, paste, or drag into CodeDrop’s manual recognition composer.",
          ],
        },
        {
          id: "on-device",
          title: "3. On-Device Recognition, Core ML & Optional Apple Intelligence",
          paragraphs: [
            "All OTP extraction, service name detection, and ambiguity checks run 100% locally on your iPhone using heuristic rules and a bundled Core ML model.",
            "If your device supports Apple Intelligence and you opt in under Settings, CodeDrop masks unrelated digits and replaces candidate codes with placeholders (such as [C1], [C2]) before running Apple’s on-device FoundationModels (SystemLanguageModel). No message text is ever sent to developer servers.",
          ],
        },
        {
          id: "storage",
          title: "4. Local Storage & History",
          paragraphs: [
            "To display active and recent codes in the app, Live Activities, and Widgets, CodeDrop stores up to 200 records locally on your device using protected local storage and iOS Keychain. Each entry contains only the extracted code, optional detected service name, capture source (shortcut or manual), and timestamps.",
            "Full SMS and notification bodies are never written to history or persisted to disk. You can swipe to delete any individual code or clear all history and active codes at any time inside the History tab. Uninstalling the app removes local storage.",
          ],
        },
        {
          id: "clipboard",
          title: "5. Clipboard Security & Optional Cross-Device Copy",
          paragraphs: [
            "When you copy a code, CodeDrop places it on the system pasteboard with an automatic expiration of at most 45 seconds (and never longer than the code’s configured copyable duration).",
            "Cross-Device Copy (Apple Universal Clipboard via Handoff to nearby devices signed into your Apple Account) is OFF by default (local-only). It is only enabled for subsequent copies if you explicitly turn it on under Settings → Clipboard.",
          ],
        },
        {
          id: "surfaces",
          title: "6. Live Activities, Dynamic Island & Local Notifications",
          paragraphs: [
            "Lock Screen Live Activity banners hide verification code digits and require unlocking to copy. Fallback local notifications never contain verification codes or SMS message text.",
            "When using the optional backup Shortcut copy path, CodeDrop creates a one-time request token in a protected local file that expires within 30 seconds and is invalidated immediately after read.",
          ],
        },
        {
          id: "network",
          title: "7. Zero Network Requests & No Third-Party SDKs",
          paragraphs: [
            "CodeDrop makes zero network requests, requires no account or sign-in, and integrates zero third-party analytics, crash-reporting, or advertising SDKs.",
          ],
        },
        {
          id: "children-updates",
          title: "8. Children’s Privacy & Policy Updates",
          paragraphs: [
            "Because CodeDrop does not collect any personal information from anyone, it does not knowingly collect information from children under 13 (or the applicable age in your jurisdiction).",
            "If we update this Privacy Policy in a future release, we will post the revised version on this page with an updated effective date.",
          ],
        },
        {
          id: "contact",
          title: "9. Contact Us",
          paragraphs: [
            `If you have any questions about this Privacy Policy or how CodeDrop handles data on your device, please reach out via GitHub Issues or email ${SITE_CONFIG.supportEmail}.`,
          ],
        },
      ];

  return (
    <SiteLayout active="privacy">
      <div className="mx-auto max-w-3xl px-4 pt-9 pb-14 sm:px-8 sm:pt-16 sm:pb-16">
        <div className="inline-flex items-center gap-2 rounded-full bg-[var(--soft)] px-3.5 py-1 text-[12px] font-semibold text-[var(--action)]">
          <span>{isZh ? "隐私政策 · App Store 合规文档" : "Privacy Policy · App Store"}</span>
        </div>

        <h1 className="mt-4 text-[28px] font-bold tracking-[-0.03em] text-[var(--ink)] sm:text-[42px]">
          {isZh ? "CodeDrop 隐私政策" : "CodeDrop Privacy Policy"}
        </h1>

        <p className="mt-3 text-[14px] text-[var(--ink-secondary)]">
          {isZh
            ? `生效日期：${SITE_CONFIG.effectiveDateZh} · 适用于 ${SITE_CONFIG.appName}（${SITE_CONFIG.bundleId}）`
            : `Effective Date: ${SITE_CONFIG.effectiveDateEn} · Applies to ${SITE_CONFIG.appName} (${SITE_CONFIG.bundleId})`}
        </p>

        {/* App Store Privacy Label Quick Card */}
        <div className="surface-card mt-8 rounded-[26px] p-6">
          <div className="flex items-start gap-3.5">
            <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-2xl bg-[var(--soft)] text-[var(--action)]">
              <svg
                width="20"
                height="20"
                viewBox="0 0 24 24"
                fill="none"
                stroke="currentColor"
                strokeWidth="2.2"
                strokeLinecap="round"
                strokeLinejoin="round"
              >
                <path d="M12 22s8-4 8-10V5l-8-3-8 3v7c0 6 8 10 8 10z" />
                <path d="m9 12 2 2 4-4" />
              </svg>
            </div>
            <div>
              <div className="text-[16px] font-bold text-[var(--ink)]">
                {isZh ? "未收集任何数据（Data Not Collected）" : "Data Not Collected"}
              </div>
              <p className="mt-1 m-0 text-[14px] leading-[1.6] text-[var(--ink-secondary)]">
                {isZh
                  ? "开发者不会从此 App 中收集任何数据。所有短信解析、历史记录与剪贴板定时清除均完全在您的 iPhone 本地执行。"
                  : "The developer does not collect any data from this app. All SMS parsing, history storage, and clipboard expiration happen strictly on your iPhone."}
              </p>
            </div>
          </div>
        </div>

        {/* Policy Body */}
        <div className="mt-10 space-y-8">
          {sections.map((section) => (
            <section
              key={section.id}
              id={section.id}
              className="border-b border-[var(--hairline)] pb-8 last:border-b-0"
            >
              <h2 className="text-[20px] font-bold tracking-[-0.015em] text-[var(--ink)]">
                {section.title}
              </h2>
              <div className="mt-3 space-y-3 text-[15px] leading-[1.75] text-[var(--ink-secondary)]">
                {section.paragraphs.map((p) => (
                  <p key={p} className="m-0">
                    {p}
                  </p>
                ))}
                {section.bullets && (
                  <ul className="mt-2 space-y-2 pl-5 list-disc text-[var(--ink)]">
                    {section.bullets.map((b) => (
                      <li key={b}>{b}</li>
                    ))}
                  </ul>
                )}
              </div>
            </section>
          ))}
        </div>

        {/* Contact Action Footer */}
        <div className="surface-card mt-6 flex flex-col gap-4 rounded-[24px] p-6 sm:flex-row sm:items-center sm:justify-between">
          <div>
            <div className="text-[15px] font-semibold text-[var(--ink)]">
              {isZh ? "需要进一步说明？" : "Questions about privacy?"}
            </div>
            <div className="mt-0.5 text-[13px] text-[var(--ink-secondary)]">
              {SITE_CONFIG.supportEmail}
            </div>
          </div>
          <div className="flex flex-wrap gap-2.5">
            <a
              href={`mailto:${SITE_CONFIG.supportEmail}?subject=CodeDrop%20Privacy`}
              className="pressable inline-flex h-10 items-center rounded-full bg-[var(--action)] px-4 text-[13px] font-semibold text-white hover:bg-[var(--action-hover)] no-underline"
            >
              {isZh ? "发送邮件" : "Email Support"}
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
      </div>
    </SiteLayout>
  );
}
