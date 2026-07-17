'use client'

import { useState } from 'react'
import { supabase } from '../../lib/supabase'

export default function TestPage() {
  const [result, setResult] = useState('')

  const testConnection = async () => {
    const { error: insertError } = await supabase
      .from('test_connection')
      .insert([
        { message: 'Welcome to SwiftPress' }
      ])

    if (insertError) {
      setResult('Insert Error: ' + insertError.message)
      return
    }

    const { data, error: readError } = await supabase
      .from('test_connection')
      .select('*')

    if (readError) {
      setResult('Read Error: ' + readError.message)
      return
    }

    setResult(JSON.stringify(data, null, 2))
  }

  return (
    <main style={{ padding: '20px' }}>
      <h1>Supabase Connection Test</h1>

      <button onClick={testConnection}>
        Test Connection
      </button>

      <pre>{result}</pre>
    </main>
  )
}