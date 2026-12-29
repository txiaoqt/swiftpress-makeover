import { SessionChangeBoundary } from '../components/session-change-boundary';
import { ScreenCache } from '@/components/layout/screen-preview';
import { getPublicShopBranding } from '@/lib/public/shop-branding';
import type { Metadata } from "next";
import { Inter } from "next/font/google";
import "./globals.css";

const inter = Inter({
  subsets: ["latin"],
  display: "swap",
});

export async function generateMetadata(): Promise<Metadata> {
  const { shop_name: shopName } = await getPublicShopBranding();
  return {
    title: {
      default: `${shopName} | Printing Made Easier`,
      template: `%s | ${shopName}`,
    },
    description: `${shopName} supports registered and branch walk-in printing workflows from file preparation through secure claiming.`,
  };
}

export default function RootLayout({
  children,
}: Readonly<{
  children: React.ReactNode;
}>) {
  return (
    <html
      lang="en"
      data-scroll-behavior="smooth"
      className={`${inter.className} h-full bg-slate-50`}
    >
      <body className="min-h-full bg-slate-50 text-slate-950 antialiased">
        <SessionChangeBoundary><ScreenCache>{children}</ScreenCache></SessionChangeBoundary>
      </body>
    </html>
  );
}
