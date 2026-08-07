import { HeroSection } from "@/components/home/hero-section";
import { HowItWorksSection } from "@/components/home/how-it-works-section";
import { ServicesSection } from "@/components/home/services-section";
import { PublicFooter } from "@/components/layout/public-footer";
import { PublicHeader } from "@/components/layout/public-header";

export default function Home() {
  return (
    <>
      <PublicHeader />

      <main>
        <HeroSection />
        <ServicesSection />
        <HowItWorksSection />
      </main>

      <PublicFooter />
    </>
  );
}