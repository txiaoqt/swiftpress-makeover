import type { Metadata } from "next";
import "./globals.css";

export const metadata: Metadata = {
  title: {
    default: "SwiftPress | Printing Made Easier",
    template: "%s | SwiftPress",
  },
  description:
    "SwiftPress supports registered and branch walk-in printing workflows from file preparation through secure claiming.",
};

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html lang="en" data-scroll-behavior="smooth" className="h-full bg-slate-50">
      <body className="min-h-full bg-slate-50 text-slate-950 antialiased">
        {children}
      </body>
    </html>
  );
}