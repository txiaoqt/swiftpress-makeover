import { getStaffManagement } from '@/lib/super-admin/staff-management'

export async function GET(request: Request) {
  const headers = { 'Cache-Control': 'private, no-store', Vary: 'Cookie' }
  // The header only binds the response to the requesting tab. Authorization
  // comes from the verified session and role inside getStaffManagement.
  const management = await getStaffManagement(request.headers.get('x-staff-profile') ?? '')
  if (!management) return new Response(null, { status: 403, headers })
  return Response.json(management, { headers })
}
