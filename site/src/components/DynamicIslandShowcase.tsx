import { useEffect, useState } from "react";
import { useApp } from "../lib/appContext.tsx";
import { BrandMark } from "./BrandMark.tsx";

interface SampleCode {
  id: string;
  channelZh: string;
  channelEn: string;
  serviceZh: string;
  serviceEn: string;
  rawCode: string;
  groupedCode: string;
  syncedZh: string;
  syncedEn: string;
  smsPreviewZh: string;
  smsPreviewEn: string;
}

const SAMPLE_CODES: SampleCode[] = [
  {
    id: "github",
    channelZh: "短信",
    channelEn: "SMS",
    serviceZh: "GitHub",
    serviceEn: "GitHub",
    rawCode: "048291",
    groupedCode: "048 291",
    syncedZh: "几秒钟前",
    syncedEn: "Just now",
    smsPreviewZh: "【GitHub】您的登录验证码为 048291，3 分钟内有效。@github.com #048291",
    smsPreviewEn:
      "GitHub: Your authentication code is 048291. Valid for 3 min. @github.com #048291",
  },
  {
    id: "gmail",
    channelZh: "邮件通知",
    channelEn: "Email",
    serviceZh: "Gmail · Apple",
    serviceEn: "Gmail · Apple",
    rawCode: "729418",
    groupedCode: "729 418",
    syncedZh: "2 分钟前",
    syncedEn: "2 min ago",
    smsPreviewZh: "邮件通知 · Apple 账户｜副标题：验证您的电子邮件地址 — 代码 729418",
    smsPreviewEn: "Mail Notification · Apple Account | Subtitle: Verify your email — Code 729418",
  },
  {
    id: "bank",
    channelZh: "App 通知",
    channelEn: "App Alert",
    serviceZh: "招商银行",
    serviceEn: "CMB Bank",
    rawCode: "83912046",
    groupedCode: "8391 2046",
    syncedZh: "5 分钟前",
    syncedEn: "5 min ago",
    smsPreviewZh: "【招商银行】本次动态口令 83912046，用于尾号 4092 快捷支付确认。",
    smsPreviewEn: "[CMB Bank] One-time passcode 83912046 for card ending 4092 verification.",
  },
];

