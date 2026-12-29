import { defineConfig, globalIgnores } from 'eslint/config'
import ts from 'typescript-eslint'
import hooks from 'eslint-plugin-react-hooks'

export default defineConfig([
  globalIgnores(['.next/**', 'out/**', 'build/**', 'qa-local-evidence/**', 'pilot/dist/**',
    'web/dist/**', '.edge/**', 'supabase/functions/*/generated.mjs']),
  {
    files: ['**/*.{ts,tsx,mts}'],
    extends: [ts.configs.recommended],
    plugins: { 'react-hooks': hooks },
    rules: {
      'react-hooks/rules-of-hooks': 'error',
      'react-hooks/exhaustive-deps': 'warn',
    },
  },
])
