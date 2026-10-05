const services = [
  {
    shortLabel: "B&W",
    name: "Black-and-White Printing",
    description:
      "Clear, dependable black-and-white printing for documents and everyday needs.",
  },
  {
    shortLabel: "CLR",
    name: "Colored Printing",
    description:
      "Document printing for files that contain colored text, graphics, or other colored content.",
  },
  {
    shortLabel: "BIND",
    name: "Book Binding",
    description:
      "Print and bind complete document sets for a polished, organized finish.",
  },
  {
    shortLabel: "PHOTO",
    name: "Photo Print",
    description:
      "Choose from available photo packages or order individual loose prints.",
  },
  {
    shortLabel: "TARP",
    name: "Tarpaulin Printing",
    description:
      "Large-format fixed-size printing available to Registered Customers.",
    restricted: true,
  },
] as const;

export function ServicesSection({ shopName = "SwiftPress" }: { shopName?: string }) {
  return (
    <section
      id="services"
      aria-labelledby="services-heading"
      className="scroll-mt-44 bg-white py-14 sm:scroll-mt-24 sm:py-16"
    >
      <div className="mx-auto w-full max-w-7xl px-5 sm:px-8 lg:px-10 xl:max-w-[86rem]">
        <div className="max-w-3xl">
          <p className="text-sm font-bold uppercase tracking-[0.14em] text-blue-700">
            Services
          </p>

          <h2
            id="services-heading"
            className="mt-3 text-3xl font-bold tracking-tight text-slate-950 sm:text-4xl"
          >
            Everything You Need to Bring Your Ideas{" "}
            <span className="whitespace-nowrap text-blue-600">to Print.</span>
          </h2>

          <p className="mt-4 text-base leading-7 text-slate-600">
            Explore five printing services available through {shopName}.
            Options may vary by customer access and active branch offerings.
          </p>
        </div>

        <div className="mt-8 grid gap-4 sm:grid-cols-2 lg:grid-cols-3 xl:grid-cols-5">
          {services.map((service) => (
            <article
              key={service.name}
              className="flex h-full flex-col rounded-lg border border-slate-200 bg-white p-4 shadow-sm transition-[transform,border-color,background-color,box-shadow] duration-300 hover:border-blue-400 hover:bg-blue-50/35 hover:shadow-lg hover:shadow-blue-500/15 hover:ring-4 hover:ring-blue-100/70 motion-safe:hover:-translate-y-0.5"
            >
              <span
                aria-hidden="true"
                className="grid min-h-10 w-fit min-w-10 place-items-center rounded-md bg-blue-50 px-2.5 text-xs font-bold text-blue-700"
              >
                {service.shortLabel}
              </span>

              <h3 className="mt-4 text-lg font-bold leading-6 text-slate-950">
                {service.name}
              </h3>

              <p className="mt-2 flex-1 text-sm leading-6 text-slate-600">
                {service.description}
              </p>

              {"restricted" in service && service.restricted ? (
                <p className="mt-4 rounded-md bg-amber-50 px-3 py-2 text-xs font-semibold text-amber-800">
                  Registered Customers Only
                </p>
              ) : null}
            </article>
          ))}
        </div>
      </div>
    </section>
  );
}
