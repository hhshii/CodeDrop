import { useEffect, useState } from "react";
import { useApp } from "../lib/appContext.tsx";
import { BrandMark } from "./BrandMark.tsx";

interface SampleCode {
  id: string;
  channelZh: string;
  channelEn: string;
  serviceZh: string;
  serviceEn: string;
  glyphBg: string;
  glyphLabel: string;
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
    glyphBg: "linear-gradient(145deg, #32363f 0%, #16181d 100%)",
    glyphLabel: "GH",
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
    glyphBg: "linear-gradient(145deg, #2d9cff 0%, #0066d6 100%)",
    glyphLabel: "M",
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
    glyphBg: "linear-gradient(145deg, #ff7a45 0%, #d9363e 100%)",
    glyphLabel: "¥",
    rawCode: "83912046",
    groupedCode: "8391 2046",
    syncedZh: "5 分钟前",
    syncedEn: "5 min ago",
    smsPreviewZh: "【招商银行】本次动态口令 83912046，用于尾号 4092 快捷支付确认。",
    smsPreviewEn: "[CMB Bank] One-time passcode 83912046 for card ending 4092 verification.",
  },
];

function ServiceBadge({ item, size = "md" }: { item: SampleCode; size?: "sm" | "md" }) {
  const dim =
    size === "sm" ? "h-8 w-8 rounded-[10px] text-[11px]" : "h-9 w-9 rounded-[11px] text-[12px]";
  return (
    <span
      className={`${dim} shrink-0 inline-flex items-center justify-center font-bold tracking-[-0.02em] text-white shadow-xs ring-1 ring-white/25`}
      style={{ background: item.glyphBg }}
      aria-hidden="true"
    >
      {item.id === "gmail" ? (
        <svg
          width="15"
          height="15"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          strokeWidth="2.2"
          strokeLinecap="round"
          strokeLinejoin="round"
        >
          <rect width="20" height="16" x="2" y="4" rx="2" />
          <path d="m22 7-8.97 5.7a1.94 1.94 0 0 1-2.06 0L2 7" />
        </svg>
      ) : item.id === "bank" ? (
        <svg
          width="15"
          height="15"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          strokeWidth="2.2"
          strokeLinecap="round"
          strokeLinejoin="round"
        >
          <rect width="20" height="14" x="2" y="5" rx="2" />
          <path d="M2 10h20" />
        </svg>
      ) : (
        <svg
          width="15"
          height="15"
          viewBox="0 0 24 24"
          fill="none"
          stroke="currentColor"
          strokeWidth="2.2"
          strokeLinecap="round"
          strokeLinejoin="round"
        >
          <path d="M21 15a2 2 0 0 1-2 2H7l-4 4V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2z" />
        </svg>
      )}
    </span>
  );
}

function StatusIcons({ light = false }: { light?: boolean }) {
  const color = light ? "text-white" : "text-[var(--ink)]";
  return (
    <div className={`flex items-center gap-1.5 ${color}`} aria-hidden="true">
      {/* Cellular bars */}
      <svg width="15" height="11" viewBox="0 0 15 11" fill="currentColor">
        <rect x="0" y="7" width="2.4" height="4" rx="0.8" />
        <rect x="3.8" y="5" width="2.4" height="6" rx="0.8" />
        <rect x="7.6" y="2.8" width="2.4" height="8.2" rx="0.8" />
        <rect x="11.4" y="0.5" width="2.4" height="10.5" rx="0.8" />
      </svg>
      {/* Wi-Fi */}
      <svg
        width="14"
        height="11"
        viewBox="0 0 24 18"
        fill="none"
        stroke="currentColor"
        strokeWidth="2.4"
        strokeLinecap="round"
      >
        <path d="M2 6.5C7.5 1.5 16.5 1.5 22 6.5" />
        <path d="M5.8 10.5C9.2 7.3 14.8 7.3 18.2 10.5" />
        <circle cx="12" cy="15" r="1.4" fill="currentColor" stroke="none" />
      </svg>
      {/* Battery */}
      <div className="flex items-center gap-[1.5px]">
        <div className="h-[11px] w-[22px] rounded-[3.5px] border border-current/55 p-[1.5px] flex items-center">
          <div className="h-full w-[82%] rounded-[1.5px] bg-current" />
        </div>
        <div className="h-[4px] w-[1.5px] rounded-r-full bg-current/55" />
      </div>
    </div>
  );
}

