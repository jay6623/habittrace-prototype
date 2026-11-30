/**
 * The HabitTrace mark, redrawn inline from public/icons/habittrace-icon-source.svg
 * so it stays crisp at any size without an extra request.
 */
export default function BrandMark({
  className = "h-8 w-8",
}: {
  className?: string;
}) {
  return (
    <svg
      viewBox="0 0 512 512"
      className={className}
      aria-hidden="true"
      focusable="false"
    >
      <rect width="512" height="512" rx="112" fill="#0f172a" />
      <path
        d="M122 142v228M122 256h132M254 142v228M300 142h126M363 142v116"
        fill="none"
        stroke="#fff"
        strokeWidth="42"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
      <path
        d="m293 326 42 42 83-103"
        fill="none"
        stroke="#34d399"
        strokeWidth="34"
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  );
}
