const pageDefaults = {
  '/dashboard': {
    title: 'Dashboard',
    subtitle: 'Ready for your next print order?',
    heading: 'text-3xl font-bold tracking-tight text-[#1f306f] sm:text-4xl',
    page: 'min-h-screen bg-[#edf1ff] px-4 py-5 sm:px-8 sm:py-10',
    width: 'max-w-7xl',
  },
  '/order/new': {
    title: 'Choose a Service',
    subtitle: 'Select a printing service to get started',
    heading: 'mt-4 text-center text-3xl font-bold tracking-tight text-[#1f306f] sm:text-4xl',
    page: 'min-h-screen bg-slate-50 px-4 py-5 sm:px-8 sm:py-10',
    width: 'max-w-3xl',
  },
  '/orders': {
    title: 'Orders',
    subtitle: 'Manage and track all your print orders.',
    heading: 'text-4xl font-bold tracking-tight text-[#19285f] sm:text-5xl',
    page: 'min-h-screen bg-white px-4 pb-8 pt-5 sm:pb-20 sm:px-8 sm:pt-12',
    width: 'max-w-6xl',
  },
  '/orders/:orderId': {
    title: 'Order Details',
    heading: 'text-3xl font-bold tracking-tight text-[#19285f] sm:text-4xl',
    page: 'min-h-screen bg-white px-4 py-5 sm:px-8 sm:py-8',
    width: 'max-w-7xl',
  },
  '/account': {
    title: 'Account Settings',
    heading: 'text-3xl font-bold tracking-tight text-[#1f306f] sm:text-4xl',
    page: 'min-h-screen bg-[#edf1ff] px-4 py-5 sm:px-8 sm:py-10',
    width: 'max-w-2xl',
  },
  '/notifications': {
    title: 'Notifications',
    heading: 'mb-6 text-2xl font-bold text-[#123f5b]',
    page: 'bg-slate-50 px-5 py-8',
    width: 'max-w-5xl',
  },
}

function CardPlaceholder({ className = '' }) {
  return <div className={'rounded-lg border border-slate-200 bg-white p-4 shadow-sm ' + className}>
    <div className="h-5 w-2/5 rounded bg-slate-200" />
    <div className="mt-3 h-3 w-3/5 rounded bg-slate-100" />
  </div>
}

function PagePlaceholders({ pattern }) {
  switch (pattern) {
    case '/order/new':
      return <div className="mt-6 grid gap-4 sm:grid-cols-2">
        {[0, 1, 2, 3, 4].map((card) => (
          <CardPlaceholder key={card} className={'min-h-20 sm:min-h-36 sm:pt-12 ' + (card === 4 ? 'sm:col-span-2' : '')} />
        ))}
      </div>
    case '/dashboard':
      return <div className="mt-6 space-y-4">
        <div className="grid gap-4 md:grid-cols-2">
          <CardPlaceholder className="min-h-[4.75rem] sm:min-h-28" />
          <CardPlaceholder className="min-h-[4.75rem] sm:min-h-28" />
        </div>
        <div className="min-h-28 rounded-lg border border-[#bfd5e8] bg-[#e8f5ff] p-4">
          <div className="h-5 w-32 rounded bg-slate-200" />
          <div className="mt-3 h-3 w-52 max-w-full rounded bg-slate-200" />
        </div>
        <CardPlaceholder className="min-h-56" />
      </div>
    case '/orders':
      return <div className="mt-8">
        <div className="flex flex-wrap gap-2 border-b border-slate-200 pb-5">
          {[48, 96, 80, 112, 88].map((width) => (
            <div key={width} className="h-10 rounded-lg border border-slate-200 bg-slate-50" style={{ width }} />
          ))}
        </div>
        <div className="mt-8 min-h-44 rounded-lg border border-dashed border-slate-300 bg-slate-50/50" />
      </div>
    default:
      return <div className="mt-5 space-y-4">
        <CardPlaceholder className="min-h-32" />
        <CardPlaceholder className="min-h-24" />
      </div>
  }
}

export function CustomerPageLoading({ pattern }) {
  const { title, subtitle, page, heading, width } = pageDefaults[pattern]
  return <main data-admin-loading="" aria-busy="true" className={page}>
    <div className={'mx-auto w-full ' + width}>
      {pattern === '/order/new' && <div aria-hidden="true" className="h-10 w-40 rounded bg-slate-100" />}
      <h1 className={heading}>{title}</h1>
      {subtitle && <p className={'mt-2 text-base text-slate-700 sm:text-lg ' + (pattern === '/order/new' ? 'text-center' : '')}>{subtitle}</p>}
      <p role="status" className="sr-only">Loading…</p>
      <div aria-hidden="true" className="motion-safe:animate-pulse">
        <PagePlaceholders pattern={pattern} />
      </div>
    </div>
  </main>
}
