// Supabase SSR supplies the session cookie. No credential or token in the JSON body.
export async function completeLogin(subject, role, branchId) {
  const response = await fetch('/login', {
    method: 'POST',
    credentials: 'same-origin',
    redirect: 'error',
    headers: { 'Content-Type': 'application/json', 'X-SwiftPress': '1', 'X-Login-Session': '1' },
    body: JSON.stringify({ subject, role, branchId }),
  })
  if (!response.ok) return { ok: false, temporary: response.status >= 500 }
  return response.json()
}
