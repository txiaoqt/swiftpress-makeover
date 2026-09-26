import { Inter } from "next/font/google";
import { HeroSection } from "@/components/home/hero-section";
import { HowItWorksSection } from "@/components/home/how-it-works-section";
import { ServicesSection } from "@/components/home/services-section";
import { PublicFooter } from "@/components/layout/public-footer";
import { PublicHeader } from "@/components/layout/public-header";

const inter = Inter({
  subsets: ["latin"],
  display: "swap",
});

export default function Home() {
  return (
    <div className={inter.className}>
      <div className="bg-[radial-gradient(circle_at_48%_8%,rgba(59,130,246,0.14),transparent_42%),radial-gradient(circle_at_84%_38%,rgba(14,165,233,0.10),transparent_32%),linear-gradient(to_bottom,#eff6ff_0%,#f8fbff_64%,#ffffff_100%)]">
        <PublicHeader />

        <main>
          <HeroSection />
          <ServicesSection />
          <HowItWorksSection />
        </main>
      </div>

      <PublicFooter />
    </div>
  );
}
