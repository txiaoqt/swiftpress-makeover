import { BranchReportView } from '../page'

type SearchParams = Promise<Record<string, string | string[] | undefined>>

export default async function BranchReportPrintPage({ searchParams }: { searchParams: SearchParams }) {
  return <BranchReportView searchParams={searchParams} printMode />
}
