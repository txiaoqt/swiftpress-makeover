import type { ManualFileState } from './manual-contract'

export type ManualWorkflowStage = 'files' | 'analysis' | 'configuration' | 'summary' | 'payment'

export function manualWorkflowSteps(photo: boolean): { id: ManualWorkflowStage; label: string }[] {
  return [
    { id: 'files', label: 'File Intake' },
    ...(!photo ? [{ id: 'analysis' as const, label: 'Analysis' }] : []),
    { id: 'configuration', label: 'Configuration' },
    { id: 'summary', label: 'Cost Summary' },
    { id: 'payment', label: 'Payment' },
  ]
}

export function manualFilesValidated(files: ManualFileState[]): boolean {
  return files.length > 0 && files.every(file => file.validationStatus === 'valid')
}

export function manualAnalysisComplete(files: ManualFileState[]): boolean {
  return manualFilesValidated(files) && files.every(file => file.analysisStatus === 'completed' && file.totalPages !== null && file.totalPages > 0)
}

export function manualFileStateKey(files: ManualFileState[]): string {
  return JSON.stringify(files.map(file => [file.id, file.validationStatus, file.message, file.analysisStatus, file.totalPages]))
}
