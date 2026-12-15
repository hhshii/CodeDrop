import type { ReactNode } from "react";
import { SITE_CONFIG, useApp } from "../lib/appContext.tsx";
import { BrandMark } from "./BrandMark.tsx";

export type ActivePage = "home" | "privacy" | "support" | "terms";

interface SiteLayoutProps {
  active: ActivePage;
  children: ReactNode;
}

export function SiteLayout({ active, children }: SiteLayoutProps) {
  const { lang, toggleLang, theme, toggleTheme } = useApp();
  const isZh = lang === "zh";

  const navItems: Array<{ key: ActivePage; href: string; label: string }> = [
    { key: "home", href: "/", label: isZh ? "概览" : "Overview" },
    { key: "support", href: "/support/", label: isZh ? "帮助支持" : "Support" },
    { key: "privacy", href: "/privacy/", label: isZh ? "隐私政策" : "Privacy" },
  ];

  return (
    <div className="min-h-dvh flex flex-col">
      <header className="sticky top-0 z-40 glass-bar">
        <div className="mx-auto flex h-16 max-w-6xl items-center justify-between px-5 sm:px-8">
          <a
            href="/"
            className="flex items-center gap-2.5 text-[var(--ink)] no-underline group"
            aria-label="CodeDrop Home"
          >
            <BrandMark
              size={32}
              className="rounded-[8px] shadow-sm transition-transform duration-200 group-hover:scale-[1.03]"
            />
            <span className="text-[17px] font-semibold tracking-[-0.02em]">
              {SITE_CONFIG.appName}
            </span>
          </a>

          <nav className="flex items-center gap-1 sm:gap-2" aria-label="Primary">
            {navItems.map((item) => {
              const isCurrent = active === item.key;
              return (
                <a
                  key={item.key}
                  href={item.href}
                  aria-current={isCurrent ? "page" : undefined}
                  className={`rounded-full px-3 py-1.5 text-[14px] font-medium transition-colors ${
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

          <div className="flex items-center gap-1.5">
            <button
              type="button"
              onClick={toggleLang}
              className="pressable inline-flex h-8 items-center rounded-full border border-[var(--hairline-strong)] bg-[var(--bg-surface)] px-2.5 text-[12px] font-medium text-[var(--ink)] hover:border-[var(--action)] cursor-pointer"
              aria-label={isZh ? "Switch to English" : "切换到简体中文"}
            >
              {isZh ? "EN" : "中文"}
            </button>

            <button
              type="button"
              onClick={toggleTheme}
              className="pressable inline-flex h-8 w-8 items-center justify-center rounded-full border border-[var(--hairline-strong)] bg-[var(--bg-surface)] text-[var(--ink)] hover:border-[var(--action)] cursor-pointer"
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
          </div>
        </div>
      </header>

      <main className="flex-1">{children}</main>

      <footer className="mt-20 border-t border-[var(--hairline)] bg-[var(--bg-surface)]/70">
        <div className="mx-auto max-w-6xl px-5 py-10 sm:px-8">
          <div className="flex flex-col gap-6 sm:flex-row sm:items-center sm:justify-between">
            <div className="flex items-center gap-3">
              <BrandMark size={28} className="rounded-[7px]" />
              <div>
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

            <div className="flex flex-wrap items-center gap-x-6 gap-y-2 text-[13px] text-[var(--ink-secondary)]">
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

          <div className="mt-8 flex flex-col gap-2 border-t border-[var(--hairline)] pt-6 text-[12px] text-[var(--ink-secondary)] sm:flex-row sm:items-center sm:justify-between">
            <p className="m-0">
              © {new Date().getFullYear()} {SITE_CONFIG.developerName}.{" "}
              {isZh ? "保留所有权利。" : "All rights reserved."}
            </p>
            <p className="m-0">
              {isZh
                ? "Apple、iPhone、灵动岛和快捷指令是 Apple Inc. 的商标。"
                : "Apple, iPhone, Dynamic Island, and Shortcuts are trademarks of Apple Inc."}
            </p>
          </div>
        </div>
      </footer>
    </div>
  );
}
