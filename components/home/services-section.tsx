const services = [
  {
    shortLabel: "B&W",
    name: "Black-and-White Printing",
    description:
      "Document printing for black-and-white output with the approved document workflow.",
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
      "Printing and binding for complete document sets using the approved Book Binding workflow.",
  },
  {
    shortLabel: "PHOTO",
    name: "Photo Print",
    description:
      "Orderable photo packages and loose-print options using validated Photo Print selections.",
  },
  {
    shortLabel: "TARP",
    name: "Tarpaulin Printing",
    description:
      "Large-format fixed-size printing available to Registered Customers.",
    restricted: true,
  },
] as const;

export function ServicesSection() {
  return (
    <section
      id="services"
      aria-labelledby="services-heading"
      className="border-y border-slate-200 bg-slate-50 py-16 sm:py-20"
    >
      <div className="mx-auto w-full max-w-7xl px-5 sm:px-8 lg:px-10">
        <div className="max-w-3xl">
          <p className="text-sm font-bold uppercase tracking-[0.14em] text-blue-700">
            Services
          </p>

          <h2
            id="services-heading"
            className="mt-3 text-3xl font-bold tracking-tight text-slate-950 sm:text-4xl"
          >
            Five approved ways to prepare your printing order.
          </h2>

          <p className="mt-4 text-base leading-7 text-slate-600">
            Service availability depends on the approved customer type and
            active SwiftPress configuration. Authoritative prices are not
            hardcoded on this public page.
          </p>
        </div>

        <div className="mt-10 grid gap-4 md:grid-cols-2 lg:grid-cols-5">
          {services.map((service) => (
            <article
              key={service.name}
              className="flex h-full flex-col rounded-2xl border border-slate-200 bg-white p-5 shadow-sm"
            >
              <span
                aria-hidden="true"
                className="grid min-h-11 w-fit min-w-11 place-items-center rounded-xl bg-blue-50 px-3 text-xs font-bold text-blue-700"
              >
                {service.shortLabel}
              </span>

              <h3 className="mt-5 text-lg font-bold leading-6 text-slate-950">
                {service.name}
              </h3>

              <p className="mt-3 flex-1 text-sm leading-6 text-slate-600">
                {service.description}
              </p>

              {"restricted" in service && service.restricted ? (
                <p className="mt-5 rounded-lg bg-amber-50 px-3 py-2 text-xs font-semibold text-amber-800">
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