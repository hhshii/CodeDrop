import { useId } from "react";

interface BrandMarkProps {
  size?: number;
  variant?: "icon" | "droplet";
  className?: string;
}

const BACK_CARD_PATH =
  "M 288.44 211.00 L 687.56 211.00 C 769.64 211.00 815.00 256.36 815.00 338.44 L 815.00 529.56 C 815.00 611.64 769.64 657.00 687.56 657.00 L 288.44 657.00 C 206.36 657.00 161.00 611.64 161.00 529.56 L 161.00 338.44 C 161.00 256.36 206.36 211.00 288.44 211.00 Z";

const FRONT_CARD_PATH =
  "M 304.52 322.00 L 727.48 322.00 C 814.12 322.00 862.00 369.88 862.00 456.52 L 862.00 659.48 C 862.00 746.12 814.12 794.00 727.48 794.00 L 304.52 794.00 C 217.88 794.00 170.00 746.12 170.00 659.48 L 170.00 456.52 C 170.00 369.88 217.88 322.00 304.52 322.00 Z";

const CODE_DOTS = [276, 362, 448, 584, 670, 756] as const;

/**
 * Exact CodeDrop brand mark synced from CodeDrop/AppIcon.icon
 * (BackCard.svg + FrontCard.svg + CodeDots.svg).
 */
export function BrandMark({ size = 36, variant = "icon", className = "" }: BrandMarkProps) {
  const uid = useId();
  const bgLightId = `cd-bg-l-${uid}`;
  const bgDarkId = `cd-bg-d-${uid}`;
  const backId = `cd-back-${uid}`;
  const frontId = `cd-front-${uid}`;
  const dotsId = `cd-dots-${uid}`;
  const shadowId = `cd-sh-${uid}`;

  if (variant === "droplet") {
    return (
      <svg
        width={size}
        height={size}
        viewBox="110 140 804 704"
        fill="none"
        xmlns="http://www.w3.org/2000/svg"
        className={className}
        aria-hidden="true"
      >
        <defs>
          <linearGradient id={backId} x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stopColor="#38E6DD" />
            <stop offset="100%" stopColor="#20B0FD" />
          </linearGradient>
          <linearGradient id={frontId} x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stopColor="#2691FF" />
            <stop offset="100%" stopColor="#005EE9" />
          </linearGradient>
          <linearGradient id={dotsId} x1="0" y1="0" x2="0" y2="1">
            <stop offset="0%" stopColor="#FFFFFF" />
            <stop offset="100%" stopColor="#ECF4FF" />
          </linearGradient>
        </defs>
        <g transform="rotate(-10 488 434)">
          <path d={BACK_CARD_PATH} fill={`url(#${backId})`} />
        </g>
        <path d={FRONT_CARD_PATH} fill={`url(#${frontId})`} fillOpacity="0.95" />
        <g fill={`url(#${dotsId})`}>
          {CODE_DOTS.map((cx) => (
            <circle key={cx} cx={cx} cy={558} r={34} />
          ))}
        </g>
      </svg>
    );
  }

  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 1024 1024"
      fill="none"
      xmlns="http://www.w3.org/2000/svg"
      className={className}
      aria-hidden="true"
    >
      <defs>
        <linearGradient id={bgLightId} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="#FEFEFF" />
          <stop offset="100%" stopColor="#EAF1FC" />
        </linearGradient>
        <linearGradient id={bgDarkId} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="#252934" />
          <stop offset="100%" stopColor="#101219" />
        </linearGradient>
        <linearGradient id={backId} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="#38E6DD" />
          <stop offset="100%" stopColor="#20B0FD" />
        </linearGradient>
        <linearGradient id={frontId} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="#2691FF" />
          <stop offset="100%" stopColor="#005EE9" />
        </linearGradient>
        <linearGradient id={dotsId} x1="0" y1="0" x2="0" y2="1">
          <stop offset="0%" stopColor="#FFFFFF" />
          <stop offset="100%" stopColor="#ECF4FF" />
        </linearGradient>
        <filter id={shadowId} x="-15%" y="-15%" width="130%" height="140%">
          <feDropShadow dx="0" dy="18" stdDeviation="20" floodColor="#0A1A3A" floodOpacity="0.2" />
        </filter>
      </defs>

      <rect
        width="1024"
        height="1024"
        rx="228"
        fill={`url(#${bgLightId})`}
        className="dark:hidden"
      />
      <rect
        width="1024"
        height="1024"
        rx="228"
        fill={`url(#${bgDarkId})`}
        className="hidden dark:block"
      />
      <rect
        x="10"
        y="10"
        width="1004"
        height="1004"
        rx="218"
        stroke="currentColor"
        strokeOpacity="0.1"
        strokeWidth="20"
      />

      <g transform="rotate(-10 488 434)" filter={`url(#${shadowId})`}>
        <path d={BACK_CARD_PATH} fill={`url(#${backId})`} />
      </g>
      <g filter={`url(#${shadowId})`}>
        <path d={FRONT_CARD_PATH} fill={`url(#${frontId})`} fillOpacity="0.94" />
      </g>
      <g fill={`url(#${dotsId})`}>
        {CODE_DOTS.map((cx) => (
          <circle key={cx} cx={cx} cy={558} r={32} />
        ))}
      </g>
    </svg>
  );
}
