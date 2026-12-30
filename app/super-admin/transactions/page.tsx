import { ProtectedScreen } from '@/components/layout/protected-screen'
import { requireSuperAdmin } from '@/lib/auth/super-admin'
import { Transactions } from '@/components/super-admin/transactions'

export default function TransactionsPage(){
  return <ProtectedScreen role="super_admin" title="Transactions"><Content/></ProtectedScreen>
}
async function Content(){
  await requireSuperAdmin()
  return <Transactions/>
}
