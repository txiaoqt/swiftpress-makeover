import { getBranchManagement } from '@/lib/super-admin/branch-management'

export async function GET(request: Request) {
  const headers = { 'Cache-Control': 'private, no-store', Vary: 'Cookie' }
  const management = await getBranchManagement(request.headers.get('x-staff-profile') ?? '')
  if (!management) return new Response(null, { status: 403, headers })
  return Response.json(management, { headers })
}
