import { SiteLayout } from "../components/SiteLayout.tsx";
import { SITE_CONFIG, useApp } from "../lib/appContext.tsx";

export function TermsPage() {
  const { lang } = useApp();
  const isZh = lang === "zh";

  const clauses = isZh
    ? [
        {
          title: "1. 服务说明",
          body: "CodeDrop 是一款运行于 iPhone 本机的验证码辅助提取与复制工具，可用于处理您通过快捷指令或手动方式提供的短信、邮件与各类 App 通知文本。使用本应用即表示您同意本使用条款及隐私政策。",
        },
        {
          title: "2. 服务名称辨认免责声明",
          body: "CodeDrop 会尝试从消息签名、通知标题、与验证码匹配的域名或正文上下文中提取来源服务名称（例如网站、邮箱或应用名）。显示的名称仅供您快速辨认，无法验证或证明发送方的真实身份。请始终在确认操作安全后再输入验证码，切勿向陌生人泄露任何验证码。",
        },
        {
          title: "3. 可复制时长与实际有效期",
          body: "您在 CodeDrop 中设置的「可复制时长」（30 秒至 60 分钟）仅控制实时活动及历史记录中「复制」入口的可用期限，无法延长发码平台实际设定的验证码有效期。",
        },
        {
          title: "4. 系统快捷指令与 iOS 平台依赖",
          body: "自动收码、后台免跳转复制及后台到期收起功能依赖于 Apple iOS 系统的「快捷指令」自动化、实时活动与通知机制。受系统电源管理、权限配置或未来 iOS 版本变更影响，后台执行时机可能有所延迟，您始终可以通过 App 内的手动入口完成识别与复制。",
        },
        {
          title: "5. 责任限制",
          body: "CodeDrop 按「现状」（AS IS）提供。在适用法律允许的最大范围内，开发者不对因短信格式变化、系统自动化未触发、剪贴板自动过期或第三方服务异常导致的登录延误或间接损失承担责任。",
        },
        {
          title: "6. 条款更新与联系方式",
          body: `我们可能随应用功能演进更新本条款，最新版本将在本页面发布。如有疑问，请联系 ${SITE_CONFIG.supportEmail} 或访问 GitHub 仓库反馈。`,
        },
      ]
    : [
        {
          title: "1. Scope of Service",
          body: "CodeDrop is a local utility for iPhone that helps extract and copy one-time verification codes from SMS, email, and app notification text provided by you. By using CodeDrop, you agree to these Terms of Use and our Privacy Policy.",
        },
        {
          title: "2. Service Name Disclaimer",
          body: "CodeDrop attempts to infer a service name from message signatures, notification titles, matching domains, or surrounding text. Displayed service names are for visual convenience only and do not verify or authenticate the identity of the sender. Never share one-time verification codes with untrusted parties.",
        },
        {
          title: "3. Copyable Duration vs. Issuer Expiration",
          body: 'The "Copyable Duration" setting (30 seconds to 60 minutes) only controls how long CodeDrop keeps the Copy action enabled. It does not extend the actual expiration time enforced by the service issuing the verification code.',
        },
        {
          title: "4. Dependency on Apple Shortcuts & iOS",
          body: "Automatic capture, background copy, and background activity dismissal rely on Apple iOS Shortcuts automations, Live Activities, and system scheduling. Execution timing may vary depending on iOS permissions or system power states; manual entry remains available inside the app at any time.",
        },
        {
          title: "5. Limitation of Liability",
          body: 'CodeDrop is provided "AS IS" without warranty of any kind. To the maximum extent permitted by applicable law, the developer is not liable for indirect or incidental damages arising from unrecognized SMS formats, system automation delays, clipboard expiration, or third-party service issues.',
        },
        {
          title: "6. Updates & Contact",
          body: `We may update these Terms as CodeDrop evolves, with the latest version published on this page. For inquiries, contact ${SITE_CONFIG.supportEmail} or open an issue on GitHub.`,
        },
      ];

  return (
    <SiteLayout active="terms">
      <div className="mx-auto max-w-3xl px-4 pt-9 pb-14 sm:px-8 sm:pt-16 sm:pb-16">
        <div className="inline-flex items-center gap-2 rounded-full bg-[var(--soft)] px-3.5 py-1 text-[12px] font-semibold text-[var(--action)]">
          <span>{isZh ? "使用条款 · Legal" : "Terms of Use · Legal"}</span>
        </div>

        <h1 className="mt-4 text-[28px] font-bold tracking-[-0.03em] text-[var(--ink)] sm:text-[42px]">
          {isZh ? "CodeDrop 使用条款" : "CodeDrop Terms of Use"}
        </h1>

        <p className="mt-3 text-[14px] text-[var(--ink-secondary)]">
          {isZh
            ? `生效日期：${SITE_CONFIG.effectiveDateZh}`
            : `Effective Date: ${SITE_CONFIG.effectiveDateEn}`}
        </p>

        <div className="mt-10 space-y-8">
          {clauses.map((clause) => (
            <section
              key={clause.title}
              className="border-b border-[var(--hairline)] pb-8 last:border-b-0"
            >
              <h2 className="text-[19px] font-bold tracking-[-0.015em] text-[var(--ink)]">
                {clause.title}
              </h2>
              <p className="mt-3 m-0 text-[15px] leading-[1.75] text-[var(--ink-secondary)]">
                {clause.body}
              </p>
            </section>
          ))}
        </div>
      </div>
    </SiteLayout>
  );
}
