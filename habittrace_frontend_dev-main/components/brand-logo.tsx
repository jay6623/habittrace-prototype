type BrandLogoProps = {
  size?: number;
  className?: string;
  alt?: string;
};

/** HabitTrace app mark from /public/icons/habittrace-icon.svg */
export default function BrandLogo({
  size = 40,
  className = "",
  alt = "HabitTrace",
}: BrandLogoProps) {
  return (
    <img
      src="/icons/habittrace-icon.svg"
      alt={alt}
      width={size}
      height={size}
      className={`shrink-0 ${className}`.trim()}
      decoding="async"
    />
  );
}
