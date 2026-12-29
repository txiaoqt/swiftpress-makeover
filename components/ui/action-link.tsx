import Link from "@/web/link";
import type { ReactNode } from "react";

type ActionLinkVariant = "primary" | "secondary" | "text";
type ActionLinkSize = "sm" | "md" | "lg";

interface ActionLinkProps {
  href: string;
  children: ReactNode;
  variant?: ActionLinkVariant;
  size?: ActionLinkSize;
  className?: string;
}

const variantClasses: Record<ActionLinkVariant, string> = {
  primary:
    "bg-blue-600 text-white shadow-sm hover:bg-blue-700",
  secondary:
    "border border-slate-300 bg-white text-slate-800 hover:border-blue-300 hover:bg-blue-50",
  text:
    "text-blue-700 hover:bg-blue-50",
};

const sizeClasses: Record<ActionLinkSize, string> = {
  sm: "min-h-10 px-4 py-2 text-sm",
  md: "min-h-11 px-5 py-2.5 text-sm",
  lg: "min-h-12 px-6 py-3 text-base",
};

export function ActionLink({
  href,
  children,
  variant = "primary",
  size = "md",
  className = "",
}: ActionLinkProps) {
  return (
    <Link
      href={href}
      className={[
        "inline-flex items-center justify-center rounded-xl font-semibold transition-colors",
        variantClasses[variant],
        sizeClasses[size],
        className,
      ]
        .filter(Boolean)
        .join(" ")}
    >
      {children}
    </Link>
  );
}