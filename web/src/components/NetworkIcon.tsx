/** Elysium, drawn in the site's line style: a coin on the waterline. */
export function NetworkIcon({ size = 16 }: { size?: number }) {
  return <svg className="network-icon" width={size} height={size} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" aria-hidden="true">
    <path d="M5 13a7 7 0 0 1 14 0" /><path d="M3 13h18" /><path d="M7 17h10M10 20.5h4" />
  </svg>;
}