export function DynamicIslandShowcase() {
  const { lang } = useApp();
  const isZh = lang === "zh";

  const [activeIndex, setActiveIndex] = useState(0);
  const [islandExpanded, setIslandExpanded] = useState(true);
  const [surfaceMode, setSurfaceMode] = useState<"island" | "lockscreen">("island");
  const [isHovering, setIsHovering] = useState(false);
  const [copiedId, setCopiedId] = useState<string | null>(null);
  const [pulseKey, setPulseKey] = useState(1);

  const active = SAMPLE_CODES[activeIndex] ?? SAMPLE_CODES[0];
  const isCopied = copiedId === active.id;

  // Auto-alternate smoothly between Dynamic Island and Lock Screen Privacy
  // Pauses cleanly while hovering/interacting, showing copy feedback, or when Reduce Motion is enabled
  useEffect(() => {
    if (isHovering || copiedId) return;
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;

    const timer = window.setInterval(() => {
      setSurfaceMode((prev) => (prev === "island" ? "lockscreen" : "island"));
    }, 4800);
    return () => window.clearInterval(timer);
  }, [isHovering, copiedId]);

  useEffect(() => {
    if (!copiedId) return;
    const timeout = window.setTimeout(() => {
      setCopiedId(null);
    }, 2500);
    return () => window.clearTimeout(timeout);
  }, [copiedId]);

  const handleCopy = (code: SampleCode) => {
    setCopiedId(code.id);
    setPulseKey((k) => k + 1);
    if (navigator.clipboard?.writeText) {
      navigator.clipboard.writeText(code.rawCode).catch(() => {});
    }
  };

  const handleSelectSample = (index: number) => {
    setActiveIndex(index);
    setCopiedId(null);
    setSurfaceMode("island");
    setIslandExpanded(true);
    setPulseKey((k) => k + 1);
  };

  const serviceName = isZh ? active.serviceZh : active.serviceEn;
  const activeSynced = isZh ? active.syncedZh : active.syncedEn;
  const isLockScreen = surfaceMode === "lockscreen";

  return (
    <div
      className="flex w-full min-w-0 flex-col items-center"
      onPointerEnter={() => setIsHovering(true)}
      onPointerLeave={() => setIsHovering(false)}
    >
      {/* Subtle passive status caption (auto-cycling indicator, no manual switches) */}
      <div className="mb-3.5 inline-flex items-center gap-2 rounded-full border border-[var(--hairline)] bg-[var(--bg-surface)]/85 px-3 py-1 text-[12px] font-medium text-[var(--ink-secondary)]">
        <span
          className={`h-1.5 w-1.5 rounded-full transition-colors duration-300 ${
            isLockScreen ? "bg-[#64b5ff]" : "bg-[var(--action)]"
          }`}
        />
        <span>
          {isLockScreen
            ? isZh
              ? "锁屏隐私卡片"
              : "Lock Screen Privacy"
            : isZh
              ? "灵动岛实时活动"
              : "Dynamic Island Live Activity"}
        </span>
      </div>

      {/* Fixed-size iPhone Frame — zero height/width shift across mode crossfades */}
      <div
        className="relative w-full max-w-[348px] rounded-[42px] sm:rounded-[50px] border-[6px] sm:border-[8px] border-[#1d1d20] dark:border-[#2c2c30] bg-[var(--bg-canvas)] p-2.5 sm:p-3"
        style={{ boxShadow: "var(--shadow-phone)" }}
      >
        <div className="relative h-[504px] sm:h-[528px] w-full overflow-hidden rounded-[32px] sm:rounded-[38px]">
          {/* Layer 1: Overview + Inline Dynamic Island */}
          <div
            aria-hidden={isLockScreen}
            className={`absolute inset-0 flex flex-col justify-between bg-[var(--bg-canvas)] px-1.5 pb-2 pt-1.5 transition-[opacity,transform] duration-[420ms] ease-[var(--ease-drawer)] ${
              isLockScreen ? "pointer-events-none opacity-0 scale-[0.985]" : "opacity-100 scale-100"
            }`}
          >
            {/* Dynamic Island (Inline Layout) */}
            <div className="relative z-20 flex flex-col items-center">
              <div
                onClick={() => setIslandExpanded((v) => !v)}
                role="button"
                tabIndex={isLockScreen ? -1 : 0}
                onKeyDown={(e) => {
                  if (e.key === "Enter" || e.key === " ") {
                    e.preventDefault();
                    setIslandExpanded((v) => !v);
                  }
                }}
                aria-label={
                  isZh
                    ? islandExpanded
                      ? "点击收起灵动岛"
                      : "点击展开灵动岛"
                    : islandExpanded
                      ? "Collapse Dynamic Island"
                      : "Expand Dynamic Island"
                }
                className={`island-spring relative w-full cursor-pointer select-none overflow-hidden bg-[var(--island-bg)] text-[#f5f5f7] shadow-lg ring-1 ring-white/10 ${
                  islandExpanded
                    ? "max-w-[308px] rounded-[30px] px-4 py-3"
                    : "max-w-[206px] rounded-full px-3 py-2"
                }`}
              >
                {islandExpanded ? (
                  <div>
                    <div className="flex items-center justify-between">
                      <div className="flex items-center gap-2 min-w-0">
                        <BrandMark size={20} variant="droplet" className="shrink-0" />
                        <span className="text-[12px] font-medium text-white/75 truncate max-w-[148px]">
                          {serviceName}
                        </span>
                      </div>
                      {!isCopied && (
                        <span className="shrink-0 rounded-full bg-white/10 px-2.5 py-0.5 text-[11px] font-semibold text-[#64b5ff]">
                          {isZh ? "验证码" : "Code"}
                        </span>
                      )}
                    </div>

                    <div
                      key={`${active.id}-${String(isCopied)}`}
                      className="state-swap mt-2.5 flex items-center justify-between gap-3"
                    >
                      {isCopied ? (
                        <div className="flex items-center gap-2 py-0.5 text-[#42d97b]">
                          <svg width="19" height="19" viewBox="0 0 24 24" fill="currentColor">
                            <path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm-1.2 14.2-3.5-3.5 1.4-1.4 2.1 2.1 5.3-5.3 1.4 1.4-6.7 6.7z" />
                          </svg>
                          <div className="text-left">
                            <div className="text-[13px] font-semibold leading-tight">
                              {isZh ? "已复制验证码" : "Code Copied"}
                            </div>
                            <div className="text-[11px] text-white/60">
                              {isZh ? "45 秒后剪贴板自动过期" : "Auto-clears in 45s"}
                            </div>
                          </div>
                        </div>
                      ) : (
                        <>
                          <div className="min-w-0">
                            <div className="font-code text-[20px] sm:text-[22px] font-bold leading-tight tracking-[0.04em] text-white">
                              {active.rawCode}
                            </div>
                            <div className="mt-0.5 text-[11px] text-white/55">{activeSynced}</div>
                          </div>

                          <button
                            type="button"
                            tabIndex={isLockScreen ? -1 : 0}
                            onClick={(e) => {
                              e.stopPropagation();
                              handleCopy(active);
                            }}
                            className="pressable shrink-0 inline-flex items-center justify-center gap-1.5 rounded-full bg-[#0066d6] hover:bg-[#0b74e8] px-3.5 py-2 text-[13px] font-semibold text-white cursor-pointer"
                            aria-label={isZh ? "复制验证码" : "Copy verification code"}
                          >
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
                              <rect width="13" height="13" x="9" y="9" rx="2" />
                              <path d="M5 15H4a2 2 0 0 1-2-2V4a2 2 0 0 1 2-2h9a2 2 0 0 1 2 2v1" />
                            </svg>
                            <span>{isZh ? "复制" : "Copy"}</span>
                          </button>
                        </>
                      )}
                    </div>
                  </div>
                ) : (
                  <div className="flex items-center justify-between gap-2">
                    <BrandMark size={18} variant="droplet" />
                    {isCopied ? (
                      <span className="flex items-center gap-1 text-[12px] font-semibold text-[#42d97b]">
                        <svg width="13" height="13" viewBox="0 0 24 24" fill="currentColor">
                          <path d="M9 16.2 4.8 12l-1.4 1.4L9 19 21 7l-1.4-1.4z" />
                        </svg>
                        {isZh ? "已复制" : "Copied"}
                      </span>
                    ) : (
                      <span className="font-code text-[13px] font-semibold tracking-[0.04em] text-[#64b5ff]">
                        {active.rawCode}
                      </span>
                    )}
                  </div>
                )}
              </div>
            </div>

            {/* App Overview + Recent Sync List */}
            <div className="flex-1 flex flex-col justify-between pt-3 min-h-0">
              <div>
                <div className="flex items-center justify-between px-1">
                  <span className="text-[18px] font-bold tracking-[-0.02em] text-[var(--ink)]">
                    {isZh ? "验证码" : "Codes"}
                  </span>
                  <span className="inline-flex items-center gap-1 rounded-full bg-[var(--soft)] px-2.5 py-0.5 text-[11px] font-semibold text-[var(--action)]">
                    <span className="h-1.5 w-1.5 rounded-full bg-[var(--action)]" />
                    {isZh ? "自动收码中" : "Listening"}
                  </span>
                </div>

                {/* Single-shot causal ripple */}
                <div className="relative my-2 flex items-center justify-center py-1">
                  <div className="relative flex h-10 w-10 items-center justify-center">
                    <span
                      key={`r1-${pulseKey}`}
                      className="animate-ripple-once pointer-events-none absolute inset-0 rounded-full border border-[var(--action)]/50"
                    />
                    <span
                      key={`r2-${pulseKey}`}
                      className="animate-ripple-once-delay pointer-events-none absolute inset-0 rounded-full border border-[var(--action)]/30"
                    />
                    <BrandMark size={30} variant="droplet" className="relative z-10" />
                  </div>
                </div>

                {/* Focused Active Code Card */}
                <div className="surface-card rounded-[22px] p-3.5">
                  <div className="flex items-center justify-between text-[12px]">
                    <span className="font-semibold text-[var(--ink)]">{serviceName}</span>
                    <span className="text-[var(--ink-secondary)]">{activeSynced}</span>
                  </div>

                  <div
                    key={active.id}
                    className="state-swap mt-2 text-center font-code text-[26px] sm:text-[30px] font-bold tracking-[0.06em] text-[var(--ink)]"
                  >
                    {active.groupedCode}
                  </div>

                  <button
                    type="button"
                    tabIndex={isLockScreen ? -1 : 0}
                    onClick={() => handleCopy(active)}
                    className={`pressable mt-3 flex h-[40px] w-full items-center justify-center gap-2 rounded-2xl text-[13px] font-semibold text-white cursor-pointer ${
                      isCopied
                        ? "bg-[var(--success)]"
                        : "bg-[var(--action)] hover:bg-[var(--action-hover)]"
                    }`}
                  >
                    {isCopied ? (
                      <>
                        <svg width="15" height="15" viewBox="0 0 24 24" fill="currentColor">
                          <path d="M9 16.2 4.8 12l-1.4 1.4L9 19 21 7l-1.4-1.4z" />
                        </svg>
                        <span>{isZh ? "已复制（45 秒自动清除）" : "Copied (clears in 45s)"}</span>
                      </>
                    ) : (
                      <span>{isZh ? "复制验证码" : "Copy Code"}</span>
                    )}
                  </button>
                </div>

                {/* Recent Synced List */}
                <div className="mt-2.5 space-y-1.5">
                  {SAMPLE_CODES.map((item, idx) => {
                    if (idx === activeIndex) return null;
                    return (
                      <button
                        key={item.id}
                        type="button"
                        tabIndex={isLockScreen ? -1 : 0}
                        onClick={() => handleSelectSample(idx)}
                        className="pressable surface-card flex w-full items-center justify-between rounded-2xl px-3.5 py-2 text-left hover:border-[var(--action)]/50 cursor-pointer"
                      >
                        <div className="min-w-0">
                          <div className="text-[13px] font-semibold text-[var(--ink)] truncate">
                            {isZh ? item.serviceZh : item.serviceEn}
                          </div>
                          <div className="text-[11px] text-[var(--ink-secondary)]">
                            {isZh ? item.syncedZh : item.syncedEn}
                          </div>
                        </div>
                        <span className="font-code text-[14px] font-semibold text-[var(--ink-secondary)]">
                          {item.groupedCode}
                        </span>
                      </button>
                    );
                  })}
                </div>
              </div>

              {/* Bottom Simulated Tab Bar */}
              <div className="mt-2.5 flex items-center justify-around rounded-full border border-[var(--hairline)] bg-[var(--bg-surface)]/90 py-1.5 text-[11px] font-medium">
                <span className="text-[var(--action)] font-semibold">
                  {isZh ? "验证码" : "Codes"}
                </span>
                <span className="text-[var(--ink-secondary)]">{isZh ? "历史" : "History"}</span>
                <span className="text-[var(--ink-secondary)]">{isZh ? "设置" : "Settings"}</span>
              </div>
            </div>
          </div>

          {/* Layer 2: Lock Screen Privacy Surface (exact same height — zero layout shift) */}
          <div
            aria-hidden={!isLockScreen}
            className={`absolute inset-0 flex flex-col justify-between bg-gradient-to-b from-[#0f172a] via-[#132241] to-[#090d19] px-4 pb-6 pt-3 text-white transition-[opacity,transform] duration-[420ms] ease-[var(--ease-drawer)] ${
              isLockScreen ? "opacity-100 scale-100" : "pointer-events-none opacity-0 scale-[1.015]"
            }`}
          >
            <div className="flex flex-col items-center">
              <div className="h-[24px] w-[104px] rounded-full bg-[#050608] ring-1 ring-white/10" />
              <div className="mt-7 text-center">
                <div className="text-[12px] font-medium text-white/70">
                  {isZh ? "12 月 16 日 星期三" : "Wednesday, December 16"}
                </div>
                <div className="mt-1 font-code text-[56px] font-semibold leading-none tracking-[-0.03em]">
                  09:41
                </div>
              </div>
            </div>

            <div className="space-y-3">
              {/* Lock Screen Live Activity Banner (Code hidden for privacy!) */}
              <div className="rounded-[22px] bg-white/12 p-4 backdrop-blur-xl ring-1 ring-white/15">
                <div className="flex items-center justify-between gap-3">
                  <div className="flex items-center gap-2.5 min-w-0">
                    <BrandMark size={26} variant="droplet" className="shrink-0" />
                    <div className="min-w-0">
                      <div className="text-[13px] font-semibold text-white truncate">
                        {serviceName}
                      </div>
                      <div className="text-[11px] text-white/65">
                        {isZh ? "锁屏已隐藏数字 · 解锁后复制" : "Digits hidden · Unlock to copy"}
                      </div>
                    </div>
                  </div>
                  <span className="shrink-0 rounded-full bg-white/12 px-2.5 py-1 text-[11px] text-[#64b5ff]">
                    {activeSynced}
                  </span>
                </div>

                <div className="mt-3.5 flex items-center justify-between rounded-2xl bg-black/25 px-3.5 py-2.5">
                  <div className="flex items-center gap-2">
                    <svg
                      width="14"
                      height="14"
                      viewBox="0 0 24 24"
                      fill="none"
                      stroke="#64b5ff"
                      strokeWidth="2.2"
                      strokeLinecap="round"
                      strokeLinejoin="round"
                    >
                      <rect width="18" height="11" x="3" y="11" rx="2" />
                      <path d="M7 11V7a5 5 0 0 1 10 0v4" />
                    </svg>
                    <span className="font-code text-[15px] tracking-[0.22em] text-white/75">
                      ••••••
                    </span>
                  </div>
                  <button
                    type="button"
                    tabIndex={isLockScreen ? 0 : -1}
                    onClick={() => handleCopy(active)}
                    className="pressable rounded-full bg-[#0066d6] px-3 py-1 text-[12px] font-semibold text-white cursor-pointer"
                  >
                    {isCopied ? (isZh ? "已复制" : "Copied") : isZh ? "解锁复制" : "Copy"}
                  </button>
                </div>
              </div>

              <p className="m-0 text-center text-[11px] text-white/55">
                {isZh
                  ? "通知与锁屏卡片绝不包含明文验证码或原文"
                  : "Notifications & Lock Screen never expose raw OTP digits or message text"}
              </p>
            </div>
          </div>
        </div>
      </div>

      {/* Incoming Notification / SMS Sample Switcher */}
      <div className="mt-4 w-full max-w-[360px] rounded-2xl border border-[var(--hairline)] bg-[var(--bg-surface)]/80 px-3.5 py-2.5">
        <div className="flex flex-wrap items-center justify-between gap-x-2 gap-y-0.5 text-[11px] font-medium text-[var(--ink-secondary)]">
          <span>
            {isZh
              ? "模拟收到短信 / 邮件 / 通知（点击切换）："
              : "Simulate SMS, email & app alerts:"}
          </span>
          <span className="text-[var(--action)]">
            {isZh ? "自动轮播灵动岛与锁屏" : "Auto-cycles Island & Lock"}
          </span>
        </div>
        <p className="mt-1 mb-2 text-[12px] leading-relaxed text-[var(--ink)] font-normal">
          {isZh ? active.smsPreviewZh : active.smsPreviewEn}
        </p>
        <div className="flex flex-wrap gap-1.5">
          {SAMPLE_CODES.map((item, idx) => (
            <button
              key={item.id}
              type="button"
              onClick={() => handleSelectSample(idx)}
              className={`pressable rounded-full px-2.5 py-1 text-[11px] font-medium cursor-pointer ${
                idx === activeIndex
                  ? "bg-[var(--soft)] text-[var(--action)] font-semibold"
                  : "bg-[var(--bg-canvas)] text-[var(--ink-secondary)] hover:text-[var(--ink)]"
              }`}
            >
              {isZh ? item.channelZh : item.channelEn} ·{" "}
              <span className="font-code">{item.rawCode}</span>
            </button>
          ))}
        </div>
      </div>
    </div>
  );
}
