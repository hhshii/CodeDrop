import { useEffect, useState, type ReactNode } from "react";
import { SITE_CONFIG, useApp, type Lang } from "../lib/appContext.tsx";
import { BrandMark } from "./BrandMark.tsx";

export type ActivePage = "home" | "privacy" | "support" | "terms";

const PAGE_TITLES: Record<ActivePage, Record<Lang, string>> = {
  home: {
    zh: "CodeDrop — 灵动岛验证码一键复制与无剪贴板自动填充",
    en: "CodeDrop — One-tap verification codes in Dynamic Island",
  },
  support: { zh: "帮助与支持 — CodeDrop", en: "Help & Support — CodeDrop" },
  privacy: { zh: "隐私政策 — CodeDrop", en: "Privacy Policy — CodeDrop" },
  terms: { zh: "使用条款 — CodeDrop", en: "Terms of Use — CodeDrop" },
};

interface SiteLayoutProps {
  active: ActivePage;
  children: ReactNode;
}

export function SiteLayout({ active, children }: SiteLayoutProps) {
  const { lang, toggleLang, theme, toggleTheme } = useApp();
  const isZh = lang === "zh";
  const [mobileMenuOpen, setMobileMenuOpen] = useState(false);

  const navItems: Array<{ key: ActivePage; href: string; label: string }> = [
    { key: "home", href: "/", label: isZh ? "概览" : "Overview" },
    { key: "support", href: "/support/", label: isZh ? "帮助支持" : "Support" },
    { key: "privacy", href: "/privacy/", label: isZh ? "隐私政策" : "Privacy" },
  ];

  const mobileNavItems: Array<{ key: ActivePage; href: string; label: string }> = [
    ...navItems,
    { key: "terms", href: "/terms/", label: isZh ? "使用条款" : "Terms of Use" },
  ];

  useEffect(() => {
    document.title = PAGE_TITLES[active][lang];
  }, [active, lang]);

  useEffect(() => {
    if (!mobileMenuOpen) return;
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === "Escape") setMobileMenuOpen(false);
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [mobileMenuOpen]);

  return (
    <div className="min-h-dvh flex flex-col overflow-x-clip">
      <header className="sticky top-0 z-40 glass-bar">
        <div className="mx-auto flex h-14 sm:h-16 max-w-6xl items-center justify-between gap-3 px-4 sm:px-8">
          <a
            href="/"
            className="flex shrink-0 items-center gap-2.5 text-[var(--ink)] no-underline group"
            aria-label="CodeDrop Home"
          >
            <BrandMark
              size={30}
              className="sm:h-8 sm:w-8 rounded-[8px] shadow-sm transition-transform duration-200 group-hover:scale-[1.03]"
            />
            <span className="text-[16px] sm:text-[17px] font-semibold tracking-[-0.02em]">
              {SITE_CONFIG.appName}
            </span>
          </a>

          {/* Desktop Navigation */}
          <nav className="hidden sm:flex items-center gap-1 md:gap-2" aria-label="Primary">
            {navItems.map((item) => {
              const isCurrent = active === item.key;
              return (
                <a
                  key={item.key}
                  href={item.href}
                  aria-current={isCurrent ? "page" : undefined}
                  className={`rounded-full px-3.5 py-2 text-[14px] font-medium whitespace-nowrap transition-colors ${
                    isCurrent
                      ? "bg-[var(--soft)] text-[var(--action)]"
                      : "text-[var(--ink-secondary)] hover:text-[var(--ink)]"
                  }`}
                >
                  {item.label}
                </a>
              );
            })}
          </nav>

          {/* Controls + Mobile Menu Button */}
          <div className="flex shrink-0 items-center gap-1.5">
            <button
              type="button"
              onClick={toggleLang}
              className="pressable inline-flex h-10 sm:h-9 items-center rounded-full border border-[var(--hairline-strong)] bg-[var(--bg-surface)] px-3 text-[13px] font-medium text-[var(--ink)] hover:border-[var(--action)] cursor-pointer"
              aria-label={isZh ? "Switch to English" : "切换到简体中文"}
            >
              {isZh ? "EN" : "中文"}
            </button>

            <button
              type="button"
              onClick={toggleTheme}
              className="pressable inline-flex h-10 w-10 sm:h-9 sm:w-9 items-center justify-center rounded-full border border-[var(--hairline-strong)] bg-[var(--bg-surface)] text-[var(--ink)] hover:border-[var(--action)] cursor-pointer"
              aria-label={
                theme === "dark"
                  ? isZh
                    ? "切换到浅色模式"
                    : "Switch to light mode"
                  : isZh
                    ? "切换到深色模式"
                    : "Switch to dark mode"
              }
            >
              {theme === "dark" ? (
                <svg
                  width="15"
                  height="15"
                  viewBox="0 0 24 24"
                  fill="none"
                  stroke="currentColor"
                  strokeWidth="2"
                  strokeLinecap="round"
                  strokeLinejoin="round"
                >
                  <circle cx="12" cy="12" r="4" />
                  <path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M6.34 17.66l-1.41 1.41M19.07 4.93l-1.41 1.41" />
                </svg>
              ) : (
                <svg
                  width="15"
                  height="15"
                  viewBox="0 0 24 24"
                  fill="none"
                  stroke="currentColor"
                  strokeWidth="2"
                  strokeLinecap="round"
                  strokeLinejoin="round"
                >
                  <path d="M12 3a6 6 0 0 0 9 9 9 9 0 1 1-9-9Z" />
                </svg>
              )}
            </button>

            <button
              type="button"
              onClick={() => setMobileMenuOpen((v) => !v)}
              aria-expanded={mobileMenuOpen}
              aria-controls="mobile-nav"
              aria-label={
                mobileMenuOpen
                  ? isZh
                    ? "关闭导航菜单"
                    : "Close navigation menu"
                  : isZh
                    ? "打开导航菜单"
                    : "Open navigation menu"
              }
              className="pressable sm:hidden inline-flex h-10 w-10 sm:h-9 sm:w-9 items-center justify-center rounded-full border border-[var(--hairline-strong)] bg-[var(--bg-surface)] text-[var(--ink)] hover:border-[var(--action)] cursor-pointer"
            >
              {mobileMenuOpen ? (
                <svg
                  width="16"
                  height="16"
                  viewBox="0 0 24 24"
                  fill="none"
                  stroke="currentColor"
                  strokeWidth="2.2"
                  strokeLinecap="round"
                >
                  <path d="M18 6 6 18M6 6l12 12" />
                </svg>
              ) : (
                <svg
                  width="16"
                  height="16"
                  viewBox="0 0 24 24"
                  fill="none"
                  stroke="currentColor"
                  strokeWidth="2.2"
                  strokeLinecap="round"
                >
                  <path d="M4 7h16M4 12h16M4 17h16" />
                </svg>
              )}
            </button>
          </div>
        </div>

        {/* Mobile Dropdown Navigation */}
        {mobileMenuOpen && (
          <nav
            id="mobile-nav"
            aria-label="Mobile"
            className="mobile-drawer sm:hidden border-t border-[var(--hairline)] bg-[var(--bg-surface)]/95 px-4 py-3"
          >
            <div className="flex flex-col gap-1">
              {mobileNavItems.map((item) => {
                const isCurrent = active === item.key;
                return (
                  <a
                    key={item.key}
                    href={item.href}
                    onClick={() => setMobileMenuOpen(false)}
                    aria-current={isCurrent ? "page" : undefined}
                    className={`flex min-h-[44px] items-center justify-between rounded-xl px-3.5 text-[15px] font-medium no-underline transition-colors ${
                      isCurrent
                        ? "bg-[var(--soft)] text-[var(--action)] font-semibold"
                        : "text-[var(--ink)] hover:bg-[var(--bg-canvas)]"
                    }`}
                  >
                    <span>{item.label}</span>
                    {isCurrent && (
                      <span
                        className="h-1.5 w-1.5 rounded-full bg-[var(--action)]"
                        aria-hidden="true"
                      />
                    )}
                  </a>
                );
              })}
            </div>
          </nav>
        )}
      </header>

      <main className="flex-1 min-w-0">{children}</main>

      <footer className="safe-footer mt-16 sm:mt-20 border-t border-[var(--hairline)] bg-[var(--bg-surface)]/70">
        <div className="mx-auto max-w-6xl px-4 pt-8 sm:px-8 sm:pt-10">
          <div className="flex flex-col gap-6 sm:flex-row sm:items-center sm:justify-between">
            <div className="flex items-center gap-3 min-w-0">
              <BrandMark size={28} className="shrink-0 rounded-[7px]" />
              <div className="min-w-0">
                <div className="text-[15px] font-semibold text-[var(--ink)]">
                  {SITE_CONFIG.appName}
                </div>
                <div className="text-[12px] text-[var(--ink-secondary)]">
                  {isZh
                    ? `专为 iPhone（${SITE_CONFIG.minIOS}+）打造 · 100% 本机处理`
                    : `Built for iPhone (${SITE_CONFIG.minIOS}+) · 100% On-Device`}
                </div>
              </div>
            </div>

            <div className="flex flex-wrap items-center gap-x-5 text-[13px] text-[var(--ink-secondary)] [&>a]:py-2">
              <a href="/" className="hover:text-[var(--ink)] transition-colors">
                {isZh ? "首页" : "Home"}
              </a>
              <a href="/support/" className="hover:text-[var(--ink)] transition-colors">
                {isZh ? "帮助与支持" : "Support"}
              </a>
              <a href="/privacy/" className="hover:text-[var(--ink)] transition-colors">
                {isZh ? "隐私政策" : "Privacy Policy"}
              </a>
              <a href="/terms/" className="hover:text-[var(--ink)] transition-colors">
                {isZh ? "使用条款" : "Terms of Use"}
              </a>
              <a
                href={SITE_CONFIG.githubUrl}
                target="_blank"
                rel="noreferrer"
                className="hover:text-[var(--ink)] transition-colors"
              >
                GitHub
              </a>
            </div>
          </div>

          <div className="mt-7 flex flex-col gap-2 border-t border-[var(--hairline)] pt-5 text-[12px] text-[var(--ink-secondary)] sm:mt-8 sm:flex-row sm:items-center sm:justify-between sm:pt-6">
            <p className="m-0">
              © {new Date().getFullYear()} {SITE_CONFIG.developerName}.{" "}
              {isZh ? "保留所有权利。" : "All rights reserved."}
            </p>
            <p className="m-0">
              {isZh
                ? "Apple、iPhone、灵动岛、快捷指令和 Apple Intelligence 是 Apple Inc. 的商标。"
                : "Apple, iPhone, Dynamic Island, Shortcuts, and Apple Intelligence are trademarks of Apple Inc."}
            </p>
          </div>
        </div>
      </footer>
    </div>
  );
}