export function DynamicIslandShowcase() {
  const { lang } = useApp();
  const isZh = lang === "zh";

  const [activeIndex, setActiveIndex] = useState(0);
  const [islandExpanded, setIslandExpanded] = useState(true);
  const [surfaceMode, setSurfaceMode] = useState<"island" | "autofill" | "lockscreen">("island");
  const [manualMode, setManualMode] = useState(false);
  const [isHovering, setIsHovering] = useState(false);
  const [copiedId, setCopiedId] = useState<string | null>(null);
  const [filledId, setFilledId] = useState<string | null>(null);

  const active = SAMPLE_CODES[activeIndex] ?? SAMPLE_CODES[0];
  const isCopied = copiedId === active.id;
  const isFilled = filledId === active.id;

  // Auto-cycle smoothly across Dynamic Island, Keyboard AutoFill, and Lock Screen
  useEffect(() => {
    if (isHovering || copiedId || filledId || manualMode) return;
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;

    const order: Array<"island" | "autofill" | "lockscreen"> = ["island", "autofill", "lockscreen"];
    const timer = window.setInterval(() => {
      setSurfaceMode((prev) => order[(order.indexOf(prev) + 1) % order.length] ?? "island");
    }, 4600);
    return () => window.clearInterval(timer);
  }, [isHovering, copiedId, filledId, manualMode]);

  useEffect(() => {
    if (!copiedId) return;
    const timeout = window.setTimeout(() => {
      setCopiedId(null);
    }, 2500);
    return () => window.clearTimeout(timeout);
  }, [copiedId]);

  useEffect(() => {
    if (!filledId) return;
    const timeout = window.setTimeout(() => {
      setFilledId(null);
    }, 2600);
    return () => window.clearTimeout(timeout);
  }, [filledId]);

  const handleCopy = (code: SampleCode) => {
    setCopiedId(code.id);
    if (navigator.clipboard?.writeText) {
      navigator.clipboard.writeText(code.rawCode).catch(() => {});
    }
  };

  const handleAutoFill = (code: SampleCode) => {
    setFilledId(code.id);
  };

  const handleSelectMode = (mode: "island" | "autofill" | "lockscreen") => {
    setSurfaceMode(mode);
    setManualMode(true);
    if (mode === "island") {
      setIslandExpanded(true);
    }
  };

  const handleSelectSample = (index: number) => {
    setActiveIndex(index);
    setCopiedId(null);
    setFilledId(null);
    setIslandExpanded(true);
  };

  const serviceName = isZh ? active.serviceZh : active.serviceEn;
  const activeSynced = isZh ? active.syncedZh : active.syncedEn;
  const isIsland = surfaceMode === "island";
  const isAutoFill = surfaceMode === "autofill";
  const isLockScreen = surfaceMode === "lockscreen";
  const domainHint =
    active.id === "github" ? "github.com" : active.id === "gmail" ? "apple.com" : "cmbchina.com";
  const digits = active.rawCode.split("");

  const surfaceModes: Array<{
    key: "island" | "autofill" | "lockscreen";
    labelZh: string;
    labelEn: string;
  }> = [
    { key: "island", labelZh: "灵动岛", labelEn: "Dynamic Island" },
    { key: "autofill", labelZh: "键盘直填", labelEn: "AutoFill" },
    { key: "lockscreen", labelZh: "锁屏隐私", labelEn: "Lock Screen" },
  ];

  return (
    <div
      className="flex w-full min-w-0 flex-col items-center"
      onPointerEnter={() => setIsHovering(true)}
      onPointerLeave={() => setIsHovering(false)}
    >
      {/* Interactive Surface Switcher */}
      <div
        role="tablist"
        aria-label={isZh ? "切换手机预览界面" : "Switch phone preview surface"}
        className="mb-3 inline-flex items-center gap-0.5 rounded-full border border-[var(--hairline-strong)] bg-[var(--bg-surface)]/90 p-1 shadow-2xs"
      >
        {surfaceModes.map((mode) => {
          const selected = surfaceMode === mode.key;
          return (
            <button
              key={mode.key}
              type="button"
              role="tab"
              aria-selected={selected}
              onClick={() => handleSelectMode(mode.key)}
              className={`pressable rounded-full px-3 py-1 text-[12px] font-medium transition-colors cursor-pointer ${
                selected
                  ? "bg-[var(--action)] text-white font-semibold shadow-2xs"
                  : "text-[var(--ink-secondary)] hover:text-[var(--ink)]"
              }`}
            >
              {isZh ? mode.labelZh : mode.labelEn}
            </button>
          );
        })}
      </div>

      {/* Photorealistic Titanium iPhone Chassis — extra horizontal px-1.5 so side buttons never clip on 320px screens */}
      <div className="relative w-full max-w-[324px] sm:max-w-[352px] px-1.5">
        {/* Physical Side Buttons */}
        <span
          aria-hidden="true"
          className="pointer-events-none absolute left-[3px] top-[98px] h-6 w-[3px] rounded-l-sm bg-gradient-to-b from-[#6e6e76] to-[#3a3a40]"
        />
        <span
          aria-hidden="true"
          className="pointer-events-none absolute left-[3px] top-[138px] h-11 w-[3px] rounded-l-sm bg-gradient-to-b from-[#6e6e76] to-[#3a3a40]"
        />
        <span
          aria-hidden="true"
          className="pointer-events-none absolute left-[3px] top-[192px] h-11 w-[3px] rounded-l-sm bg-gradient-to-b from-[#6e6e76] to-[#3a3a40]"
        />
        <span
          aria-hidden="true"
          className="pointer-events-none absolute right-[3px] top-[158px] h-16 w-[3px] rounded-r-sm bg-gradient-to-b from-[#6e6e76] to-[#3a3a40]"
        />

        {/* Metallic Titanium Rim */}
        <div
          className="rounded-[44px] sm:rounded-[52px] bg-gradient-to-b from-[#6a6a72] via-[#2e2e33] to-[#4e4e56] p-[2.5px]"
          style={{ boxShadow: "var(--shadow-phone)" }}
        >
          {/* Inner Black Glass Bezel */}
          <div className="rounded-[41.5px] sm:rounded-[49.5px] bg-[#09090b] p-[7px] sm:p-[9px]">
            {/* Fixed-height Screen Viewport — generous vertical budget so nothing ever clips */}
            <div className="relative h-[564px] sm:h-[594px] w-full overflow-hidden rounded-[34.5px] sm:rounded-[40.5px] bg-[var(--bg-canvas)] ring-1 ring-white/10">
              {/* Layer 1: Authentic CodeDrop App + Inline Dynamic Island */}
              <div
                aria-hidden={!isIsland}
                className={`absolute inset-0 flex flex-col bg-[var(--bg-canvas)] transition-[opacity,transform] duration-[420ms] ease-[var(--ease-drawer)] ${
                  isIsland ? "opacity-100 scale-100" : "pointer-events-none opacity-0 scale-[0.985]"
                }`}
              >
                {/* Ambient subtle top glow matching HomeAmbientBackground */}
                <div
                  aria-hidden="true"
                  className="pointer-events-none absolute inset-x-0 top-0 h-44 opacity-50 dark:opacity-30"
                  style={{
                    background:
                      "radial-gradient(80% 70% at 50% 0%, rgba(0, 102, 214, 0.14) 0%, transparent 100%)",
                  }}
                />

                {/* Real iOS Status Bar */}
                <div className="relative z-20 flex items-center justify-between px-5 pt-2.5 pb-1">
                  <span className="font-code text-[12px] font-semibold tracking-[-0.01em] text-[var(--ink)]">
                    9:41
                  </span>
                  <StatusIcons />
                </div>

                {/* Inline Dynamic Island */}
                <div className="relative z-20 flex flex-col items-center px-2.5 pt-0.5">
                  <div
                    onClick={() => setIslandExpanded((v) => !v)}
                    role="button"
                    tabIndex={isIsland ? 0 : -1}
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
                    className={`island-spring relative w-full cursor-pointer select-none overflow-hidden bg-[#060608] text-[#f5f5f7] shadow-[0_12px_28px_-8px_rgba(0,0,0,0.65)] ring-1 ring-white/12 ${
                      islandExpanded
                        ? "max-w-[292px] sm:max-w-[308px] rounded-[28px] px-3.5 py-2.5"
                        : "max-w-[188px] rounded-full px-3 py-1.5"
                    }`}
                  >
                    {/* Subtle optical camera lens dot */}
                    <span
                      aria-hidden="true"
                      className="pointer-events-none absolute left-1/2 top-2 h-2 w-2 -translate-x-1/2 rounded-full bg-[#131828] ring-1 ring-white/10 opacity-70"
                    />

                    {islandExpanded ? (
                      <div>
                        <div className="flex items-center justify-between">
                          <div className="flex items-center gap-1.5 min-w-0">
                            <BrandMark size={19} variant="droplet" className="shrink-0" />
                            <span className="text-[11px] font-medium text-white/80 truncate max-w-[130px]">
                              {serviceName}
                            </span>
                          </div>
                          {!isCopied && (
                            <span className="shrink-0 rounded-full bg-white/10 px-2 py-0.5 text-[10px] font-semibold text-[#64b5ff]">
                              {isZh ? "验证码" : "Code"}
                            </span>
                          )}
                        </div>

                        <div
                          key={`${active.id}-${String(isCopied)}`}
                          className="state-swap mt-2 flex items-center justify-between gap-2.5"
                        >
                          {isCopied ? (
                            <div className="flex items-center gap-2 py-0.5 text-[#42d97b]">
                              <svg width="18" height="18" viewBox="0 0 24 24" fill="currentColor">
                                <path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm-1.2 14.2-3.5-3.5 1.4-1.4 2.1 2.1 5.3-5.3 1.4 1.4-6.7 6.7z" />
                              </svg>
                              <div className="text-left">
                                <div className="text-[12.5px] font-semibold leading-tight">
                                  {isZh ? "已复制验证码" : "Code Copied"}
                                </div>
                                <div className="text-[10.5px] text-white/60">
                                  {isZh ? "45 秒后剪贴板自动过期" : "Auto-clears in 45s"}
                                </div>
                              </div>
                            </div>
                          ) : (
                            <>
                              <div className="min-w-0">
                                <div className="font-code text-[19px] sm:text-[21px] font-bold leading-tight tracking-[0.04em] text-white">
                                  {active.groupedCode}
                                </div>
                                <div className="mt-0.5 text-[10.5px] text-white/55">
                                  {activeSynced}
                                </div>
                              </div>

                              <button
                                type="button"
                                tabIndex={isIsland ? 0 : -1}
                                onClick={(e) => {
                                  e.stopPropagation();
                                  handleCopy(active);
                                }}
                                className="pressable shrink-0 inline-flex items-center justify-center gap-1 rounded-full bg-[#0066d6] hover:bg-[#0b74e8] px-3 py-1.5 text-[12px] font-semibold text-white cursor-pointer"
                                aria-label={isZh ? "复制验证码" : "Copy verification code"}
                              >
                                <svg
                                  width="12"
                                  height="12"
                                  viewBox="0 0 24 24"
                                  fill="none"
                                  stroke="currentColor"
                                  strokeWidth="2.3"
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
                        <BrandMark size={16} variant="droplet" />
                        {isCopied ? (
                          <span className="flex items-center gap-1 text-[11px] font-semibold text-[#42d97b]">
                            <svg width="12" height="12" viewBox="0 0 24 24" fill="currentColor">
                              <path d="M9 16.2 4.8 12l-1.4 1.4L9 19 21 7l-1.4-1.4z" />
                            </svg>
                            {isZh ? "已复制" : "Copied"}
                          </span>
                        ) : (
                          <span className="font-code text-[12px] font-semibold tracking-[0.04em] text-[#64b5ff]">
                            {active.rawCode}
                          </span>
                        )}
                      </div>
                    )}
                  </div>
                </div>

                {/* App Navigation Title Bar (mirrors HomeView.swift) */}
                <div className="relative z-10 mt-3 flex items-center justify-between px-4">
                  <span className="text-[22px] font-bold tracking-[-0.025em] text-[var(--ink)]">
                    {isZh ? "验证码" : "Codes"}
                  </span>
                  <span className="inline-flex h-7 w-7 items-center justify-center rounded-full border border-[var(--hairline-strong)] bg-[var(--bg-surface)]/80 text-[var(--ink)] shadow-2xs">
                    <svg
                      width="13"
                      height="13"
                      viewBox="0 0 24 24"
                      fill="none"
                      stroke="currentColor"
                      strokeWidth="2.4"
                      strokeLinecap="round"
                    >
                      <path d="M12 5v14M5 12h14" />
                    </svg>
                  </span>
                </div>

                {/* Main Content Stack */}
                <div className="relative z-10 mt-2.5 flex flex-1 flex-col px-3.5 min-h-0">
                  {/* Focused Liquid Glass Code Card (mirrors CodeFocus.swift) */}
                  <div className="surface-card rounded-[24px] p-4">
                    <div className="flex items-center justify-between gap-2">
                      <div className="flex items-center gap-2.5 min-w-0">
                        <ServiceBadge item={active} />
                        <div className="min-w-0">
                          <div className="text-[13.5px] font-semibold text-[var(--ink)] truncate">
                            {serviceName}
                          </div>
                          <div className="text-[11px] text-[var(--ink-secondary)]">
                            {activeSynced}
                          </div>
                        </div>
                      </div>
                      <span className="shrink-0 rounded-full bg-[var(--ink)]/[0.06] px-2 py-0.5 font-code text-[10.5px] font-semibold text-[var(--ink-secondary)]">
                        {activeIndex + 1} / {SAMPLE_CODES.length}
                      </span>
                    </div>

                    <div
                      key={active.id}
                      className="state-swap mt-3 font-code text-[30px] sm:text-[34px] font-bold leading-none tracking-[0.04em] text-[var(--ink)]"
                    >
                      {active.groupedCode}
                    </div>

                    <button
                      type="button"
                      tabIndex={isIsland ? 0 : -1}
                      onClick={() => handleCopy(active)}
                      className={`pressable mt-3.5 flex h-[40px] w-full items-center justify-center gap-1.5 rounded-full text-[13px] font-semibold text-white cursor-pointer ${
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
                        <>
                          <svg
                            width="13"
                            height="13"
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
                          <span>{isZh ? "复制验证码" : "Copy Code"}</span>
                        </>
                      )}
                    </button>
                  </div>

                  {/* Recent Synced Codes List */}
                  <div className="mt-3 space-y-2">
                    {SAMPLE_CODES.map((item, idx) => {
                      if (idx === activeIndex) return null;
                      return (
                        <button
                          key={item.id}
                          type="button"
                          tabIndex={isIsland ? 0 : -1}
                          onClick={() => handleSelectSample(idx)}
                          className="pressable surface-card flex w-full items-center justify-between gap-2.5 rounded-[18px] px-3 py-2.5 text-left hover:border-[var(--action)]/50 cursor-pointer"
                        >
                          <div className="flex items-center gap-2.5 min-w-0">
                            <ServiceBadge item={item} size="sm" />
                            <div className="min-w-0">
                              <div className="text-[12.5px] font-semibold text-[var(--ink)] truncate">
                                {isZh ? item.serviceZh : item.serviceEn}
                              </div>
                              <div className="text-[10.5px] text-[var(--ink-secondary)]">
                                {isZh ? item.syncedZh : item.syncedEn}
                              </div>
                            </div>
                          </div>
                          <span className="shrink-0 font-code text-[14px] font-semibold text-[var(--ink)]">
                            {item.groupedCode}
                          </span>
                        </button>
                      );
                    })}
                  </div>

                  {/* Floating Liquid Glass Tab Bar + Home Indicator */}
                  <div className="mt-auto pt-3 pb-2 flex flex-col items-center">
                    <div className="flex w-full max-w-[216px] items-center justify-around rounded-full border border-[var(--hairline-strong)] bg-[var(--bg-surface)]/90 px-3 py-1.5 text-[11px] font-medium shadow-xs">
                      <span className="inline-flex items-center gap-1 rounded-full bg-[var(--soft)] px-3 py-1 text-[var(--action)] font-semibold">
                        {isZh ? "验证码" : "Codes"}
                      </span>
                      <span className="px-3 py-1 text-[var(--ink-secondary)]">
                        {isZh ? "设置" : "Settings"}
                      </span>
                    </div>
                    <span
                      aria-hidden="true"
                      className="mt-2.5 h-[4px] w-28 rounded-full bg-[var(--ink)]/25"
                    />
                  </div>
                </div>
              </div>

              {/* Layer 2: Zero-Clipboard System AutoFill (Safari + iOS Keyboard Bar) */}
              <div
                aria-hidden={!isAutoFill}
                className={`absolute inset-0 flex flex-col bg-[var(--bg-canvas)] transition-[opacity,transform] duration-[420ms] ease-[var(--ease-drawer)] ${
                  isAutoFill
                    ? "opacity-100 scale-100"
                    : "pointer-events-none opacity-0 scale-[0.985]"
                }`}
              >
                {/* Status Bar + Compact Island */}
                <div className="relative z-20 flex items-center justify-between px-5 pt-2.5 pb-1">
                  <span className="font-code text-[12px] font-semibold tracking-[-0.01em] text-[var(--ink)]">
                    9:41
                  </span>
                  <div className="h-[22px] w-[96px] rounded-full bg-[#050608] ring-1 ring-white/12 flex items-center justify-end pr-2.5">
                    <span className="h-2 w-2 rounded-full bg-[#152038] ring-1 ring-white/15" />
                  </div>
                  <StatusIcons />
                </div>

                {/* Mini Safari Address Pill */}
                <div className="px-4 pt-2">
                  <div className="flex items-center justify-center gap-1.5 rounded-full border border-[var(--hairline)] bg-[var(--bg-surface)] px-3 py-1.5 text-[11px] font-medium text-[var(--ink-secondary)]">
                    <svg
                      width="11"
                      height="11"
                      viewBox="0 0 24 24"
                      fill="none"
                      stroke="currentColor"
                      strokeWidth="2.3"
                      strokeLinecap="round"
                      strokeLinejoin="round"
                      aria-hidden="true"
                    >
                      <rect width="18" height="11" x="3" y="11" rx="2" />
                      <path d="M7 11V7a5 5 0 0 1 10 0v4" />
                    </svg>
                    <span>{domainHint}</span>
                  </div>
                </div>

                {/* OTP Verification Form */}
                <div className="flex flex-1 flex-col items-center justify-center px-4 text-center">
                  <ServiceBadge item={active} />
                  <div className="mt-2.5 text-[15px] font-bold tracking-[-0.02em] text-[var(--ink)]">
                    {isZh ? `验证 ${serviceName}` : `Verify ${serviceName}`}
                  </div>
                  <div className="mt-1 text-[11.5px] text-[var(--ink-secondary)]">
                    {isFilled
                      ? isZh
                        ? "已直接填入 · 全程未写入剪贴板"
                        : "Filled directly · Clipboard untouched"
                      : isZh
                        ? "轻点下方键盘栏建议，直接无剪贴板填入"
                        : "Tap the keyboard bar below to fill directly"}
                  </div>

                  {/* OTP Digit Slots */}
                  <div
                    className={`mt-4 grid w-full max-w-[276px] gap-1.5 ${
                      digits.length > 6 ? "grid-cols-8" : "grid-cols-6"
                    }`}
                  >
                    {digits.map((digit, i) => (
                      <div
                        key={`${active.id}-slot-${i}`}
                        className={`flex h-11 items-center justify-center rounded-xl border font-code text-[18px] font-bold transition-all duration-200 ${
                          isFilled
                            ? "border-[var(--success)]/60 bg-[var(--bg-surface)] text-[var(--ink)]"
                            : i === 0
                              ? "border-[var(--action)] bg-[var(--bg-surface)] text-[var(--ink)]"
                              : "border-[var(--hairline-strong)] bg-[var(--bg-surface)] text-[var(--ink)]"
                        }`}
                      >
                        {isFilled ? (
                          <span>{digit}</span>
                        ) : i === 0 ? (
                          <span className="h-4 w-[2px] rounded-full bg-[var(--action)] animate-pulse" />
                        ) : null}
                      </div>
                    ))}
                  </div>

                  {isFilled && (
                    <div className="state-swap mt-3 inline-flex items-center gap-1.5 rounded-full bg-[var(--success)]/12 px-3 py-1 text-[11px] font-semibold text-[var(--success-text)]">
                      <svg width="13" height="13" viewBox="0 0 24 24" fill="currentColor">
                        <path d="M12 2C6.48 2 2 6.48 2 12s4.48 10 10 10 10-4.48 10-10S17.52 2 12 2zm-1.2 14.2-3.5-3.5 1.4-1.4 2.1 2.1 5.3-5.3 1.4 1.4-6.7 6.7z" />
                      </svg>
                      <span>{isZh ? "系统自动填充完成" : "Filled via System AutoFill"}</span>
                    </div>
                  )}
                </div>

                {/* iOS Keyboard QuickType Bar + Numeric Pad */}
                <div className="mt-auto border-t border-[var(--hairline)] bg-[var(--bg-surface)]/95 px-2.5 pt-2 pb-2.5">
                  <button
                    type="button"
                    tabIndex={isAutoFill ? 0 : -1}
                    onClick={() => handleAutoFill(active)}
                    className={`pressable mx-auto flex w-full max-w-[274px] items-center justify-between gap-2 rounded-2xl border px-3 py-2 text-left cursor-pointer transition-colors ${
                      isFilled
                        ? "border-[var(--success)]/45 bg-[var(--success)]/10"
                        : "border-[var(--action)]/40 bg-[var(--soft)]/80 hover:border-[var(--action)]"
                    }`}
                  >
                    <div className="flex items-center gap-2 min-w-0">
                      <BrandMark size={18} variant="droplet" className="shrink-0" />
                      <div className="min-w-0">
                        <div className="text-[10px] font-medium text-[var(--ink-secondary)] truncate">
                          {isZh
                            ? `来自 CodeDrop · ${serviceName}`
                            : `From CodeDrop · ${serviceName}`}
                        </div>
                        <div className="font-code text-[14px] font-bold tracking-[0.04em] text-[var(--ink)]">
                          {active.groupedCode}
                        </div>
                      </div>
                    </div>
                    <span
                      className={`shrink-0 rounded-full px-2.5 py-1 text-[11px] font-semibold ${
                        isFilled
                          ? "bg-[var(--success)] text-white"
                          : "bg-[var(--action)] text-white"
                      }`}
                    >
                      {isFilled ? (isZh ? "已填入" : "Filled") : isZh ? "填入" : "Fill"}
                    </span>
                  </button>

                  {/* Minimalist iOS Numeric Keyboard Grid */}
                  <div className="mt-2 grid grid-cols-3 gap-1.5 px-1" aria-hidden="true">
                    {["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "⌫"].map((key, idx) =>
                      key ? (
                        <div
                          key={`${key}-${idx}`}
                          className="flex h-8 items-center justify-center rounded-lg bg-[var(--bg-canvas)] font-code text-[13px] font-semibold text-[var(--ink)] shadow-2xs"
                        >
                          {key}
                        </div>
                      ) : (
                        <div key={`empty-${idx}`} className="h-8" />
                      ),
                    )}
                  </div>

                  <div className="mt-2.5 flex justify-center">
                    <span
                      className="h-[4px] w-28 rounded-full bg-[var(--ink)]/25"
                      aria-hidden="true"
                    />
                  </div>
                </div>
              </div>

              {/* Layer 3: Photorealistic Lock Screen Privacy Surface (exact same height — zero shift) */}
              <div
                aria-hidden={!isLockScreen}
                className={`absolute inset-0 flex flex-col justify-between overflow-hidden bg-[#0a1024] text-white transition-[opacity,transform] duration-[420ms] ease-[var(--ease-drawer)] ${
                  isLockScreen
                    ? "opacity-100 scale-100"
                    : "pointer-events-none opacity-0 scale-[1.015]"
                }`}
              >
                {/* Luminous iOS 26 Depth Wallpaper */}
                <div
                  aria-hidden="true"
                  className="pointer-events-none absolute inset-0"
                  style={{
                    background:
                      "radial-gradient(90% 60% at 22% 18%, rgba(56, 230, 221, 0.34) 0%, transparent 58%), radial-gradient(85% 65% at 85% 75%, rgba(38, 145, 255, 0.42) 0%, transparent 62%), linear-gradient(180deg, #0b132b 0%, #102046 52%, #070b18 100%)",
                  }}
                />

                {/* Top Status Bar + Compact Island + Lock Clock */}
                <div className="relative z-10">
                  <div className="flex items-center justify-between px-5 pt-2.5">
                    <span className="text-[11px] font-medium text-white/80">5G</span>
                    <div className="h-[22px] w-[96px] rounded-full bg-[#050608] ring-1 ring-white/12 flex items-center justify-end pr-2.5">
                      <span className="h-2 w-2 rounded-full bg-[#152038] ring-1 ring-white/15" />
                    </div>
                    <StatusIcons light />
                  </div>

                  <div className="mt-7 flex flex-col items-center text-center">
                    <svg
                      width="13"
                      height="13"
                      viewBox="0 0 24 24"
                      fill="none"
                      stroke="currentColor"
                      strokeWidth="2.3"
                      strokeLinecap="round"
                      strokeLinejoin="round"
                      className="text-white/80"
                      aria-hidden="true"
                    >
                      <rect width="18" height="11" x="3" y="11" rx="2" />
                      <path d="M7 11V7a5 5 0 0 1 10 0v4" />
                    </svg>
                    <div className="mt-2 text-[13px] font-medium text-white/80">
                      {isZh ? "12 月 16 日 星期三" : "Wednesday, December 16"}
                    </div>
                    <div className="mt-1 font-code text-[62px] font-semibold leading-none tracking-[-0.03em] text-white drop-shadow-xs">
                      09:41
                    </div>
                  </div>
                </div>

                {/* Bottom Lock Screen Live Activity Banner + Quick Actions + Home Indicator */}
                <div className="relative z-10 px-3.5 pb-2">
                  <div className="rounded-[24px] bg-white/14 p-3.5 backdrop-blur-xl ring-1 ring-white/20 shadow-[0_16px_32px_-12px_rgba(0,0,0,0.45)]">
                    <div className="flex items-center justify-between gap-2.5">
                      <div className="flex items-center gap-2.5 min-w-0">
                        <ServiceBadge item={active} size="sm" />
                        <div className="min-w-0">
                          <div className="text-[13px] font-semibold text-white truncate">
                            {serviceName}
                          </div>
                          <div className="text-[10.5px] text-white/70">
                            {isZh
                              ? "锁屏已隐藏数字 · 解锁后复制"
                              : "Digits hidden · Unlock to copy"}
                          </div>
                        </div>
                      </div>
                      <span className="shrink-0 rounded-full bg-white/14 px-2 py-0.5 text-[10.5px] font-medium text-[#7ad0ff]">
                        {activeSynced}
                      </span>
                    </div>

                    <div className="mt-3 flex items-center justify-between rounded-2xl bg-black/30 px-3.5 py-2.5 ring-1 ring-white/10">
                      <div className="flex items-center gap-2">
                        <svg
                          width="13"
                          height="13"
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
                        <span className="font-code text-[15px] tracking-[0.22em] text-white/80">
                          ••••••
                        </span>
                      </div>
                      <button
                        type="button"
                        tabIndex={isLockScreen ? 0 : -1}
                        onClick={() => handleCopy(active)}
                        className="pressable rounded-full bg-[#0066d6] px-3 py-1 text-[11.5px] font-semibold text-white cursor-pointer"
                      >
                        {isCopied ? (isZh ? "已复制" : "Copied") : isZh ? "解锁复制" : "Copy"}
                      </button>
                    </div>
                  </div>

                  <p className="mt-2.5 mb-4 text-center text-[10.5px] text-white/60">
                    {isZh
                      ? "锁屏卡片与备用通知绝不包含明文验证码或原文"
                      : "Lock Screen & fallback alerts never expose digits or message text"}
                  </p>

                  {/* Lock Screen Flashlight & Camera Buttons */}
                  <div className="flex items-center justify-between px-4 pb-3" aria-hidden="true">
                    <span className="inline-flex h-10 w-10 items-center justify-center rounded-full bg-white/14 backdrop-blur-md ring-1 ring-white/15">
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
                        <path d="M18 6c0 2-2 2-2 4v10a2 2 0 0 1-2 2h-4a2 2 0 0 1-2-2V10c0-2-2-2-2-4V2h12zM6 6h12M12 12v2" />
                      </svg>
                    </span>
                    <span className="inline-flex h-10 w-10 items-center justify-center rounded-full bg-white/14 backdrop-blur-md ring-1 ring-white/15">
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
                        <path d="M14.5 4h-5L7 7H4a2 2 0 0 0-2 2v9a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2V9a2 2 0 0 0-2-2h-3l-2.5-3z" />
                        <circle cx="12" cy="13" r="3" />
                      </svg>
                    </span>
                  </div>

                  {/* Home Indicator */}
                  <div className="flex justify-center">
                    <span className="h-[4px] w-28 rounded-full bg-white/75" aria-hidden="true" />
                  </div>
                </div>
              </div>
            </div>
          </div>
        </div>
      </div>

      {/* Incoming Notification / SMS Sample Switcher */}
      <div className="mt-4 w-full max-w-[352px] rounded-2xl border border-[var(--hairline)] bg-[var(--bg-surface)]/80 px-3.5 py-2.5">
        <div className="flex flex-wrap items-center justify-between gap-x-2 gap-y-0.5 text-[11px] font-medium text-[var(--ink-secondary)]">
          <span>
            {isZh
              ? "模拟收到短信 / 邮件 / 通知（点击切换）："
              : "Simulate SMS, email & app alerts:"}
          </span>
          <span className="text-[var(--action)]">
            {manualMode
              ? isZh
                ? "点击上方切换三种界面"
                : "Tap tabs above to switch"
              : isZh
                ? "自动轮播三种收码界面"
                : "Auto-cycles 3 surfaces"}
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
